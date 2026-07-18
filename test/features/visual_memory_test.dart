import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_services.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/core/services/haptics_service.dart';
import 'package:mindmetric/core/services/trial_scheduler.dart';
import 'package:mindmetric/features/visual_memory/application/visual_memory_controller.dart';
import 'package:mindmetric/features/visual_memory/domain/visual_memory_logic.dart';

class VisualClock implements BenchmarkClock {
  Duration value = Duration.zero;

  @override
  Duration get elapsed => value;
}

class VisualIds implements BenchmarkSessionIdGenerator {
  @override
  String generate() => 'visual-session';
}

class VisualTask implements TrialTask {
  VisualTask(this.item);
  final VisualTaskItem item;

  @override
  void cancel() => item.cancelled = true;
}

class VisualTaskItem {
  VisualTaskItem(this.delay, this.callback);
  final Duration delay;
  final void Function() callback;
  bool cancelled = false;
}

class VisualScheduler implements TrialScheduler {
  VisualScheduler(this.clock);
  final VisualClock clock;
  final List<VisualTaskItem> queue = [];

  @override
  TrialTask schedule(Duration delay, void Function() callback) {
    final item = VisualTaskItem(delay, callback);
    queue.add(item);
    return VisualTask(item);
  }

  void fireNext() {
    while (queue.isNotEmpty) {
      final item = queue.removeAt(0);
      if (!item.cancelled) {
        clock.value += item.delay;
        item.callback();
        return;
      }
    }
  }
}

VisualMemoryController makeVisualController(
  VisualClock clock,
  VisualScheduler scheduler,
  MemoryBenchmarkRepository repository, {
  int maxLevel = 20,
}) =>
    VisualMemoryController(
      clock: clock,
      random: RandomSeeded(23),
      repository: repository,
      idGenerator: VisualIds(),
      haptics: const NoOpHapticsService(),
      seed: 23,
      maxLevel: maxLevel,
      scheduler: scheduler,
      now: () => DateTime.utc(2026),
    );

void main() {
  test('generator is deterministic with unique targets and growing boards', () {
    final first = VisualMemoryGenerator(RandomSeeded(8));
    final second = VisualMemoryGenerator(RandomSeeded(8));
    for (var level = 1; level <= 10; level++) {
      final a = first.generate(level);
      final b = second.generate(level);
      expect(a.targets, b.targets);
      expect(a.targets.length, level + 2);
      expect(a.targets.every((tile) => tile < a.cellCount), isTrue);
    }
    expect(first.generate(11).gridSize, greaterThanOrEqualTo(6));
  });

  test('locks reveal input and ignores repeated tile taps', () {
    final clock = VisualClock();
    final scheduler = VisualScheduler(clock);
    final controller = makeVisualController(
      clock,
      scheduler,
      MemoryBenchmarkRepository(),
    );
    controller.start();
    final target = controller.round!.targets.first;
    expect(controller.tapTile(target), isFalse);
    scheduler.fireNext();
    expect(controller.tapTile(target), isTrue);
    expect(controller.tapTile(target), isFalse);
    expect(controller.state.correctTiles, 1);
  });

  test('wrong tiles consume one life only once', () {
    final clock = VisualClock();
    final scheduler = VisualScheduler(clock);
    final controller = makeVisualController(
      clock,
      scheduler,
      MemoryBenchmarkRepository(),
    );
    controller.start();
    scheduler.fireNext();
    final wrong = List.generate(controller.round!.cellCount, (index) => index)
        .firstWhere((tile) => !controller.round!.targets.contains(tile));
    expect(controller.tapTile(wrong), isTrue);
    expect(controller.state.lives, 2);
    expect(controller.tapTile(wrong), isFalse);
    expect(controller.state.lives, 2);
  });

  test('completes a board and persists the session', () async {
    final clock = VisualClock();
    final scheduler = VisualScheduler(clock);
    final repository = MemoryBenchmarkRepository();
    final controller = makeVisualController(
      clock,
      scheduler,
      repository,
      maxLevel: 1,
    );
    controller.start();
    scheduler.fireNext();
    for (final target in controller.round!.targets) {
      controller.tapTile(target);
    }
    await Future<void>.delayed(Duration.zero);
    final session = await repository.find('visual-session');
    expect(session?.benchmarkId, 'visual_memory');
    expect(session?.result?.primaryMetric.numericValue, 1);
    expect(session?.result?.validity, AttemptValidity.valid);
    expect(session?.attempts.single.rawEvents.length,
        controller.round!.targets.length);
  });

  test('three distinct mistakes end with an invalid result', () async {
    final clock = VisualClock();
    final scheduler = VisualScheduler(clock);
    final controller = makeVisualController(
      clock,
      scheduler,
      MemoryBenchmarkRepository(),
    );
    controller.start();
    scheduler.fireNext();
    final wrong = List.generate(controller.round!.cellCount, (index) => index)
        .where((tile) => !controller.round!.targets.contains(tile))
        .take(3);
    for (final tile in wrong) {
      controller.tapTile(tile);
    }
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.phase, VisualMemoryPhase.completed);
    expect(controller.state.result!.validity, AttemptValidity.invalid);
  });
}
