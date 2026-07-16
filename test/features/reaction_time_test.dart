import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_services.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/features/reaction_time/application/reaction_time_controller.dart';
import 'package:mindmetric/features/reaction_time/domain/reaction_time_logic.dart';

class TestClock implements BenchmarkClock {
  Duration value = Duration.zero;
  @override
  Duration get elapsed => value;
}

class TestIds implements BenchmarkSessionIdGenerator {
  @override
  String generate() => 'reaction-session';
}

class ScheduledReaction {
  ScheduledReaction(this.delay, this.callback);
  final Duration delay;
  final void Function() callback;
  bool cancelled = false;
}

class TestReactionTask implements ReactionTask {
  TestReactionTask(this.item);
  final ScheduledReaction item;
  @override
  void cancel() => item.cancelled = true;
}

class TestReactionScheduler implements ReactionScheduler {
  TestReactionScheduler(this.clock);
  final TestClock clock;
  final List<ScheduledReaction> queue = [];
  @override
  ReactionTask schedule(Duration delay, void Function() callback) {
    final item = ScheduledReaction(delay, callback);
    queue.add(item);
    return TestReactionTask(item);
  }

  void fireNext() {
    final item = queue.removeAt(0);
    if (!item.cancelled) {
      clock.value += item.delay;
      item.callback();
    }
  }
}

ReactionTimeController controller(TestClock clock,
        TestReactionScheduler scheduler, MemoryBenchmarkRepository repository,
        {Future<BenchmarkSession?> Function(String)? personalBestLoader}) =>
    ReactionTimeController(
        clock: clock,
        random: RandomSeeded(44),
        repository: repository,
        idGenerator: TestIds(),
        seed: 44,
        scheduler: scheduler,
        personalBestLoader: personalBestLoader,
        now: () => DateTime.utc(2026));

void main() {
  test('wait delays are deterministic and in range', () {
    final a = ReactionWaitGenerator(RandomSeeded(7));
    final b = ReactionWaitGenerator(RandomSeeded(7));
    final one = List.generate(8, (_) => a.next());
    final two = List.generate(8, (_) => b.next());
    expect(one, two);
    expect(
        one.every((d) => d.inMilliseconds >= 1500 && d.inMilliseconds <= 4000),
        isTrue);
  });

  test('measures valid reactions and prevents double taps', () {
    final clock = TestClock();
    final scheduler = TestReactionScheduler(clock);
    final c = controller(clock, scheduler, MemoryBenchmarkRepository());
    c.start();
    scheduler.fireNext();
    c.markSignalPresented();
    clock.value += const Duration(milliseconds: 237);
    c.tap();
    c.tap();
    expect(c.attempts.length, 1);
    expect(c.attempts.single.rawMetrics.single.numericValue, 237);
    expect(c.state.validTrials, 1);
  });

  test('starts timing only after the response frame is presented', () {
    final clock = TestClock();
    final scheduler = TestReactionScheduler(clock);
    final c = controller(clock, scheduler, MemoryBenchmarkRepository());
    c.start();
    scheduler.fireNext();
    clock.value += const Duration(milliseconds: 180);
    c.markSignalPresented();
    clock.value += const Duration(milliseconds: 150);
    c.tap();
    expect(c.attempts.single.rawMetrics.single.numericValue, 150);
  });

  test('records false starts and lifecycle interruptions as invalid', () {
    final clock = TestClock();
    final scheduler = TestReactionScheduler(clock);
    final c = controller(clock, scheduler, MemoryBenchmarkRepository());
    c.start();
    c.tap();
    expect(c.state.falseStarts, 1);
    expect(c.attempts.single.invalidReason, 'false_start');
    scheduler.fireNext();
    scheduler.fireNext();
    c.handleLifecycleInterruption();
    expect(c.attempts.last.invalidReason, 'lifecycle_interruption');
  });

  test('calculates median and consistency', () {
    expect(ReactionTimeResultCalculator.median([300, 100, 200, 400, 250]), 250);
    expect(ReactionTimeResultCalculator.consistency([200, 200, 200]), 1);
    expect(ReactionTimeResultCalculator.consistency([100, 300]), lessThan(1));
  });

  test('persists five-trial completion and compares personal best', () async {
    final clock = TestClock();
    final scheduler = TestReactionScheduler(clock);
    final repository = MemoryBenchmarkRepository();
    final previous = BenchmarkSession(
        sessionId: 'old',
        benchmarkId: 'reaction_time',
        benchmarkVersion: 1,
        startedAt: DateTime.utc(2025),
        status: BenchmarkStatus.completed,
        seed: 1,
        result: const BenchmarkResult(
            primaryMetric: MetricValue(
                key: 'median_ms',
                displayName: 'Median',
                numericValue: 250,
                unit: 'ms',
                lowerIsBetter: true),
            gameScore: 750,
            consistencyScore: 1,
            validity: AttemptValidity.valid,
            summary: 'old',
            benchmarkVersion: 1));
    final c = controller(clock, scheduler, repository,
        personalBestLoader: (_) async => previous);
    c.start();
    for (var i = 0; i < 5; i++) {
      scheduler.fireNext();
      c.markSignalPresented();
      clock.value += const Duration(milliseconds: 200);
      c.tap();
      if (i < 4) scheduler.fireNext();
    }
    await Future<void>.delayed(Duration.zero);
    final saved = await repository.find('reaction-session');
    expect(saved?.attempts.length, 5);
    expect(saved?.result?.validity, AttemptValidity.valid);
    expect(c.state.personalBestDifference, -50);
  });

  test('incomplete calculation is invalid and cannot become a record', () {
    final result = const ReactionTimeResultCalculator().calculate(
        const BenchmarkDefinition(
            id: 'reaction_time',
            name: 'Reaction',
            description: '',
            category: '',
            instructions: '',
            estimatedDuration: Duration.zero,
            supportedMetrics: [],
            minimumRecommendedAttempts: 5,
            version: 1),
        [
          BenchmarkAttempt(
              attemptNumber: 1,
              startedAt: DateTime.utc(2026),
              rawMetrics: const [
                MetricValue(
                    key: 'reaction_ms',
                    displayName: 'Reaction',
                    numericValue: 100,
                    unit: 'ms')
              ])
        ]);
    expect(result.validity, AttemptValidity.invalid);
    expect(result.gameScore, 0);
  });
}
