import 'package:flutter/foundation.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../core/services/trial_scheduler.dart';
import '../domain/rule_switch_logic.dart';

enum RuleSwitchPhase {
  instructions,
  practice,
  ready,
  active,
  interTrial,
  completed
}

@immutable
class RuleSwitchState {
  const RuleSwitchState(
      {this.phase = RuleSwitchPhase.instructions,
      this.current,
      this.trialNumber = 0,
      this.totalTrials = 0,
      this.lastCorrect,
      this.result});
  final RuleSwitchPhase phase;
  final RuleSwitchTrial? current;
  final int trialNumber, totalTrials;
  final bool? lastCorrect;
  final BenchmarkResult? result;
}

class RuleSwitchController extends ChangeNotifier {
  RuleSwitchController(
      {required this.clock,
      required SeededRandom random,
      required this.repository,
      required this.idGenerator,
      required this.seed,
      this.reducedMotion = false,
      List<RuleSwitchTrial>? trials,
      TrialScheduler scheduler = const TimerTrialScheduler(),
      DateTime Function()? now})
      : _generator = RuleSwitchGenerator(random),
        _providedTrials = trials,
        _scheduler = scheduler,
        _now = now ?? DateTime.now;
  final BenchmarkClock clock;
  final BenchmarkRepository repository;
  final BenchmarkSessionIdGenerator idGenerator;
  final int seed;
  final bool reducedMotion;
  final RuleSwitchGenerator _generator;
  final List<RuleSwitchTrial>? _providedTrials;
  final TrialScheduler _scheduler;
  final DateTime Function() _now;
  final List<RuleSwitchOutcome> _outcomes = [];
  final List<RuleSwitchTrial> _practice = const [
    RuleSwitchTrial(
        index: 0,
        rule: SwitchRule.shape,
        shape: SwitchShape.circle,
        colour: SwitchColour.orange,
        correctSide: ResponseSide.left,
        isSwitch: false),
    RuleSwitchTrial(
        index: 1,
        rule: SwitchRule.shape,
        shape: SwitchShape.square,
        colour: SwitchColour.blue,
        correctSide: ResponseSide.right,
        isSwitch: false),
    RuleSwitchTrial(
        index: 2,
        rule: SwitchRule.colour,
        shape: SwitchShape.square,
        colour: SwitchColour.blue,
        correctSide: ResponseSide.left,
        isSwitch: true),
    RuleSwitchTrial(
        index: 3,
        rule: SwitchRule.colour,
        shape: SwitchShape.circle,
        colour: SwitchColour.orange,
        correctSide: ResponseSide.right,
        isSwitch: false),
  ];
  late final List<RuleSwitchTrial> _trials =
      _providedTrials ?? _generator.generate();
  TrialTask? _task;
  int _index = 0;
  bool _practiceMode = false, _responded = false;
  Duration? _activatedAt;
  late final BenchmarkSession _session = BenchmarkSession(
      sessionId: idGenerator.generate(),
      benchmarkId: BenchmarkIds.ruleSwitch,
      benchmarkVersion: ruleSwitchDefinition.version,
      startedAt: _now(),
      status: BenchmarkStatus.active,
      seed: seed);
  RuleSwitchState _state = const RuleSwitchState();
  RuleSwitchState get state => _state;
  List<RuleSwitchOutcome> get outcomes => List.unmodifiable(_outcomes);

  void startPractice() {
    if (_state.phase != RuleSwitchPhase.instructions) return;
    _practiceMode = true;
    _index = 0;
    _present();
  }

  void startSession() {
    if (_state.phase != RuleSwitchPhase.ready) return;
    _practiceMode = false;
    _index = 0;
    _present();
  }

