import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/services/trial_scheduler.dart';
import '../domain/chimp_test_logic.dart';

enum ChimpTestPhase { tutorial, memorize, recall, boardComplete, completed }

/// Immutable rendering state for Chimp Test.
@immutable
class ChimpTestState {
  ChimpTestState({
    this.phase = ChimpTestPhase.tutorial,
    this.level = 1,
    this.lives = 3,
    this.highestSpan = 0,
    this.boardsCompleted = 0,
    this.correctTaps = 0,
    this.mistakes = 0,
    Set<int> clearedNumbers = const {},
    this.incorrectNumber,
    this.result,
  }) : clearedNumbers = Set.unmodifiable(clearedNumbers);

  final ChimpTestPhase phase;
  final int level;
  final int lives;
  final int highestSpan;
  final int boardsCompleted;
  final int correctTaps;
  final int mistakes;
  final Set<int> clearedNumbers;
  final int? incorrectNumber;
  final BenchmarkResult? result;
}

/// Owns ordered tile recall, life loss, progression, and persistence.
class ChimpTestController extends ChangeNotifier {
  ChimpTestController({
    required this.clock,
    required SeededRandom random,
    required this.repository,
    required this.idGenerator,
    required this.haptics,
    required this.seed,
    this.maxLevel = 15,
    TrialScheduler scheduler = const TimerTrialScheduler(),
    DateTime Function()? now,
  })  : _generator = ChimpBoardGenerator(random),
        _scheduler = scheduler,
        _now = now ?? DateTime.now;

  final BenchmarkClock clock;
  final BenchmarkRepository repository;
  final BenchmarkSessionIdGenerator idGenerator;
  final HapticsService haptics;
  final int seed;
  final int maxLevel;
  final ChimpBoardGenerator _generator;
  final TrialScheduler _scheduler;
  final DateTime Function() _now;
  final List<RawBenchmarkEvent> _events = [];
  TrialTask? _task;
  ChimpBoard? _board;
  ChimpTestState _state = ChimpTestState();

  late final BenchmarkSession _session = BenchmarkSession(
    sessionId: idGenerator.generate(),
    benchmarkId: BenchmarkIds.chimpTest,
    benchmarkVersion: chimpTestDefinition.version,
    startedAt: _now(),
    status: BenchmarkStatus.active,
    seed: seed,
  );

  ChimpTestState get state => _state;
  ChimpBoard? get board => _board;

  void start() {
    if (_state.phase != ChimpTestPhase.tutorial) return;
    _showBoard(1);
  }

  void _showBoard(int level) {
    if (_state.phase == ChimpTestPhase.completed) return;
    _board = _generator.generate(level);
    _state = ChimpTestState(
      phase: ChimpTestPhase.memorize,
      level: level,
      lives: _state.lives,
      highestSpan: _state.highestSpan,
      boardsCompleted: _state.boardsCompleted,
      correctTaps: _state.correctTaps,
      mistakes: _state.mistakes,
    );
    notifyListeners();
  }

  /// Taps an occupied board position; only the next number is accepted.
  bool tapPosition(int position) {
    if ((_state.phase != ChimpTestPhase.memorize &&
            _state.phase != ChimpTestPhase.recall) ||
        _board == null) {
      return false;
    }
    final number = _board!.numberByPosition[position];
    if (number == null || _state.clearedNumbers.contains(number)) return false;
    final expected = _state.clearedNumbers.length + 1;
    final correct = number == expected;
    _events.add(RawBenchmarkEvent(
      type: 'chimp_tile_tap',
      monotonicTimestamp: clock.elapsed,
      payload: {
        'level': _state.level,
        'number': number,
        'expected': expected,
        'correct': correct,
      },
    ));
    if (!correct) {
      haptics.error();
      final lives = _state.lives - 1;
      _state = ChimpTestState(
        phase: ChimpTestPhase.boardComplete,
        level: _state.level,
        lives: lives,
        highestSpan: _state.highestSpan,
        boardsCompleted: _state.boardsCompleted,
        correctTaps: _state.correctTaps,
        mistakes: _state.mistakes + 1,
        clearedNumbers: _state.clearedNumbers,
        incorrectNumber: number,
      );
      notifyListeners();
      if (lives == 0) {
        unawaited(_finish());
      } else {
        _task = _scheduler.schedule(
          const Duration(milliseconds: 800),
          () => _showBoard(_state.level),
        );
      }
      return true;
    }

    haptics.selection();
    final cleared = {..._state.clearedNumbers, number};
    final correctTaps = _state.correctTaps + 1;
    if (cleared.length == _board!.numberCount) {
      final completedLevel = _state.level;
      _state = ChimpTestState(
        phase: ChimpTestPhase.boardComplete,
        level: completedLevel,
        lives: _state.lives,
        highestSpan: _board!.numberCount,
        boardsCompleted: _state.boardsCompleted + 1,
        correctTaps: correctTaps,
        mistakes: _state.mistakes,
        clearedNumbers: cleared,
      );
      notifyListeners();
      if (completedLevel >= maxLevel) {
        unawaited(_finish());
      } else {
        _task = _scheduler.schedule(
          const Duration(milliseconds: 650),
          () => _showBoard(completedLevel + 1),
        );
      }
    } else {
      _state = ChimpTestState(
        phase: ChimpTestPhase.recall,
        level: _state.level,
        lives: _state.lives,
        highestSpan: _state.highestSpan,
        boardsCompleted: _state.boardsCompleted,
        correctTaps: correctTaps,
        mistakes: _state.mistakes,
        clearedNumbers: cleared,
      );
      notifyListeners();
    }
    return true;
  }

  Future<void> _finish() async {
    _task?.cancel();
    final metrics = [
      MetricValue(
        key: 'highest_span',
        displayName: 'Highest span',
        numericValue: _state.highestSpan.toDouble(),
        unit: 'numbers',
      ),
      MetricValue(
        key: 'boards_completed',
        displayName: 'Boards completed',
        numericValue: _state.boardsCompleted.toDouble(),
        unit: 'boards',
      ),
      MetricValue(
        key: 'correct_taps',
        displayName: 'Correct taps',
        numericValue: _state.correctTaps.toDouble(),
        unit: 'taps',
      ),
      MetricValue(
        key: 'mistakes',
        displayName: 'Mistakes',
        numericValue: _state.mistakes.toDouble(),
        unit: 'taps',
        lowerIsBetter: true,
      ),
    ];
    final valid = _state.highestSpan >= 4;
    final attempt = BenchmarkAttempt(
      attemptNumber: 1,
      startedAt: _session.startedAt,
      completedAt: _now(),
      rawEvents: _events,
      rawMetrics: metrics,
      validity: valid ? AttemptValidity.valid : AttemptValidity.invalid,
      invalidReason: valid ? null : 'no_completed_board',
    );
    final result = const ChimpTestResultCalculator()
        .calculate(chimpTestDefinition, [attempt]);
    await repository.save(_session.copyWith(
      status: BenchmarkStatus.completed,
      completedAt: _now(),
      attempts: [attempt],
      result: result,
    ));
    _state = ChimpTestState(
      phase: ChimpTestPhase.completed,
      level: _state.level,
      lives: _state.lives,
      highestSpan: _state.highestSpan,
      boardsCompleted: _state.boardsCompleted,
      correctTaps: _state.correctTaps,
      mistakes: _state.mistakes,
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
