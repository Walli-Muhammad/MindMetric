import 'package:flutter/foundation.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../core/services/audio_cue_service.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/services/trial_scheduler.dart';
import '../domain/time_sense_logic.dart';

enum TimeSensePhase {
  instructions,
  playingInterval,
  enterGuess,
  feedback,
  completed
}

@immutable
class TimeSenseState {
  const TimeSenseState(
      {this.phase = TimeSensePhase.instructions,
      this.trial,
      this.trialNumber = 0,
      this.lastOutcome,
      this.result});

  final TimeSensePhase phase;
  final TimeSenseTrial? trial;
  final int trialNumber;
  final TimeSenseOutcome? lastOutcome;
  final BenchmarkResult? result;
}

/// Runs hidden start/stop beat intervals using a monotonic clock.
class TimeSenseController extends ChangeNotifier {
  TimeSenseController(
      {required this.clock,
      required SeededRandom random,
      required this.repository,
      required this.idGenerator,
      required this.audio,
      required this.haptics,
      required this.seed,
      TrialScheduler scheduler = const TimerTrialScheduler(),
      DateTime Function()? now})
      : _generator = TimeSenseGenerator(random),
        _scheduler = scheduler,
        _now = now ?? DateTime.now;

  final BenchmarkClock clock;
  final BenchmarkRepository repository;
  final BenchmarkSessionIdGenerator idGenerator;
  final AudioCueService audio;
  final HapticsService haptics;
  final int seed;
  final TimeSenseGenerator _generator;
  final TrialScheduler _scheduler;
  final DateTime Function() _now;
  late final List<TimeSenseTrial> _trials = _generator.generate();
  final List<TimeSenseOutcome> _outcomes = [];
  TrialTask? _task;
  int _index = 0;
  Duration? _beatStartedAt;
  late final BenchmarkSession _session = BenchmarkSession(
      sessionId: idGenerator.generate(),
      benchmarkId: BenchmarkIds.timeSense,
      benchmarkVersion: timeSenseDefinition.version,
      startedAt: _now(),
      status: BenchmarkStatus.active,
      seed: seed);
  TimeSenseState _state = const TimeSenseState();

  TimeSenseState get state => _state;
  List<TimeSenseOutcome> get outcomes => List.unmodifiable(_outcomes);

  Future<void> start() async {
    if (_state.phase != TimeSensePhase.instructions) return;
    await audio.initialize();
    await _playNextInterval();
  }

  Future<void> _playNextInterval() async {
    if (_index >= _trials.length) {
      await _finish();
      return;
    }
    final trial = _trials[_index];
    _state = TimeSenseState(
        phase: TimeSensePhase.playingInterval,
        trial: trial,
        trialNumber: _index + 1);
    notifyListeners();
    await _cue();
    _beatStartedAt = clock.elapsed;
    _task = _scheduler.schedule(trial.target, _stopBeat);
  }

  void _stopBeat() {
    if (_state.phase != TimeSensePhase.playingInterval ||
        _beatStartedAt == null) {
      return;
    }
    final presented = clock.elapsed - _beatStartedAt!;
    final trial = _state.trial!.withPresentedDuration(presented);
    _cue();
    _state = TimeSenseState(
        phase: TimeSensePhase.enterGuess,
        trial: trial,
        trialNumber: _state.trialNumber);
    notifyListeners();
  }

  /// Records a positive estimate within the activity's fifteen-second range.
  bool submitGuess(Duration estimate) {
    if (_state.phase != TimeSensePhase.enterGuess ||
        estimate <= Duration.zero ||
        estimate >= const Duration(seconds: 15)) {
      return false;
    }
    final outcome = TimeSenseOutcome(trial: _state.trial!, estimated: estimate);
    _outcomes.add(outcome);
    _state = TimeSenseState(
        phase: TimeSensePhase.feedback,
        trial: outcome.trial,
        trialNumber: _state.trialNumber,
        lastOutcome: outcome);
    notifyListeners();
    _index++;
    _task = _scheduler.schedule(
        const Duration(milliseconds: 900), _playNextInterval);
    return true;
  }

  /// Invalidates an interval or unanswered guess when the app is backgrounded.
  void handleLifecycleInterruption() {
    if (_state.phase != TimeSensePhase.playingInterval &&
        _state.phase != TimeSensePhase.enterGuess) {
      return;
    }
    _task?.cancel();
    final trial = _state.trial!;
    _outcomes.add(TimeSenseOutcome(
        trial: trial,
        estimated: Duration.zero,
        invalidReason: 'lifecycle_interruption'));
    _index++;
    _state = TimeSenseState(
        phase: TimeSensePhase.feedback,
        trial: trial,
        trialNumber: _state.trialNumber,
        lastOutcome: _outcomes.last);
    notifyListeners();
    _task = _scheduler.schedule(
        const Duration(milliseconds: 900), _playNextInterval);
  }

  Future<void> _cue() async {
    await audio.pulse();
    await haptics.selection();
  }

  Future<void> _finish() async {
    final result = const TimeSenseCalculator().calculate(_outcomes);
    final attempts = [
      for (final outcome in _outcomes)
        BenchmarkAttempt(
            attemptNumber: outcome.trial.index + 1,
            startedAt: _session.startedAt,
            completedAt: _now(),
            rawEvents: [
              RawBenchmarkEvent(
                  type: 'interval_estimate',
                  monotonicTimestamp: outcome.estimated,
                  payload: {
                    'presentedMicros': outcome.trial.target.inMicroseconds,
                    'estimatedMicros': outcome.estimated.inMicroseconds
                  })
            ],
            rawMetrics: [
              MetricValue(
                  key: 'presented_seconds',
                  displayName: 'Presented interval',
                  numericValue: outcome.trial.target.inMicroseconds / 1000000,
                  unit: 's',
                  precision: 2),
              MetricValue(
                  key: 'estimated_seconds',
                  displayName: 'Estimated interval',
                  numericValue: outcome.estimated.inMicroseconds / 1000000,
                  unit: 's',
                  precision: 2),
              MetricValue(
                  key: 'signed_error_seconds',
                  displayName: 'Signed error',
                  numericValue: outcome.signedErrorMs / 1000,
                  unit: 's',
                  precision: 2),
              MetricValue(
                  key: 'absolute_error_seconds',
                  displayName: 'Absolute error',
                  numericValue: outcome.absoluteErrorMs / 1000,
                  unit: 's',
                  lowerIsBetter: true,
                  precision: 2),
              MetricValue(
                  key: 'percentage_error',
                  displayName: 'Percentage error',
                  numericValue: outcome.percentageError,
                  unit: '%',
                  lowerIsBetter: true,
                  precision: 1)
            ],
            validity: outcome.invalidReason == null
                ? AttemptValidity.valid
                : AttemptValidity.invalid,
            invalidReason: outcome.invalidReason)
    ];
    final session = _session.copyWith(
        status: BenchmarkStatus.completed,
        completedAt: _now(),
        attempts: attempts,
        result: result);
    await repository.save(session);
    _state = TimeSenseState(
        phase: TimeSensePhase.completed,
        trialNumber: _trials.length,
        result: result);
    notifyListeners();
  }

  @override
  void dispose() {
    _task?.cancel();
    audio.dispose();
    super.dispose();
  }
}
