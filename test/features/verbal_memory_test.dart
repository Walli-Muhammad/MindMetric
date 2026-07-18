import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_services.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/core/services/haptics_service.dart';
import 'package:mindmetric/core/services/trial_scheduler.dart';
import 'package:mindmetric/features/verbal_memory/application/verbal_memory_controller.dart';
import 'package:mindmetric/features/verbal_memory/domain/verbal_memory_logic.dart';

class VerbalClock implements BenchmarkClock {
  Duration value = Duration.zero;
  @override
  Duration get elapsed => value;
}

class VerbalIds implements BenchmarkSessionIdGenerator {
  @override
  String generate() => 'verbal-session';
}

class VerbalTaskItem {
  VerbalTaskItem(this.delay, this.callback);
  final Duration delay;
  final void Function() callback;
  bool cancelled = false;
}

class VerbalTask implements TrialTask {
  VerbalTask(this.item);
  final VerbalTaskItem item;
  @override
  void cancel() => item.cancelled = true;
}

class VerbalScheduler implements TrialScheduler {
  VerbalScheduler(this.clock);
  final VerbalClock clock;
  final List<VerbalTaskItem> queue = [];

  @override
  TrialTask schedule(Duration delay, void Function() callback) {
    final item = VerbalTaskItem(delay, callback);
    queue.add(item);
    return VerbalTask(item);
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

VerbalMemoryController makeVerbalController(
  VerbalClock clock,
  VerbalScheduler scheduler,
  MemoryBenchmarkRepository repository, {
  int maxRounds = 100,
}) =>
    VerbalMemoryController(
      clock: clock,
      random: RandomSeeded(31),
      repository: repository,
      idGenerator: VerbalIds(),
      haptics: const NoOpHapticsService(),
      seed: 31,
      maxRounds: maxRounds,
      scheduler: scheduler,
      now: () => DateTime.utc(2026),
    );

void main() {
  test('generator is deterministic and labels repeats truthfully', () {
    final first = VerbalMemoryGenerator(RandomSeeded(7)).generate(count: 60);
    final second = VerbalMemoryGenerator(RandomSeeded(7)).generate(count: 60);
    expect(first.map((trial) => trial.word), second.map((trial) => trial.word));
    final seen = <String>{};
    for (final trial in first) {
      expect(trial.seenBefore, seen.contains(trial.word));
      seen.add(trial.word);
    }
    expect(first.any((trial) => trial.seenBefore), isTrue);
    expect(first.any((trial) => !trial.seenBefore), isTrue);
  });

  test('accepts one decision per word and advances after feedback', () {
    final clock = VerbalClock();
    final scheduler = VerbalScheduler(clock);
    final controller = makeVerbalController(
      clock,
      scheduler,
      MemoryBenchmarkRepository(),
    );
    controller.start();
    final answer = controller.state.trial!.seenBefore;
    expect(controller.answer(seenBefore: answer), isTrue);
    expect(controller.answer(seenBefore: answer), isFalse);
    expect(controller.state.score, 1);
    scheduler.fireNext();
    expect(controller.state.phase, VerbalMemoryPhase.active);
  });

  test('three mistakes consume lives and produce an invalid result', () async {
    final clock = VerbalClock();
    final scheduler = VerbalScheduler(clock);
    final controller = makeVerbalController(
      clock,
      scheduler,
      MemoryBenchmarkRepository(),
    );
    controller.start();
    for (var mistake = 0; mistake < 3; mistake++) {
      controller.answer(seenBefore: !controller.state.trial!.seenBefore);
      if (mistake < 2) scheduler.fireNext();
    }
    await Future<void>.delayed(Duration.zero);
    expect(controller.state.phase, VerbalMemoryPhase.completed);
    expect(controller.state.result!.validity, AttemptValidity.invalid);
  });

  test('persists a complete valid session', () async {
    final clock = VerbalClock();
    final scheduler = VerbalScheduler(clock);
    final repository = MemoryBenchmarkRepository();
    final controller = makeVerbalController(
      clock,
      scheduler,
      repository,
      maxRounds: 5,
    );
    controller.start();
    for (var round = 0; round < 5; round++) {
      controller.answer(seenBefore: controller.state.trial!.seenBefore);
      if (round < 4) scheduler.fireNext();
    }
    await Future<void>.delayed(Duration.zero);
    final session = await repository.find('verbal-session');
    expect(session?.benchmarkId, 'verbal_memory');
    expect(session?.result?.primaryMetric.numericValue, 5);
    expect(session?.result?.validity, AttemptValidity.valid);
    expect(session?.attempts.single.rawEvents.length, 5);
  });
}