  bool respond(ResponseSide side) {
    if (_state.phase != RuleSwitchPhase.active &&
        _state.phase != RuleSwitchPhase.practice) {
      return false;
    }
    final trial = _state.current;
    if (trial == null || _responded || _activatedAt == null) return false;
    _responded = true;
    _task?.cancel();
    final responseTime = clock.elapsed - _activatedAt!;
    final invalidReason = !trial.isValid
        ? 'malformed_trial_configuration'
        : responseTime < const Duration(milliseconds: 100) ||
                responseTime > trial.duration
            ? 'invalid_response_time'
            : null;
    final outcome = RuleSwitchOutcome(
        trial: trial,
        response: side,
        responseTime: responseTime,
        invalidReason: invalidReason);
    if (!_practiceMode) _outcomes.add(outcome);
    _advance(lastCorrect: invalidReason == null && side == trial.correctSide);
    return true;
  }

  void handleLifecycleInterruption() {
    if (_state.phase != RuleSwitchPhase.active || _state.current == null) {
      return;
    }
    _task?.cancel();
    _outcomes.add(RuleSwitchOutcome(
        trial: _state.current!,
        response: null,
        responseTime: Duration.zero,
        invalidReason: 'lifecycle_interruption'));
    _advance();
  }

  void _present() {
    final source = _practiceMode ? _practice : _trials;
    if (_index >= source.length) {
      if (_practiceMode) {
        _state = const RuleSwitchState(phase: RuleSwitchPhase.ready);
        notifyListeners();
      } else {
        _finish();
      }
      return;
    }
    final trial = source[_index];
    if (!trial.isValid) {
      if (!_practiceMode) {
        _outcomes.add(RuleSwitchOutcome(
            trial: trial,
            response: null,
            responseTime: Duration.zero,
            invalidReason: 'malformed_trial_configuration'));
      }
      _index++;
      _task = _scheduler.schedule(Duration.zero, _present);
      return;
    }
    _responded = false;
    _activatedAt = clock.elapsed;
    _state = RuleSwitchState(
        phase:
            _practiceMode ? RuleSwitchPhase.practice : RuleSwitchPhase.active,
        current: trial,
        trialNumber: _index + 1,
        totalTrials: source.length);
    notifyListeners();
    _task = _scheduler.schedule(trial.duration, _timeout);
  }

  void _timeout() {
    final trial = _state.current;
    if (trial == null || _responded) return;
    _responded = true;
    if (!_practiceMode) {
      _outcomes.add(RuleSwitchOutcome(
          trial: trial, response: null, responseTime: trial.duration));
    }
    _advance(lastCorrect: false);
  }

  void _advance({bool? lastCorrect}) {
    _task?.cancel();
    _index++;
    _state = RuleSwitchState(
        phase: RuleSwitchPhase.interTrial,
        trialNumber: _index,
        totalTrials: _practiceMode ? _practice.length : _trials.length,
        lastCorrect: lastCorrect);
    notifyListeners();
    _task = _scheduler.schedule(
        reducedMotion ? Duration.zero : const Duration(milliseconds: 180),
        _present);
  }

  Future<void> _finish() async {
    final result = const RuleSwitchCalculator().calculate(_outcomes);
    final attempts = [for (final outcome in _outcomes) _attempt(outcome)];
    final session = _session.copyWith(
        status: BenchmarkStatus.completed,
        completedAt: _now(),
        attempts: attempts,
        result: result);
    await repository.save(session);
    _state = RuleSwitchState(
        phase: RuleSwitchPhase.completed,
        trialNumber: _trials.length,
        totalTrials: _trials.length,
        result: result);
    notifyListeners();
  }

  BenchmarkAttempt _attempt(RuleSwitchOutcome outcome) => BenchmarkAttempt(
      attemptNumber: outcome.trial.index + 1,
      startedAt: _session.startedAt,
      completedAt: _now(),
      rawEvents: [
        RawBenchmarkEvent(
            type: outcome.response?.name ?? 'timeout',
            monotonicTimestamp: outcome.responseTime,
            payload: {
              'rule': outcome.trial.rule.name,
              'shape': outcome.trial.shape.name,
              'colour': outcome.trial.colour.name,
              'correctSide': outcome.trial.correctSide.name,
              'switch': outcome.trial.isSwitch
            })
      ],
      rawMetrics: [
        MetricValue(
            key: 'response_ms',
            displayName: 'Response',
            numericValue: outcome.responseTime.inMicroseconds / 1000,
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
