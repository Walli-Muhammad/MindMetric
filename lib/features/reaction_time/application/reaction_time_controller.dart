import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../domain/reaction_time_logic.dart';

enum ReactionPhase { instructions, waiting, respond, feedback, completed }

@immutable
class ReactionTimeState {
  const ReactionTimeState(
      {this.phase = ReactionPhase.instructions,
      this.validTrials = 0,
      this.falseStarts = 0,
      this.lastReaction,
      this.waitDelay,
      this.result,
      this.personalBestDifference});
  final ReactionPhase phase;
  final int validTrials, falseStarts;
  final Duration? lastReaction, waitDelay;
  final BenchmarkResult? result;
  final double? personalBestDifference;
}

abstract interface class ReactionTask {
  void cancel();
}

abstract interface class ReactionScheduler {
  ReactionTask schedule(Duration delay, VoidCallback callback);
}

class TimerReactionScheduler implements ReactionScheduler {
  const TimerReactionScheduler();
  @override
  ReactionTask schedule(Duration delay, VoidCallback callback) =>
      _TimerTask(Timer(delay, callback));
}

class _TimerTask implements ReactionTask {
  _TimerTask(this.timer);
  final Timer timer;
  @override
  void cancel() => timer.cancel();
}

/// Owns all monotonic timing and trial state for Reaction Time.
class ReactionTimeController extends ChangeNotifier {
  ReactionTimeController(
      {required this.clock,
      required this.random,
      required this.repository,
      required this.idGenerator,
      required this.seed,
      this.personalBestLoader,
      ReactionScheduler scheduler = const TimerReactionScheduler(),
      DateTime Function()? now})
      : _waits = ReactionWaitGenerator(random),
        _scheduler = scheduler,
        _now = now ?? DateTime.now;
  static const requiredValidTrials = 5;
  static const maximumFalseStarts = 5;
  final BenchmarkClock clock;
  final SeededRandom random;
  final BenchmarkRepository repository;
  final BenchmarkSessionIdGenerator idGenerator;
  final int seed;
  final Future<BenchmarkSession?> Function(String benchmarkId)?
      personalBestLoader;
  final ReactionWaitGenerator _waits;
  final ReactionScheduler _scheduler;
  final DateTime Function() _now;
  final List<BenchmarkAttempt> _attempts = [];
  ReactionTask? _task;
  Duration? _signalAt;
  bool _tapHandled = false;
  late final BenchmarkSession _session = BenchmarkSession(
      sessionId: idGenerator.generate(),
      benchmarkId: BenchmarkIds.reactionTime,
      benchmarkVersion: reactionTimeDefinition.version,
      startedAt: _now(),
      status: BenchmarkStatus.active,
      seed: seed);
  ReactionTimeState _state = const ReactionTimeState();
  ReactionTimeState get state => _state;
  List<BenchmarkAttempt> get attempts => List.unmodifiable(_attempts);

  void start() {
    if (_state.phase != ReactionPhase.instructions) return;
    _scheduleTrial();
  }

  void tap() {
    if (_tapHandled) return;
    if (_state.phase == ReactionPhase.waiting) {
      _tapHandled = true;
      _task?.cancel();
      _recordInvalid('false_start');
      final count = _state.falseStarts + 1;
      _state = ReactionTimeState(
          phase: ReactionPhase.feedback,
          validTrials: _state.validTrials,
          falseStarts: count);
      notifyListeners();
      if (count >= maximumFalseStarts) {
        _finish();
      } else {
        _task = _scheduler.schedule(
            const Duration(milliseconds: 700), _scheduleTrial);
      }
      return;
    }
    if (_state.phase != ReactionPhase.respond || _signalAt == null) return;
    _tapHandled = true;
    final reaction = clock.elapsed - _signalAt!;
    _attempts.add(BenchmarkAttempt(
        attemptNumber: _attempts.length + 1,
        startedAt: _now(),
        completedAt: _now(),
        rawEvents: [
          RawBenchmarkEvent(
              type: 'response_tap', monotonicTimestamp: clock.elapsed)
        ],
        rawMetrics: [
          MetricValue(
              key: 'reaction_ms',
              displayName: 'Reaction',
              numericValue: reaction.inMicroseconds / 1000,
              unit: 'ms',
              lowerIsBetter: true)
        ],
        validity: AttemptValidity.valid));
    final valid = _state.validTrials + 1;
    _state = ReactionTimeState(
        phase: ReactionPhase.feedback,
        validTrials: valid,
        falseStarts: _state.falseStarts,
        lastReaction: reaction);
    notifyListeners();
    if (valid >= requiredValidTrials) {
      _finish();
    } else {
      _task = _scheduler.schedule(
          const Duration(milliseconds: 700), _scheduleTrial);
    }
  }

