import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/services/trial_scheduler.dart';
import '../domain/visual_memory_logic.dart';

enum VisualMemoryPhase { tutorial, reveal, input, levelComplete, completed }

/// Immutable rendering state for Visual Memory.
@immutable
class VisualMemoryState {
  VisualMemoryState({
    this.phase = VisualMemoryPhase.tutorial,
    this.level = 1,
    this.lives = 3,
    this.highestCompletedLevel = 0,
    this.correctTiles = 0,
    this.mistakes = 0,
    Set<int> selectedTargets = const {},
    Set<int> wrongTiles = const {},
    this.result,
  })  : selectedTargets = Set.unmodifiable(selectedTargets),
        wrongTiles = Set.unmodifiable(wrongTiles);

  final VisualMemoryPhase phase;
  final int level;
  final int lives;
  final int highestCompletedLevel;
  final int correctTiles;
  final int mistakes;
  final Set<int> selectedTargets;
  final Set<int> wrongTiles;
  final BenchmarkResult? result;
}

/// Owns deterministic boards, limited lives, scoring, and persistence.
class VisualMemoryController extends ChangeNotifier {
  VisualMemoryController({
    required this.clock,
    required SeededRandom random,
    required this.repository,
    required this.idGenerator,
    required this.haptics,
    required this.seed,
    this.maxLevel = 20,
    TrialScheduler scheduler = const TimerTrialScheduler(),
    DateTime Function()? now,
  })  : _generator = VisualMemoryGenerator(random),
        _scheduler = scheduler,
        _now = now ?? DateTime.now;

  final BenchmarkClock clock;
  final BenchmarkRepository repository;
  final BenchmarkSessionIdGenerator idGenerator;
  final HapticsService haptics;
  final int seed;
  final int maxLevel;
  final VisualMemoryGenerator _generator;
  final TrialScheduler _scheduler;
  final DateTime Function() _now;
  final List<RawBenchmarkEvent> _events = [];
  TrialTask? _task;
  VisualMemoryRound? _round;
  VisualMemoryState _state = VisualMemoryState();

  late final BenchmarkSession _session = BenchmarkSession(
    sessionId: idGenerator.generate(),
    benchmarkId: BenchmarkIds.visualMemory,
    benchmarkVersion: visualMemoryDefinition.version,
    startedAt: _now(),
    status: BenchmarkStatus.active,
    seed: seed,
  );

  VisualMemoryState get state => _state;
  VisualMemoryRound? get round => _round;

  void start() {
    if (_state.phase != VisualMemoryPhase.tutorial) return;
    _showLevel(1);
  }

  void _showLevel(int level) {
    if (_state.phase == VisualMemoryPhase.completed) return;
    _round = _generator.generate(level);
    _state = VisualMemoryState(
      phase: VisualMemoryPhase.reveal,
      level: level,
      lives: _state.lives,
      highestCompletedLevel: _state.highestCompletedLevel,
      correctTiles: _state.correctTiles,
      mistakes: _state.mistakes,
    );
    notifyListeners();
    _task = _scheduler.schedule(_round!.revealDuration, _hideTargets);
  }

  void _hideTargets() {
    if (_state.phase != VisualMemoryPhase.reveal) return;
    _state = VisualMemoryState(
      phase: VisualMemoryPhase.input,
      level: _state.level,
      lives: _state.lives,
      highestCompletedLevel: _state.highestCompletedLevel,
      correctTiles: _state.correctTiles,
      mistakes: _state.mistakes,
    );
    notifyListeners();
  }

