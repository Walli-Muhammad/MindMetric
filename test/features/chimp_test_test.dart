import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_services.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/core/services/haptics_service.dart';
import 'package:mindmetric/core/services/trial_scheduler.dart';
import 'package:mindmetric/features/chimp_test/application/chimp_test_controller.dart';
import 'package:mindmetric/features/chimp_test/domain/chimp_test_logic.dart';

class ChimpClock implements BenchmarkClock {
  Duration value = Duration.zero;
  @override
  Duration get elapsed => value;
}

class ChimpIds implements BenchmarkSessionIdGenerator {
  @override
  String generate() => 'chimp-session';
}

class ChimpTaskItem {
  ChimpTaskItem(this.delay, this.callback);
  final Duration delay;
  final void Function() callback;
  bool cancelled = false;
}

class ChimpTask implements TrialTask {
  ChimpTask(this.item);
  final ChimpTaskItem item;
  @override
  void cancel() => item.cancelled = true;
}

class ChimpScheduler implements TrialScheduler {
  ChimpScheduler(this.clock);
  final ChimpClock clock;
  final List<ChimpTaskItem> queue = [];

  @override
  TrialTask schedule(Duration delay, void Function() callback) {
    final item = ChimpTaskItem(delay, callback);
    queue.add(item);
    return ChimpTask(item);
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

ChimpTestController makeChimpController(
  ChimpClock clock,
  ChimpScheduler scheduler,
  MemoryBenchmarkRepository repository, {
  int maxLevel = 15,
}) =>
    ChimpTestController(
      clock: clock,
      random: RandomSeeded(41),
      repository: repository,
      idGenerator: ChimpIds(),
      haptics: const NoOpHapticsService(),
      seed: 41,
      maxLevel: maxLevel,
      scheduler: scheduler,
      now: () => DateTime.utc(2026),
    );

int positionOf(ChimpBoard board, int number) => board.numberByPosition.entries
    .singleWhere((entry) => entry.value == number)
    .key;

void main() {
  test('generator is deterministic with unique progressive boards', () {
    final first = ChimpBoardGenerator(RandomSeeded(9));
    final second = ChimpBoardGenerator(RandomSeeded(9));
    for (var level = 1; level <= 10; level++) {
      final a = first.generate(level);
      final b = second.generate(level);
      expect(a.numberByPosition, b.numberByPosition);
      expect(a.numberCount, level + 3);
      expect(a.numberByPosition.keys.toSet().length, a.numberCount);
    }
  });

  test('tapping one hides labels and enforces numerical order', () {
    final clock = ChimpClock();
    final scheduler = ChimpScheduler(clock);
    final controller = makeChimpController(
      clock,
      scheduler,
      MemoryBenchmarkRepository(),
    );
    controller.start();
    expect(controller.state.phase, ChimpTestPhase.memorize);
    expect(controller.tapPosition(positionOf(controller.board!, 1)), isTrue);
    expect(controller.state.phase, ChimpTestPhase.recall);
    expect(controller.tapPosition(positionOf(controller.board!, 1)), isFalse);
    controller.tapPosition(positionOf(controller.board!, 3));
    expect(controller.state.lives, 2);
    expect(controller.state.incorrectNumber, 3);
  });

  test('three failed boards consume all lives', () async {
    final clock = ChimpClock();
    final scheduler = ChimpScheduler(clock);
    final controller = makeChimpController(
      clock,
      scheduler,
      MemoryBenchmarkRepository(),
    );
    controller.start();
    for (var mistake = 0; mistake < 3; mistake++) {
      controller.tapPosition(positionOf(controller.board!, 2));
      if (mistake < 2) scheduler.fireNext();
    }
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.phase, ChimpTestPhase.completed);
    expect(controller.state.result!.validity, AttemptValidity.invalid);
  });

  test('clears a board in order and persists a valid session', () async {
    final clock = ChimpClock();
    final scheduler = ChimpScheduler(clock);
    final repository = MemoryBenchmarkRepository();
    final controller = makeChimpController(
      clock,
      scheduler,
      repository,
      maxLevel: 1,
    );
    controller.start();
    for (var number = 1; number <= controller.board!.numberCount; number++) {
      controller.tapPosition(positionOf(controller.board!, number));
    }
    await Future<void>.delayed(Duration.zero);
    final session = await repository.find('chimp-session');
    expect(session?.benchmarkId, 'chimp_test');
    expect(session?.result?.primaryMetric.numericValue, 4);
    expect(session?.result?.validity, AttemptValidity.valid);
    expect(session?.attempts.single.rawEvents.length, 4);
  });
}