  /// Anchors reaction timing to the frame where the response signal was shown.
  ///
  /// The presentation calls this after Flutter completes that frame, keeping
  /// build and raster delay out of the player's measured reaction time.
  void markSignalPresented() {
    if (_state.phase != ReactionPhase.respond || _signalAt != null) return;
    _signalAt = clock.elapsed;
  }

  /// Safely invalidates the current trial after an app lifecycle interruption.
  void handleLifecycleInterruption() {
    if (_state.phase != ReactionPhase.waiting &&
        _state.phase != ReactionPhase.respond) {
      return;
    }
    _task?.cancel();
    _recordInvalid('lifecycle_interruption');
    _state = ReactionTimeState(
        phase: ReactionPhase.feedback,
        validTrials: _state.validTrials,
        falseStarts: _state.falseStarts);
    notifyListeners();
    _task =
        _scheduler.schedule(const Duration(milliseconds: 700), _scheduleTrial);
  }

  void _scheduleTrial() {
    if (_state.phase == ReactionPhase.completed) {
      return;
    }
    _tapHandled = false;
    _signalAt = null;
    final delay = _waits.next();
    _state = ReactionTimeState(
        phase: ReactionPhase.waiting,
        validTrials: _state.validTrials,
        falseStarts: _state.falseStarts,
        waitDelay: delay);
    notifyListeners();
    _task = _scheduler.schedule(delay, _showSignal);
  }

  void _showSignal() {
    if (_state.phase != ReactionPhase.waiting) return;
    _signalAt = null;
    _tapHandled = false;
    _state = ReactionTimeState(
        phase: ReactionPhase.respond,
        validTrials: _state.validTrials,
        falseStarts: _state.falseStarts);
    notifyListeners();
  }

  void _recordInvalid(String reason) => _attempts.add(BenchmarkAttempt(
      attemptNumber: _attempts.length + 1,
      startedAt: _now(),
      completedAt: _now(),
      rawEvents: [
        RawBenchmarkEvent(type: reason, monotonicTimestamp: clock.elapsed)
      ],
      validity: AttemptValidity.invalid,
      invalidReason: reason));

  Future<void> _finish() async {
    _task?.cancel();
    final result = const ReactionTimeResultCalculator()
        .calculate(reactionTimeDefinition, _attempts);
    double? comparison;
    final previous = await personalBestLoader?.call(BenchmarkIds.reactionTime);
    if (previous?.result?.validity == AttemptValidity.valid &&
        result.validity == AttemptValidity.valid) {
      comparison = result.primaryMetric.numericValue -
          previous!.result!.primaryMetric.numericValue;
    }
    final completed = _session.copyWith(
        status: BenchmarkStatus.completed,
        completedAt: _now(),
        attempts: List.unmodifiable(_attempts),
        result: result);
    await repository.save(completed);
    _state = ReactionTimeState(
        phase: ReactionPhase.completed,
        validTrials: _state.validTrials,
        falseStarts: _state.falseStarts,
        result: result,
        personalBestDifference: comparison);
    notifyListeners();
  }

  @override
  void dispose() {
    _task?.cancel();
    super.dispose();
  }
}
