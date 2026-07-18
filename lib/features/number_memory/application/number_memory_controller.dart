import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../core/services/trial_scheduler.dart';
import '../domain/number_memory_logic.dart';

enum NumberMemoryPhase { tutorial, reveal, input, levelComplete, completed }

/// Immutable rendering state for Number Memory.
@immutable
class NumberMemoryState {
  const NumberMemoryState({
    this.phase = NumberMemoryPhase.tutorial,
    this.level = 1,
    this.correctRounds = 0,
    this.expectedAnswer,
    this.submittedAnswer,
    this.result,
  });

  final NumberMemoryPhase phase;
  final int level;
  final int correctRounds;
  final String? expectedAnswer;
  final String? submittedAnswer;
  final BenchmarkResult? result;
}

/// Owns reveal timing, progression, scoring, and persistence for Number Memory.
class NumberMemoryController extends ChangeNotifier {
  NumberMemoryController({
    required this.clock,
    required SeededRandom random,
    required this.repository,
    required this.idGenerator,
    required this.seed,
    this.maxLevel = 20,
    TrialScheduler scheduler = const TimerTrialScheduler(),
    DateTime Function()? now,
  })  : _generator = NumberMemoryGenerator(random),
        _scheduler = scheduler,
        _now = now ?? DateTime.now;

  final BenchmarkClock clock;
  final BenchmarkRepository repository;
  final BenchmarkSessionIdGenerator idGenerator;
  final int seed;
  final int maxLevel;
  final NumberMemoryGenerator _generator;
  final TrialScheduler _scheduler;
  final DateTime Function() _now;
  final List<NumberMemoryOutcome> _outcomes = [];
  TrialTask? _task;
  NumberMemoryRound? _round;
  NumberMemoryState _state = const NumberMemoryState();

  late final BenchmarkSession _session = BenchmarkSession(
    sessionId: idGenerator.generate(),
    benchmarkId: BenchmarkIds.numberMemory,
    benchmarkVersion: numberMemoryDefinition.version,
    startedAt: _now(),
    status: BenchmarkStatus.active,
    seed: seed,
  );

  NumberMemoryState get state => _state;
  NumberMemoryRound? get round => _round;
  List<NumberMemoryOutcome> get outcomes => List.unmodifiable(_outcomes);

  void start() {
    if (_state.phase != NumberMemoryPhase.tutorial) return;
    _showLevel(1);
  }

  void _showLevel(int level) {
    if (_state.phase == NumberMemoryPhase.completed) return;
    _round = _generator.generate(level);
    _state = NumberMemoryState(
      phase: NumberMemoryPhase.reveal,
      level: level,
      correctRounds: _outcomes.where((outcome) => outcome.correct).length,
    );
    notifyListeners();
    _task = _scheduler.schedule(_round!.revealDuration, _hideNumber);
  }

  void _hideNumber() {
    if (_state.phase != NumberMemoryPhase.reveal) return;
    _state = NumberMemoryState(
      phase: NumberMemoryPhase.input,
      level: _state.level,
      correctRounds: _state.correctRounds,
    );
    notifyListeners();
  }

  /// Accepts one exact numeric answer while input is active.
  bool submit(String answer) {
    if (_state.phase != NumberMemoryPhase.input || _round == null) return false;
    final normalized = answer.trim();
    if (normalized.isEmpty || !RegExp(r'^\d+$').hasMatch(normalized)) {
      return false;
    }
    final outcome = NumberMemoryOutcome(round: _round!, answer: normalized);
    _outcomes.add(outcome);
    if (!outcome.correct) {
      _state = NumberMemoryState(
        phase: NumberMemoryPhase.levelComplete,
        level: _state.level,
        correctRounds: _state.correctRounds,
        expectedAnswer: outcome.round.value,
        submittedAnswer: outcome.answer,
      );
      notifyListeners();
      unawaited(_finish(
        expectedAnswer: outcome.round.value,
        submittedAnswer: outcome.answer,
      ));
      return true;
    }
    final correctRounds = _state.correctRounds + 1;
    if (_state.level >= maxLevel) {
      _state = NumberMemoryState(
        phase: NumberMemoryPhase.levelComplete,
        level: _state.level,
        correctRounds: correctRounds,
      );
      notifyListeners();
      unawaited(_finish());
      return true;
    }
    _state = NumberMemoryState(
      phase: NumberMemoryPhase.levelComplete,
      level: _state.level,
      correctRounds: correctRounds,
    );
    notifyListeners();
    _task = _scheduler.schedule(
      const Duration(milliseconds: 550),
      () => _showLevel(_state.level + 1),
    );
    return true;
  }

  Future<void> _finish(
      {String? expectedAnswer, String? submittedAnswer}) async {
    _task?.cancel();
    final correct = _outcomes.where((outcome) => outcome.correct).toList();
    final highest = correct.isEmpty
        ? 0
        : correct
            .map((outcome) => outcome.round.level)
            .reduce((a, b) => a > b ? a : b);
    final totalDigits = correct.fold<int>(
      0,
      (sum, outcome) => sum + outcome.round.value.length,
    );
    final metrics = [
      MetricValue(
        key: 'highest_level',
        displayName: 'Longest number',
        numericValue: highest.toDouble(),
        unit: 'digits',
      ),
      MetricValue(
        key: 'correct_rounds',
        displayName: 'Rounds completed',
        numericValue: correct.length.toDouble(),
        unit: 'rounds',
      ),
      MetricValue(
        key: 'total_digits',
        displayName: 'Digits recalled',
        numericValue: totalDigits.toDouble(),
        unit: 'digits',
      ),
      MetricValue(
        key: 'session_duration_ms',
        displayName: 'Session duration',
        numericValue: clock.elapsed.inMilliseconds.toDouble(),
        unit: 'ms',
      ),
    ];
    final attempt = BenchmarkAttempt(
      attemptNumber: 1,
      startedAt: _session.startedAt,
      completedAt: _now(),
      rawEvents: [
        for (final outcome in _outcomes)
          RawBenchmarkEvent(
            type: 'number_recall',
            monotonicTimestamp: clock.elapsed,
            payload: {
              'level': outcome.round.level,
              'expected': outcome.round.value,
              'answer': outcome.answer,
              'correct': outcome.correct,
            },
          ),
      ],
      rawMetrics: metrics,
      validity:
          correct.isNotEmpty ? AttemptValidity.valid : AttemptValidity.invalid,
      invalidReason: correct.isNotEmpty ? null : 'no_completed_level',
    );
    final result = const NumberMemoryResultCalculator()
        .calculate(numberMemoryDefinition, [attempt]);
    await repository.save(_session.copyWith(
      status: BenchmarkStatus.completed,
      completedAt: _now(),
      attempts: [attempt],
      result: result,
    ));
    _state = NumberMemoryState(
      phase: NumberMemoryPhase.completed,
      level: _state.level,
      correctRounds: correct.length,
      expectedAnswer: expectedAnswer,
      submittedAnswer: submittedAnswer,
      result: result,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _task?.cancel();
    super.dispose();
  }
}