  /// Selects one tile. Repeated taps are ignored and cannot consume lives.
  bool tapTile(int tile) {
    if (_state.phase != VisualMemoryPhase.input ||
        _round == null ||
        tile < 0 ||
        tile >= _round!.cellCount ||
        _state.selectedTargets.contains(tile) ||
        _state.wrongTiles.contains(tile)) {
      return false;
    }
    final isTarget = _round!.targets.contains(tile);
    _events.add(RawBenchmarkEvent(
      type: 'visual_tile_tap',
      monotonicTimestamp: clock.elapsed,
      payload: {'level': _state.level, 'tile': tile, 'target': isTarget},
    ));
    if (isTarget) {
      haptics.selection();
      final selected = {..._state.selectedTargets, tile};
      final correctTiles = _state.correctTiles + 1;
      if (selected.length == _round!.targets.length) {
        final completedLevel = _state.level;
        _state = VisualMemoryState(
          phase: VisualMemoryPhase.levelComplete,
          level: completedLevel,
          lives: _state.lives,
          highestCompletedLevel: completedLevel,
          correctTiles: correctTiles,
          mistakes: _state.mistakes,
          selectedTargets: selected,
        );
        notifyListeners();
        if (completedLevel >= maxLevel) {
          unawaited(_finish());
        } else {
          _task = _scheduler.schedule(
            const Duration(milliseconds: 650),
            () => _showLevel(completedLevel + 1),
          );
        }
      } else {
        _state = VisualMemoryState(
          phase: VisualMemoryPhase.input,
          level: _state.level,
          lives: _state.lives,
          highestCompletedLevel: _state.highestCompletedLevel,
          correctTiles: correctTiles,
          mistakes: _state.mistakes,
          selectedTargets: selected,
          wrongTiles: _state.wrongTiles,
        );
        notifyListeners();
      }
      return true;
    }

    haptics.error();
    final lives = _state.lives - 1;
    final wrongTiles = {..._state.wrongTiles, tile};
    _state = VisualMemoryState(
      phase: lives == 0
          ? VisualMemoryPhase.levelComplete
          : VisualMemoryPhase.input,
      level: _state.level,
      lives: lives,
      highestCompletedLevel: _state.highestCompletedLevel,
      correctTiles: _state.correctTiles,
      mistakes: _state.mistakes + 1,
      selectedTargets: _state.selectedTargets,
      wrongTiles: wrongTiles,
    );
    notifyListeners();
    if (lives == 0) unawaited(_finish());
    return true;
  }

  Future<void> _finish() async {
    _task?.cancel();
    final metrics = [
      MetricValue(
        key: 'highest_level',
        displayName: 'Highest level',
        numericValue: _state.highestCompletedLevel.toDouble(),
        unit: 'level',
      ),
      MetricValue(
        key: 'correct_tiles',
        displayName: 'Correct tiles',
        numericValue: _state.correctTiles.toDouble(),
        unit: 'tiles',
      ),
      MetricValue(
        key: 'mistakes',
        displayName: 'Mistakes',
        numericValue: _state.mistakes.toDouble(),
        unit: 'tiles',
        lowerIsBetter: true,
      ),
      MetricValue(
        key: 'session_duration_ms',
        displayName: 'Session duration',
        numericValue: clock.elapsed.inMilliseconds.toDouble(),
        unit: 'ms',
      ),
    ];
    final valid = _state.highestCompletedLevel >= 1;
    final attempt = BenchmarkAttempt(
      attemptNumber: 1,
      startedAt: _session.startedAt,
      completedAt: _now(),
      rawEvents: _events,
      rawMetrics: metrics,
      validity: valid ? AttemptValidity.valid : AttemptValidity.invalid,
      invalidReason: valid ? null : 'no_completed_level',
    );
    final result = const VisualMemoryResultCalculator()
        .calculate(visualMemoryDefinition, [attempt]);
    await repository.save(_session.copyWith(
      status: BenchmarkStatus.completed,
      completedAt: _now(),
      attempts: [attempt],
      result: result,
    ));
    _state = VisualMemoryState(
      phase: VisualMemoryPhase.completed,
      level: _state.level,
      lives: _state.lives,
      highestCompletedLevel: _state.highestCompletedLevel,
      correctTiles: _state.correctTiles,
      mistakes: _state.mistakes,
      selectedTargets: _state.selectedTargets,
      wrongTiles: _state.wrongTiles,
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
