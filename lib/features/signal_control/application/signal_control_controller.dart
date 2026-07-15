import 'package:flutter/foundation.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../core/services/trial_scheduler.dart';
import '../domain/signal_control_logic.dart';

enum SignalControlPhase { instructions, practice, ready, active, completed }

@immutable
class SignalControlState {
  const SignalControlState(
      {this.phase = SignalControlPhase.instructions,
      this.current,
      this.trialNumber = 0,
      this.totalTrials = 0,
      this.result});
  final SignalControlPhase phase;
  final SignalTrial? current;
  final int trialNumber, totalTrials;
  final BenchmarkResult? result;
}

class SignalControlController extends ChangeNotifier {
  SignalControlController(
      {required this.clock,
      required SeededRandom random,
      required this.repository,
      required this.idGenerator,
      required this.seed,
      TrialScheduler scheduler = const TimerTrialScheduler(),
      DateTime Function()? now})
      : _generator = SignalTrialGenerator(random),
        _scheduler = scheduler,
        _now = now ?? DateTime.now;
  final BenchmarkClock clock;
  final BenchmarkRepository repository;
  final BenchmarkSessionIdGenerator idGenerator;
  final int seed;
  final SignalTrialGenerator _generator;
  final TrialScheduler _scheduler;
  final DateTime Function() _now;
  final List<SignalOutcome> _outcomes = [];
  final List<SignalTrial> _practice = const [
    SignalTrial(
        index: 0,
        shape: SignalShape.circle,
        colour: SignalColour.green,
        duration: Duration(milliseconds: 900)),
    SignalTrial(
        index: 1,
        shape: SignalShape.circle,
        colour: SignalColour.red,
        duration: Duration(milliseconds: 900)),
    SignalTrial(
        index: 2,
        shape: SignalShape.square,
        colour: SignalColour.green,
        duration: Duration(milliseconds: 900)),
  ];
  late final List<SignalTrial> _trials = _generator.generate();
  TrialTask? _task;
  int _index = 0;
  bool _responded = false;
  Duration? _shownAt, _lastAcceptedTap;
  bool _practiceMode = false;
  late final BenchmarkSession _session = BenchmarkSession(
      sessionId: idGenerator.generate(),
      benchmarkId: BenchmarkIds.signalControl,
      benchmarkVersion: signalControlDefinition.version,
      startedAt: _now(),
      status: BenchmarkStatus.active,
      seed: seed);
  SignalControlState _state = const SignalControlState();
  SignalControlState get state => _state;
  List<SignalOutcome> get outcomes => List.unmodifiable(_outcomes);

  void startPractice() {
    if (_state.phase != SignalControlPhase.instructions) return;
    _practiceMode = true;
    _index = 0;
    _present();
  }

  void startSession() {
    if (_state.phase != SignalControlPhase.ready) return;
    _practiceMode = false;
    _index = 0;
    _present();
  }

  bool tap() {
    if (_state.current == null ||
        _responded ||
        (_state.phase != SignalControlPhase.practice &&
            _state.phase != SignalControlPhase.active)) {
      return false;
    }
    final elapsed = clock.elapsed;
    if (_lastAcceptedTap != null &&
        elapsed - _lastAcceptedTap! < const Duration(milliseconds: 250)) {
      return false;
    }
    _lastAcceptedTap = elapsed;
    _responded = true;
    _task?.cancel();
    final response = elapsed - _shownAt!;
    if (!_practiceMode) {
      _outcomes.add(SignalOutcome(
          trial: _state.current!,
          tapped: true,
          responseTime: response,
          invalidReason: response < const Duration(milliseconds: 80)
              ? 'impossible_response_timing'
              : null));
    }
    _advance();
    return true;
  }

  void handleLifecycleInterruption() {
    if (_state.current == null ||
        _practiceMode ||
        _state.phase != SignalControlPhase.active) {
      return;
    }
    _task?.cancel();
    _outcomes.add(SignalOutcome(
        trial: _state.current!,
        tapped: false,
        invalidReason: 'lifecycle_interruption'));
    _advance();
  }

  void _present() {
    final source = _practiceMode ? _practice : _trials;
    if (_index >= source.length) {
      if (_practiceMode) {
        _state = const SignalControlState(phase: SignalControlPhase.ready);
        notifyListeners();
      } else {
        _finish();
      }
      return;
    }
    final trial = source[_index];
    _responded = false;
    _shownAt = clock.elapsed;
    _state = SignalControlState(
        phase: _practiceMode
            ? SignalControlPhase.practice
            : SignalControlPhase.active,
        current: trial,
        trialNumber: _index + 1,
        totalTrials: source.length);
    notifyListeners();
    _task = _scheduler.schedule(trial.duration, _expire);
  }

  void _expire() {
    if (_state.current == null || _responded) return;
    if (!_practiceMode) {
      _outcomes.add(SignalOutcome(trial: _state.current!, tapped: false));
    }
    _advance();
  }

  void _advance() {
    _task?.cancel();
    _index++;
    _state = SignalControlState(
        phase: _practiceMode
            ? SignalControlPhase.practice
            : SignalControlPhase.active,
        trialNumber: _index,
        totalTrials: _practiceMode ? _practice.length : _trials.length);
    notifyListeners();
    _task = _scheduler.schedule(const Duration(milliseconds: 180), _present);
  }

  Future<void> _finish() async {
    final result = const SignalControlCalculator().calculate(_outcomes);
    final attempts = [for (final outcome in _outcomes) _attempt(outcome)];
    final session = _session.copyWith(
        status: BenchmarkStatus.completed,
        completedAt: _now(),
        attempts: attempts,
        result: result);
    await repository.save(session);
    _state = SignalControlState(
        phase: SignalControlPhase.completed,
        trialNumber: _trials.length,
        totalTrials: _trials.length,
        result: result);
    notifyListeners();
  }

  BenchmarkAttempt _attempt(SignalOutcome outcome) => BenchmarkAttempt(
      attemptNumber: outcome.trial.index + 1,
      startedAt: _session.startedAt,
      completedAt: _now(),
      rawEvents: [
        RawBenchmarkEvent(
            type: outcome.tapped ? 'tap' : 'no_response',
            monotonicTimestamp: outcome.responseTime ?? Duration.zero,
            payload: {
              'shape': outcome.trial.shape.name,
              'colour': outcome.trial.colour.name,
              'target': outcome.trial.isTarget
            })
      ],
      rawMetrics: [
        if (outcome.responseTime != null)
          MetricValue(
              key: 'response_ms',
              displayName: 'Response',
              numericValue: outcome.responseTime!.inMicroseconds / 1000,
              unit: 'ms',
              lowerIsBetter: true)
      ],
      validity: outcome.invalidReason == null
          ? AttemptValidity.valid
          : AttemptValidity.invalid,
      invalidReason: outcome.invalidReason);

  @override
  void dispose() {
    _task?.cancel();
    super.dispose();
  }
}
