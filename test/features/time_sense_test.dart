import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_services.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/core/services/audio_cue_service.dart';
import 'package:mindmetric/core/services/haptics_service.dart';
import 'package:mindmetric/core/services/trial_scheduler.dart';
import 'package:mindmetric/features/time_sense/application/time_sense_controller.dart';
import 'package:mindmetric/features/time_sense/domain/time_sense_logic.dart';

class TimeClock implements BenchmarkClock {
  Duration value = Duration.zero;
  @override
  Duration get elapsed => value;
}

class TimeIds implements BenchmarkSessionIdGenerator {
  @override
  String generate() => 'time-session';
}

class TimeTaskItem {
  TimeTaskItem(this.delay, this.callback);
  final Duration delay;
  final void Function() callback;
  bool cancelled = false;
}

class TimeTask implements TrialTask {
  TimeTask(this.item);
  final TimeTaskItem item;
  @override
  void cancel() => item.cancelled = true;
}

class TimeScheduler implements TrialScheduler {
  TimeScheduler(this.clock);
  final TimeClock clock;
  final List<TimeTaskItem> queue = [];
  @override
  TrialTask schedule(Duration delay, void Function() callback) {
    final item = TimeTaskItem(delay, callback);
    queue.add(item);
    return TimeTask(item);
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

class FakeAudio implements AudioCueService {
  bool disposed = false;
  @override
  Future<bool> initialize() async => true;
  @override
  Future<void> pulse() async {}
  @override
  Future<void> dispose() async => disposed = true;
}

TimeSenseController makeTimeController(TimeClock clock, TimeScheduler scheduler,
        MemoryBenchmarkRepository repository) =>
    TimeSenseController(
        clock: clock,
        random: RandomSeeded(7),
        repository: repository,
        idGenerator: TimeIds(),
        audio: FakeAudio(),
        haptics: const NoOpHapticsService(),
        seed: 7,
        scheduler: scheduler,
        now: () => DateTime.utc(2026));

void main() {
  const trial = TimeSenseTrial(
      index: 0, target: Duration(seconds: 5), mode: TimeSenseMode.produce);
  test('calculates exact, early, late, and percentage errors', () {
    const exact =
        TimeSenseOutcome(trial: trial, estimated: Duration(seconds: 5));
    const early =
        TimeSenseOutcome(trial: trial, estimated: Duration(seconds: 4));
    const late =
        TimeSenseOutcome(trial: trial, estimated: Duration(seconds: 6));
    expect(exact.absoluteErrorMs, 0);
    expect(early.signedErrorMs, -1000);
    expect(late.signedErrorMs, 1000);
    expect(early.percentageError, 20);
  });

  test('consistency rewards stable errors', () {
    final stable = [
      for (var i = 0; i < 6; i++)
        const TimeSenseOutcome(
            trial: trial, estimated: Duration(milliseconds: 5500))
    ];
    final variable = [
      const TimeSenseOutcome(
          trial: trial, estimated: Duration(milliseconds: 5100)),
      const TimeSenseOutcome(
          trial: trial, estimated: Duration(milliseconds: 7000)),
      ...[
        for (var i = 0; i < 4; i++)
          const TimeSenseOutcome(
              trial: trial, estimated: Duration(milliseconds: 5500))
      ]
    ];
    expect(
        const TimeSenseCalculator().calculate(stable).consistencyScore,
        greaterThan(
            const TimeSenseCalculator().calculate(variable).consistencyScore));
  });

  test('duration order is deterministic', () {
    final a = TimeSenseGenerator(RandomSeeded(2)).generate();
    final b = TimeSenseGenerator(RandomSeeded(2)).generate();
    expect(a.map((t) => '${t.target.inSeconds}-${t.mode.name}'),
        b.map((t) => '${t.target.inSeconds}-${t.mode.name}'));
  });

  test('immediate tap and lifecycle interruption invalidate trials', () async {
    final clock = TimeClock();
    final scheduler = TimeScheduler(clock);
    final controller =
        makeTimeController(clock, scheduler, MemoryBenchmarkRepository());
    await controller.start();
    if (controller.state.phase == TimeSensePhase.demonstration) {
      scheduler.fireNext();
    }
    controller.beginEstimate();
    controller.tapEstimate();
    expect(controller.outcomes.last.invalidReason, 'immediate_tap');
    scheduler.fireNext();
    if (controller.state.phase == TimeSensePhase.demonstration) {
      scheduler.fireNext();
    }
    controller.beginEstimate();
    controller.handleLifecycleInterruption();
    expect(controller.outcomes.last.invalidReason, 'lifecycle_interruption');
  });

  test('persists a complete six-trial session', () async {
    final clock = TimeClock();
    final scheduler = TimeScheduler(clock);
    final repository = MemoryBenchmarkRepository();
    final controller = makeTimeController(clock, scheduler, repository);
    await controller.start();
    while (controller.state.phase != TimeSensePhase.completed) {
      if (controller.state.phase == TimeSensePhase.demonstration) {
        scheduler.fireNext();
      } else if (controller.state.phase == TimeSensePhase.ready) {
        final target = controller.state.trial!.target;
        controller.beginEstimate();
        clock.value += target;
        controller.tapEstimate();
      } else {
        scheduler.fireNext();
      }
      await Future<void>.delayed(Duration.zero);
    }
    final session = await repository.find('time-session');
    expect(session?.attempts.length, 6);
    expect(session?.result?.validity, AttemptValidity.valid);
  });
}
