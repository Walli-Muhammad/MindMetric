import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/application/benchmark_services.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/core/services/audio_cue_service.dart';
import 'package:mindmetric/core/services/haptics_service.dart';
import 'package:mindmetric/core/services/trial_scheduler.dart';
import 'package:mindmetric/features/rhythm_recall/application/rhythm_recall_controller.dart';
import 'package:mindmetric/features/rhythm_recall/domain/rhythm_recall_logic.dart';

class RhythmClock implements BenchmarkClock {
  Duration value = Duration.zero;
  @override
  Duration get elapsed => value;
}

class RhythmIds implements BenchmarkSessionIdGenerator {
  @override
  String generate() => 'rhythm-session';
}

class RhythmItem {
  RhythmItem(this.delay, this.callback);
  final Duration delay;
  final void Function() callback;
  bool cancelled = false;
}

class RhythmTask implements TrialTask {
  RhythmTask(this.item);
  final RhythmItem item;
  @override
  void cancel() => item.cancelled = true;
}

class RhythmScheduler implements TrialScheduler {
  RhythmScheduler(this.clock);
  final RhythmClock clock;
  final List<RhythmItem> queue = [];
  @override
  TrialTask schedule(Duration delay, void Function() callback) {
    final item = RhythmItem(delay, callback);
    queue.add(item);
    return RhythmTask(item);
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

class RhythmAudio implements AudioCueService {
  bool disposed = false;
  @override
  Future<bool> initialize() async => true;
  @override
  Future<void> pulse() async {}
  @override
  Future<void> dispose() async => disposed = true;
}

RhythmRecallController makeRhythmController(
        RhythmClock clock,
        RhythmScheduler scheduler,
        MemoryBenchmarkRepository repository,
        RhythmAudio audio) =>
    RhythmRecallController(
        clock: clock,
        random: RandomSeeded(11),
        repository: repository,
        idGenerator: RhythmIds(),
        audio: audio,
        haptics: const NoOpHapticsService(),
        seed: 11,
        scheduler: scheduler,
        now: () => DateTime.utc(2026));
void finishPlayback(
    RhythmRecallController controller, RhythmScheduler scheduler) {
  while (controller.state.phase == RhythmPhase.playback) {
    scheduler.fireNext();
  }
}

void tapPattern(RhythmRecallController controller, RhythmClock clock) {
  final pattern = controller.state.pattern!;
  controller.tap();
  for (final interval in pattern.intervals) {
    clock.value += interval;
    controller.tap();
  }
  controller.submit();
}

void main() {
  const matcher = RhythmMatcher();
  const expected = [Duration(milliseconds: 500), Duration(milliseconds: 700)];
  test('matches perfect and uniform tempo shifts', () {
    final perfect = matcher.compare(expected, const [
      Duration.zero,
      Duration(milliseconds: 500),
      Duration(milliseconds: 1200)
    ]);
    final faster = matcher.compare(expected, const [
      Duration.zero,
      Duration(milliseconds: 400),
      Duration(milliseconds: 960)
    ]);
    final slower = matcher.compare(expected, const [
      Duration.zero,
      Duration(milliseconds: 600),
      Duration(milliseconds: 1440)
    ]);
    expect(perfect.accuracy, 1);
    expect(faster.accuracy, closeTo(1, .001));
    expect(faster.tempoRatio, closeTo(.8, .001));
    expect(slower.accuracy, closeTo(1, .001));
  });

  test('penalizes wrong spacing, missing beats, and extra beats', () {
    final wrong = matcher.compare(expected, const [
      Duration.zero,
      Duration(milliseconds: 200),
      Duration(milliseconds: 1200)
    ]);
    final missing = matcher
        .compare(expected, const [Duration.zero, Duration(milliseconds: 500)]);
    final extra = matcher.compare(expected, const [
      Duration.zero,
      Duration(milliseconds: 500),
      Duration(milliseconds: 1200),
      Duration(milliseconds: 1500)
    ]);
    expect(wrong.accuracy, lessThan(.8));
    expect(missing.missingBeats, 1);
    expect(extra.extraBeats, 1);
  });

  test('locks input during playback and disposes resources', () async {
    final clock = RhythmClock();
    final scheduler = RhythmScheduler(clock);
    final audio = RhythmAudio();
    final controller = makeRhythmController(
        clock, scheduler, MemoryBenchmarkRepository(), audio);
    await controller.startPractice();
    expect(controller.tap(), isFalse);
    final pending = scheduler.queue.single;
    controller.dispose();
    expect(pending.cancelled, isTrue);
    expect(audio.disposed, isTrue);
  });

  test('persists completed rhythm patterns', () async {
    final clock = RhythmClock();
    final scheduler = RhythmScheduler(clock);
    final repository = MemoryBenchmarkRepository();
    final audio = RhythmAudio();
    final controller =
        makeRhythmController(clock, scheduler, repository, audio);
    await controller.startPractice();
    finishPlayback(controller, scheduler);
    tapPattern(controller, clock);
    controller.startSession();
    while (controller.state.phase != RhythmPhase.completed) {
      if (controller.state.phase == RhythmPhase.playback) {
        finishPlayback(controller, scheduler);
      } else if (controller.state.phase == RhythmPhase.input) {
        tapPattern(controller, clock);
      } else {
        scheduler.fireNext();
      }
      await Future<void>.delayed(Duration.zero);
    }
    final session = await repository.find('rhythm-session');
    expect(session?.attempts.length, 5);
    expect(session?.result?.validity, AttemptValidity.valid);
  });
}
