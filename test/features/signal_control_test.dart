import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_services.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/core/services/trial_scheduler.dart';
import 'package:mindmetric/features/signal_control/application/signal_control_controller.dart';
import 'package:mindmetric/features/signal_control/domain/signal_control_logic.dart';

class SignalClock implements BenchmarkClock {
  Duration value = Duration.zero;
  @override
  Duration get elapsed => value;
}

class SignalIds implements BenchmarkSessionIdGenerator {
  @override
  String generate() => 'signal-session';
}

class ScheduledTrial {
  ScheduledTrial(this.delay, this.callback);
  final Duration delay;
  final void Function() callback;
  bool cancelled = false;
}

class TestTask implements TrialTask {
  TestTask(this.item);
  final ScheduledTrial item;
  @override
  void cancel() => item.cancelled = true;
}

class TestScheduler implements TrialScheduler {
  TestScheduler(this.clock);
  final SignalClock clock;
  final List<ScheduledTrial> queue = [];
  @override
  TrialTask schedule(Duration delay, void Function() callback) {
    final item = ScheduledTrial(delay, callback);
    queue.add(item);
    return TestTask(item);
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

SignalControlController makeController(SignalClock clock,
        TestScheduler scheduler, MemoryBenchmarkRepository repository) =>
    SignalControlController(
        clock: clock,
        random: RandomSeeded(21),
        repository: repository,
        idGenerator: SignalIds(),
        seed: 21,
        scheduler: scheduler,
        now: () => DateTime.utc(2026));
void completePractice(
    SignalControlController controller, TestScheduler scheduler) {
  controller.startPractice();
  for (var i = 0; i < 6; i++) {
    scheduler.fireNext();
  }
  expect(controller.state.phase, SignalControlPhase.ready);
}

void main() {
  test('trial generation is deterministic and pace increases', () {
    final a = SignalTrialGenerator(RandomSeeded(4)).generate();
    final b = SignalTrialGenerator(RandomSeeded(4)).generate();
    expect(
        a.map((t) =>
            '${t.shape.name}-${t.colour.name}-${t.duration.inMilliseconds}'),
        b.map((t) =>
            '${t.shape.name}-${t.colour.name}-${t.duration.inMilliseconds}'));
    expect(a.last.duration, lessThan(a.first.duration));
    expect(a.any((t) => t.isTarget), isTrue);
    expect(a.any((t) => !t.isTarget), isTrue);
  });

  test('records no-go taps, misses, impossible timing, and blocks spam', () {
    final clock = SignalClock();
    final scheduler = TestScheduler(clock);
    final controller =
        makeController(clock, scheduler, MemoryBenchmarkRepository());
    completePractice(controller, scheduler);
    controller.startSession();
    while (controller.state.current!.isTarget) {
      scheduler.fireNext();
      scheduler.fireNext();
    }
    expect(controller.tap(), isTrue);
    expect(controller.tap(), isFalse);
    expect(controller.outcomes.last.isFalsePositive, isTrue);
    scheduler.fireNext();
    while (!controller.state.current!.isTarget) {
      scheduler.fireNext();
      scheduler.fireNext();
    }
    scheduler.fireNext();
    expect(controller.outcomes.last.isMiss, isTrue);
    scheduler.fireNext();
    final current = controller.state.current!;
    if (current.isTarget) {
      expect(controller.tap(), isTrue);
      expect(
          controller.outcomes.last.invalidReason, 'impossible_response_timing');
    }
  });

  test('app interruption invalidates the active trial', () {
    final clock = SignalClock();
    final scheduler = TestScheduler(clock);
    final controller =
        makeController(clock, scheduler, MemoryBenchmarkRepository());
    completePractice(controller, scheduler);
    controller.startSession();
    controller.handleLifecycleInterruption();
    expect(controller.outcomes.single.invalidReason, 'lifecycle_interruption');
  });

  test('false positives outweigh raw speed in game score', () {
    const calculator = SignalControlCalculator();
    final trials = SignalTrialGenerator(RandomSeeded(8)).generate(count: 30);
    final controlled = [
      for (final trial in trials)
        SignalOutcome(
            trial: trial,
            tapped: trial.isTarget,
            responseTime:
                trial.isTarget ? const Duration(milliseconds: 500) : null)
    ];
    final spam = [
      for (final trial in trials)
        SignalOutcome(
            trial: trial,
            tapped: true,
            responseTime: const Duration(milliseconds: 120))
    ];
    expect(calculator.calculate(controlled).gameScore,
        greaterThan(calculator.calculate(spam).gameScore));
  });

  test('persists raw outcomes after a complete session', () async {
    final clock = SignalClock();
    final scheduler = TestScheduler(clock);
    final repository = MemoryBenchmarkRepository();
    final controller = makeController(clock, scheduler, repository);
    completePractice(controller, scheduler);
    controller.startSession();
    while (controller.state.phase != SignalControlPhase.completed) {
      final trial = controller.state.current;
      if (trial != null) {
        if (trial.isTarget) {
          clock.value += const Duration(milliseconds: 300);
          controller.tap();
        } else {
          scheduler.fireNext();
        }
      }
      scheduler.fireNext();
      await Future<void>.delayed(Duration.zero);
    }
    final session = await repository.find('signal-session');
    expect(session?.attempts.length, 36);
    expect(session?.result?.validity, AttemptValidity.valid);
  });
}
