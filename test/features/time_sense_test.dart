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
  int pulses = 0;
  @override
  Future<bool> initialize() async => true;
  @override
  Future<void> pulse() async => pulses++;
  @override
  Future<void> dispose() async => disposed = true;
}

TimeSenseController makeTimeController(TimeClock clock, TimeScheduler scheduler,
        MemoryBenchmarkRepository repository, {FakeAudio? audio}) =>
    TimeSenseController(
        clock: clock,
        random: RandomSeeded(7),
        repository: repository,
        idGenerator: TimeIds(),
        audio: audio ?? FakeAudio(),
        haptics: const NoOpHapticsService(),
        seed: 7,
        scheduler: scheduler,
        now: () => DateTime.utc(2026));

void main() {
  const trial = TimeSenseTrial(index: 0, target: Duration(milliseconds: 1354));

  test('calculates exact, early, late, and percentage errors', () {
    const exact =
        TimeSenseOutcome(trial: trial, estimated: Duration(milliseconds: 1354));
    const early =
        TimeSenseOutcome(trial: trial, estimated: Duration(milliseconds: 1254));
    const late =
        TimeSenseOutcome(trial: trial, estimated: Duration(milliseconds: 1454));
    expect(exact.absoluteErrorMs, 0);
    expect(early.signedErrorMs, -100);
    expect(late.signedErrorMs, 100);
    expect(early.percentageError, closeTo(7.3855, .001));
  });

  test('generator is deterministic, centisecond-based, and below 15 seconds',
      () {
    final a = TimeSenseGenerator(RandomSeeded(2)).generate();
    final b = TimeSenseGenerator(RandomSeeded(2)).generate();
    expect(a.map((t) => t.target), b.map((t) => t.target));
    expect(a.length, 3);
    expect(
        a.every((trial) =>
            trial.target >= const Duration(seconds: 5) &&
            trial.target < const Duration(seconds: 15) &&
            trial.target.inMilliseconds % 10 == 0),
        isTrue);
  });

  test('consistency rewards stable errors', () {
    final stable = [
      for (var i = 0; i < 3; i++)
        const TimeSenseOutcome(
            trial: trial, estimated: Duration(milliseconds: 1454))
    ];
    final variable = [
      const TimeSenseOutcome(
          trial: trial, estimated: Duration(milliseconds: 1364)),
      const TimeSenseOutcome(
          trial: trial, estimated: Duration(milliseconds: 2354)),
      const TimeSenseOutcome(
          trial: trial, estimated: Duration(milliseconds: 1454)),
    ];
    expect(
        const TimeSenseCalculator().calculate(stable).consistencyScore,
        greaterThan(
            const TimeSenseCalculator().calculate(variable).consistencyScore));
  });

  test('plays start and stop beats before accepting a guess', () async {
    final clock = TimeClock();
    final scheduler = TimeScheduler(clock);
    final audio = FakeAudio();
    final controller = makeTimeController(
        clock, scheduler, MemoryBenchmarkRepository(),
        audio: audio);
    await controller.start();
    expect(controller.state.phase, TimeSensePhase.playingInterval);
    expect(controller.submitGuess(const Duration(seconds: 10)), isFalse);
    scheduler.fireNext();
    expect(controller.state.phase, TimeSensePhase.enterGuess);
    expect(audio.pulses, 2);
    expect(controller.submitGuess(const Duration(seconds: 15)), isFalse);
    expect(controller.submitGuess(const Duration(milliseconds: 1296)), isTrue);
    expect(controller.outcomes.single.estimated,
        const Duration(milliseconds: 1296));
  });

  test('backgrounding invalidates the active interval', () async {
    final clock = TimeClock();
    final scheduler = TimeScheduler(clock);
    final controller =
        makeTimeController(clock, scheduler, MemoryBenchmarkRepository());
    await controller.start();
    controller.handleLifecycleInterruption();
    expect(controller.outcomes.last.invalidReason, 'lifecycle_interruption');
  });

  test('persists a complete three-round session', () async {
    final clock = TimeClock();
    final scheduler = TimeScheduler(clock);
    final repository = MemoryBenchmarkRepository();
    final controller = makeTimeController(clock, scheduler, repository);
    await controller.start();
    while (controller.state.phase != TimeSensePhase.completed) {
      if (controller.state.phase == TimeSensePhase.playingInterval) {
        scheduler.fireNext();
      } else if (controller.state.phase == TimeSensePhase.enterGuess) {
        controller.submitGuess(controller.state.trial!.target);
      } else {
        scheduler.fireNext();
      }
      await Future<void>.delayed(Duration.zero);
    }
    final session = await repository.find('time-session');
    expect(session?.attempts.length, 3);
    expect(session?.result?.validity, AttemptValidity.valid);
    expect(session?.benchmarkVersion, 2);
  });
}
