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
  demonstration,
  ready,
  estimating,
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
  Duration? _startedAt;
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
    _prepare();
  }

  void _prepare() {
    if (_index >= _trials.length) {
      _finish();
      return;
    }
    final trial = _trials[_index];
    if (trial.mode == TimeSenseMode.reproduce) {
      _state = TimeSenseState(
          phase: TimeSensePhase.demonstration,
          trial: trial,
          trialNumber: _index + 1);
      notifyListeners();
      _cue();
      _task = _scheduler.schedule(trial.target, () {
        _cue();
        _state = TimeSenseState(
            phase: TimeSensePhase.ready, trial: trial, trialNumber: _index + 1);
        notifyListeners();
      });
    } else {
      _state = TimeSenseState(
          phase: TimeSensePhase.ready, trial: trial, trialNumber: _index + 1);
      notifyListeners();
    }
  }

  void beginEstimate() {
    if (_state.phase != TimeSensePhase.ready) return;
    _startedAt = clock.elapsed;
    _cue();
    _state = TimeSenseState(
        phase: TimeSensePhase.estimating,
        trial: _state.trial,
        trialNumber: _state.trialNumber);
    notifyListeners();
  }

  bool tapEstimate() {
    if (_state.phase != TimeSensePhase.estimating || _startedAt == null) {
      return false;
    }
    final estimated = clock.elapsed - _startedAt!;
    final outcome = TimeSenseOutcome(
        trial: _state.trial!,
        estimated: estimated,
        invalidReason: estimated < const Duration(milliseconds: 500)
            ? 'immediate_tap'
            : null);
    _outcomes.add(outcome);
    _state = TimeSenseState(
        phase: TimeSensePhase.feedback,
        trial: _state.trial,
        trialNumber: _state.trialNumber,
        lastOutcome: outcome);
    notifyListeners();
    _index++;
    _task = _scheduler.schedule(const Duration(milliseconds: 700), _prepare);
    return true;
  }

  void handleLifecycleInterruption() {
    if (_state.phase != TimeSensePhase.estimating) return;
    _outcomes.add(TimeSenseOutcome(
        trial: _state.trial!,
        estimated: Duration.zero,
        invalidReason: 'lifecycle_interruption'));
    _index++;
    _state = TimeSenseState(
        phase: TimeSensePhase.feedback,
        trial: _state.trial,
        trialNumber: _state.trialNumber,
        lastOutcome: _outcomes.last);
    notifyListeners();
    _task = _scheduler.schedule(const Duration(milliseconds: 700), _prepare);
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
                  type: 'estimate',
                  monotonicTimestamp: outcome.estimated,
                  payload: {
                    'mode': outcome.trial.mode.name,
                    'targetMs': outcome.trial.target.inMilliseconds
                  })
            ],
            rawMetrics: [
              MetricValue(
                  key: 'target_ms',
                  displayName: 'Target',
                  numericValue: outcome.trial.target.inMilliseconds.toDouble(),
                  unit: 'ms'),
              MetricValue(
                  key: 'estimated_ms',
                  displayName: 'Estimate',
                  numericValue: outcome.estimated.inMilliseconds.toDouble(),
                  unit: 'ms'),
              MetricValue(
                  key: 'signed_error_ms',
                  displayName: 'Signed error',
                  numericValue: outcome.signedErrorMs,
                  unit: 'ms'),
              MetricValue(
                  key: 'absolute_error_ms',
                  displayName: 'Absolute error',
                  numericValue: outcome.absoluteErrorMs,
                  unit: 'ms'),
              MetricValue(
                  key: 'percentage_error',
                  displayName: 'Percentage error',
                  numericValue: outcome.percentageError,
                  unit: '%')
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
