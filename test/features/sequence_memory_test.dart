import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_services.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/core/services/haptics_service.dart';
import 'package:mindmetric/features/sequence_memory/application/sequence_memory_controller.dart';
import 'package:mindmetric/features/sequence_memory/domain/sequence_memory_logic.dart';

class SequenceClock implements BenchmarkClock {
  Duration value = Duration.zero;
  @override
  Duration get elapsed => value;
}

class SequenceIds implements BenchmarkSessionIdGenerator {
  @override
  String generate() => 'sequence-session';
}

class ScheduledSequence {
  ScheduledSequence(this.delay, this.callback);
  final Duration delay;
  final void Function() callback;
  bool cancelled = false;
}

class TestSequenceTask implements SequenceTask {
  TestSequenceTask(this.item);
  final ScheduledSequence item;
  @override
  void cancel() => item.cancelled = true;
}

class TestSequenceScheduler implements SequenceScheduler {
  TestSequenceScheduler(this.clock);
  final SequenceClock clock;
  final List<ScheduledSequence> queue = [];
  @override
  SequenceTask schedule(Duration delay, void Function() callback) {
    final item = ScheduledSequence(delay, callback);
    queue.add(item);
    return TestSequenceTask(item);
  }

  void fireNext() {
    final item = queue.removeAt(0);
    if (!item.cancelled) {
      clock.value += item.delay;
      item.callback();
    }
  }
}

SequenceMemoryController makeController(SequenceClock clock,
        TestSequenceScheduler scheduler, MemoryBenchmarkRepository repository,
        {bool reducedMotion = false}) =>
    SequenceMemoryController(
        clock: clock,
        random: RandomSeeded(19),
        repository: repository,
        idGenerator: SequenceIds(),
        haptics: const NoOpHapticsService(),
        seed: 19,
        scheduler: scheduler,
        reducedMotion: reducedMotion,
        maxLevel: 4,
        now: () => DateTime.utc(2026));
void finishPlayback(
    SequenceMemoryController c, TestSequenceScheduler scheduler) {
  while (c.state.phase == SequencePhase.playback) {
    scheduler.fireNext();
  }
}

void main() {
  test('supports progression through level 30 by default', () {
    final clock = SequenceClock();
    final controller = SequenceMemoryController(
        clock: clock,
        random: RandomSeeded(19),
        repository: MemoryBenchmarkRepository(),
        idGenerator: SequenceIds(),
        haptics: const NoOpHapticsService(),
        seed: 19,
        scheduler: TestSequenceScheduler(clock),
        now: () => DateTime.utc(2026));
    expect(controller.maxLevel, 30);
  });

  test('sequence generation is deterministic and avoids adjacent repeats', () {
    final a = SequenceGenerator(RandomSeeded(3));
    final b = SequenceGenerator(RandomSeeded(3));
    var one = a.initial();
    var two = b.initial();
    for (var i = 0; i < 30; i++) {
      one = a.extend(one);
      two = b.extend(two);
    }
    expect(one, two);
    for (var i = 1; i < one.length; i++) {
      expect(one[i], isNot(one[i - 1]));
    }
  });

  test('locks playback input and accepts fast legitimate sequence taps', () {
    final clock = SequenceClock();
    final scheduler = TestSequenceScheduler(clock);
    final c = makeController(clock, scheduler, MemoryBenchmarkRepository());
    c.start();
    expect(c.tapTile(0), isFalse);
    finishPlayback(c, scheduler);
    final first = c.sequence[0];
    expect(c.tapTile(first), isTrue);
    expect(c.tapTile(c.sequence[1]), isTrue);
    expect(c.state.highestCompletedLevel, 1);
    scheduler.fireNext();
    expect(c.state.phase, SequencePhase.playback);
  });

  test('wrong input records first error and persists session', () async {
    final clock = SequenceClock();
    final scheduler = TestSequenceScheduler(clock);
    final repository = MemoryBenchmarkRepository();
    final c = makeController(clock, scheduler, repository);
    c.start();
    finishPlayback(c, scheduler);
    final wrong = (c.sequence.first + 1) % 9;
    c.tapTile(wrong);
    await Future<void>.delayed(Duration.zero);
    expect(c.state.firstErrorPosition, 1);
    expect((await repository.find('sequence-session'))?.result?.validity,
        isNotNull);
  });

  test('score calculation uses highest completed level', () {
    final result = const SequenceMemoryResultCalculator().calculate(
        const BenchmarkDefinition(
            id: 'sequence_memory',
            name: '',
            description: '',
            category: '',
            instructions: '',
            estimatedDuration: Duration.zero,
            supportedMetrics: [],
            minimumRecommendedAttempts: 1,
            version: 1),
        [
          BenchmarkAttempt(
              attemptNumber: 1,
              startedAt: DateTime.utc(2026),
              rawMetrics: const [
                MetricValue(
                    key: 'highest_level',
                    displayName: '',
                    numericValue: 4,
                    unit: 'level'),
                MetricValue(
                    key: 'correct_inputs',
                    displayName: '',
                    numericValue: 14,
                    unit: 'count')
              ])
        ]);
    expect(result.primaryMetric.numericValue, 4);
    expect(result.gameScore, 470);
  });

  test('reduced motion removes playback delay and disposal cancels playback',
      () {
    final clock = SequenceClock();
    final scheduler = TestSequenceScheduler(clock);
    final c = makeController(clock, scheduler, MemoryBenchmarkRepository(),
        reducedMotion: true);
    c.start();
    expect(c.playbackStep, Duration.zero);
    final pending = scheduler.queue.single;
    c.dispose();
    expect(pending.cancelled, isTrue);
  });
}
