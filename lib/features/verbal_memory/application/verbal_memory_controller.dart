import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/services/trial_scheduler.dart';
import '../domain/verbal_memory_logic.dart';

enum VerbalMemoryPhase { tutorial, active, feedback, completed }

/// Immutable rendering state for Verbal Memory.
@immutable
class VerbalMemoryState {
  const VerbalMemoryState({
    this.phase = VerbalMemoryPhase.tutorial,
    this.trial,
    this.lives = 3,
    this.score = 0,
    this.roundsPlayed = 0,
    this.lastCorrect,
    this.result,
  });

  final VerbalMemoryPhase phase;
  final VerbalMemoryTrial? trial;
  final int lives;
  final int score;
  final int roundsPlayed;
  final bool? lastCorrect;
  final BenchmarkResult? result;
}

/// Owns verbal-memory decisions, lives, scoring, and local persistence.
class VerbalMemoryController extends ChangeNotifier {
  VerbalMemoryController({
    required this.clock,
    required SeededRandom random,
    required this.repository,
    required this.idGenerator,
    required this.haptics,
    required this.seed,
    this.maxRounds = 100,
    TrialScheduler scheduler = const TimerTrialScheduler(),
    DateTime Function()? now,
  })  : _trials = VerbalMemoryGenerator(random).generate(count: maxRounds),
        _scheduler = scheduler,
        _now = now ?? DateTime.now;

  final BenchmarkClock clock;
  final BenchmarkRepository repository;
  final BenchmarkSessionIdGenerator idGenerator;
  final HapticsService haptics;
  final int seed;
  final int maxRounds;
  final List<VerbalMemoryTrial> _trials;
  final TrialScheduler _scheduler;
  final DateTime Function() _now;
  final List<VerbalMemoryOutcome> _outcomes = [];
  TrialTask? _task;
  int _index = 0;
  VerbalMemoryState _state = const VerbalMemoryState();

  late final BenchmarkSession _session = BenchmarkSession(
    sessionId: idGenerator.generate(),
    benchmarkId: BenchmarkIds.verbalMemory,
    benchmarkVersion: verbalMemoryDefinition.version,
    startedAt: _now(),
    status: BenchmarkStatus.active,
    seed: seed,
  );

  VerbalMemoryState get state => _state;
  List<VerbalMemoryOutcome> get outcomes => List.unmodifiable(_outcomes);

  void start() {
    if (_state.phase != VerbalMemoryPhase.tutorial) return;
    _showNext();
  }

  /// Classifies the current word as previously seen or first-time.
  bool answer({required bool seenBefore}) {
    if (_state.phase != VerbalMemoryPhase.active || _state.trial == null) {
      return false;
    }
    final outcome = VerbalMemoryOutcome(
      trial: _state.trial!,
      choseSeen: seenBefore,
    );
    _outcomes.add(outcome);
    final score = _state.score + (outcome.correct ? 1 : 0);
    final lives = _state.lives - (outcome.correct ? 0 : 1);
    if (outcome.correct) {
      haptics.selection();
    } else {
      haptics.error();
    }
    _state = VerbalMemoryState(
      phase: VerbalMemoryPhase.feedback,
      trial: outcome.trial,
      lives: lives,
      score: score,
      roundsPlayed: _state.roundsPlayed + 1,
      lastCorrect: outcome.correct,
    );
    notifyListeners();
    _index++;
    if (lives == 0 || _index >= _trials.length) {
      unawaited(_finish());
    } else {
      _task = _scheduler.schedule(
        const Duration(milliseconds: 420),
        _showNext,
      );
    }
    return true;
  }

  void _showNext() {
    if (_state.phase == VerbalMemoryPhase.completed) return;
    _state = VerbalMemoryState(
      phase: VerbalMemoryPhase.active,
      trial: _trials[_index],
      lives: _state.lives,
      score: _state.score,
      roundsPlayed: _state.roundsPlayed,
    );
    notifyListeners();
  }

  Future<void> _finish() async {
    _task?.cancel();
    final correct = _outcomes.where((outcome) => outcome.correct).length;
    final unique =
        _outcomes.map((outcome) => outcome.trial.word).toSet().length;
    final mistakes = _outcomes.length - correct;
    final metrics = [
      MetricValue(
        key: 'correct_decisions',
        displayName: 'Correct decisions',
        numericValue: correct.toDouble(),
        unit: 'words',
      ),
      MetricValue(
        key: 'rounds_played',
        displayName: 'Rounds played',
        numericValue: _outcomes.length.toDouble(),
        unit: 'words',
      ),
      MetricValue(
        key: 'unique_words',
        displayName: 'Unique words shown',
        numericValue: unique.toDouble(),
        unit: 'words',
      ),
      MetricValue(
        key: 'mistakes',
        displayName: 'Mistakes',
        numericValue: mistakes.toDouble(),
        unit: 'words',
        lowerIsBetter: true,
      ),
    ];
    final valid = correct >= 1;
    final attempt = BenchmarkAttempt(
      attemptNumber: 1,
      startedAt: _session.startedAt,
      completedAt: _now(),
      rawEvents: [
        for (final outcome in _outcomes)
          RawBenchmarkEvent(
            type: 'word_decision',
            monotonicTimestamp: clock.elapsed,
            payload: {
              'word': outcome.trial.word,
              'seenBefore': outcome.trial.seenBefore,
              'choseSeen': outcome.choseSeen,
              'correct': outcome.correct,
            },
          ),
      ],
      rawMetrics: metrics,
      validity: valid ? AttemptValidity.valid : AttemptValidity.invalid,
      invalidReason: valid ? null : 'no_correct_decisions',
    );
    final result = const VerbalMemoryResultCalculator()
        .calculate(verbalMemoryDefinition, [attempt]);
    await repository.save(_session.copyWith(
      status: BenchmarkStatus.completed,
      completedAt: _now(),
      attempts: [attempt],
      result: result,
    ));
    _state = VerbalMemoryState(
      phase: VerbalMemoryPhase.completed,
      lives: _state.lives,
      score: correct,
      roundsPlayed: _outcomes.length,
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
