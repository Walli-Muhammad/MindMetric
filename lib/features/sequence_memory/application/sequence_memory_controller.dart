import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../core/services/haptics_service.dart';
import '../domain/sequence_memory_logic.dart';

enum SequencePhase { tutorial, playback, input, levelComplete, completed }

@immutable
class SequenceMemoryState {
  const SequenceMemoryState(
      {this.phase = SequencePhase.tutorial,
      this.level = 1,
      this.highlightedTile,
      this.inputPosition = 0,
      this.highestCompletedLevel = 0,
      this.totalCorrectInputs = 0,
      this.firstErrorPosition,
      this.result});
  final SequencePhase phase;
  final int level, inputPosition, highestCompletedLevel, totalCorrectInputs;
  final int? highlightedTile, firstErrorPosition;
  final BenchmarkResult? result;
}

abstract interface class SequenceTask {
  void cancel();
}

abstract interface class SequenceScheduler {
  SequenceTask schedule(Duration delay, VoidCallback callback);
}

class TimerSequenceScheduler implements SequenceScheduler {
  const TimerSequenceScheduler();
  @override
  SequenceTask schedule(Duration delay, VoidCallback callback) =>
      _TimerSequenceTask(Timer(delay, callback));
}

class _TimerSequenceTask implements SequenceTask {
  _TimerSequenceTask(this.timer);
  final Timer timer;
  @override
  void cancel() => timer.cancel();
}

/// Owns deterministic level progression and keeps playback state outside widgets.
class SequenceMemoryController extends ChangeNotifier {
  SequenceMemoryController(
      {required this.clock,
      required SeededRandom random,
      required this.repository,
      required this.idGenerator,
      required this.haptics,
      required this.seed,
      this.reducedMotion = false,
      this.maxLevel = 30,
      SequenceScheduler scheduler = const TimerSequenceScheduler(),
      DateTime Function()? now})
      : _generator = SequenceGenerator(random),
        _scheduler = scheduler,
        _now = now ?? DateTime.now;
  final BenchmarkClock clock;
  final BenchmarkRepository repository;
  final BenchmarkSessionIdGenerator idGenerator;
  final HapticsService haptics;
  final int seed, maxLevel;
  final bool reducedMotion;
  final SequenceGenerator _generator;
  final SequenceScheduler _scheduler;
  final DateTime Function() _now;
  SequenceTask? _task;
  List<int> _sequence = const [];
  int _playbackIndex = 0;
  late final BenchmarkSession _session = BenchmarkSession(
      sessionId: idGenerator.generate(),
      benchmarkId: BenchmarkIds.sequenceMemory,
      benchmarkVersion: sequenceMemoryDefinition.version,
      startedAt: _now(),
      status: BenchmarkStatus.active,
      seed: seed);
  SequenceMemoryState _state = const SequenceMemoryState();
  SequenceMemoryState get state => _state;
  List<int> get sequence => List.unmodifiable(_sequence);
  Duration get playbackStep => reducedMotion
      ? Duration.zero
      : Duration(milliseconds: (650 - (_state.level - 1) * 25).clamp(300, 650));
  Duration get playbackGap =>
      reducedMotion ? Duration.zero : const Duration(milliseconds: 120);

  void start() {
    if (_state.phase != SequencePhase.tutorial) return;
    _sequence = _generator.initial();
    _startPlayback();
  }

  bool tapTile(int tile) {
    if (_state.phase != SequencePhase.input) return false;
    final expected = _sequence[_state.inputPosition];
    if (tile != expected) {
      haptics.error();
      _finish(firstError: _state.inputPosition + 1);
      return true;
    }
    haptics.selection();
    final correct = _state.totalCorrectInputs + 1;
    final nextPosition = _state.inputPosition + 1;
    if (nextPosition == _sequence.length) {
      final completedLevel = _state.level;
      if (completedLevel >= maxLevel) {
        _state = SequenceMemoryState(
            phase: SequencePhase.levelComplete,
            level: completedLevel,
            highestCompletedLevel: completedLevel,
            totalCorrectInputs: correct);
        notifyListeners();
        _finish();
      } else {
        _sequence = _generator.extend(_sequence);
        _state = SequenceMemoryState(
            phase: SequencePhase.levelComplete,
            level: completedLevel + 1,
            highestCompletedLevel: completedLevel,
            totalCorrectInputs: correct);
        notifyListeners();
        _task = _scheduler.schedule(
            const Duration(milliseconds: 500), _startPlayback);
      }
    } else {
      _state = SequenceMemoryState(
          phase: SequencePhase.input,
          level: _state.level,
          inputPosition: nextPosition,
          highestCompletedLevel: _state.highestCompletedLevel,
          totalCorrectInputs: correct,
          highlightedTile: tile);
      notifyListeners();
    }
    return true;
  }

  void _startPlayback() {
    if (_state.phase == SequencePhase.completed) return;
    _playbackIndex = 0;
    _showNextTile();
  }

  void _showNextTile() {
    if (_playbackIndex >= _sequence.length) {
      _state = SequenceMemoryState(
          phase: SequencePhase.input,
          level: _state.level,
          highestCompletedLevel: _state.highestCompletedLevel,
          totalCorrectInputs: _state.totalCorrectInputs);
      notifyListeners();
      return;
    }
    final tile = _sequence[_playbackIndex++];
    _state = SequenceMemoryState(
        phase: SequencePhase.playback,
        level: _state.level,
        highlightedTile: tile,
        highestCompletedLevel: _state.highestCompletedLevel,
        totalCorrectInputs: _state.totalCorrectInputs);
    notifyListeners();
    _task = _scheduler.schedule(playbackStep, _clearPlaybackTile);
  }

  void _clearPlaybackTile() {
    if (_state.phase != SequencePhase.playback) return;
    _state = SequenceMemoryState(
        phase: SequencePhase.playback,
        level: _state.level,
        highlightedTile: null,
        highestCompletedLevel: _state.highestCompletedLevel,
        totalCorrectInputs: _state.totalCorrectInputs);
    notifyListeners();
    _task = _scheduler.schedule(playbackGap, _showNextTile);
  }

  Future<void> _finish({int? firstError}) async {
    _task?.cancel();
    final metrics = [
      MetricValue(
          key: 'highest_level',
          displayName: 'Highest level',
          numericValue: _state.highestCompletedLevel.toDouble(),
          unit: 'level'),
      MetricValue(
          key: 'correct_inputs',
          displayName: 'Correct inputs',
          numericValue: _state.totalCorrectInputs.toDouble(),
          unit: 'count'),
      MetricValue(
          key: 'first_error_position',
          displayName: 'First error',
          numericValue: (firstError ?? 0).toDouble(),
          unit: 'position'),
      MetricValue(
          key: 'playback_speed_ms',
          displayName: 'Playback speed',
          numericValue: playbackStep.inMilliseconds.toDouble(),
          unit: 'ms'),
      MetricValue(
          key: 'session_duration_ms',
          displayName: 'Session duration',
          numericValue: clock.elapsed.inMilliseconds.toDouble(),
          unit: 'ms'),
    ];
    final attempt = BenchmarkAttempt(
        attemptNumber: 1,
        startedAt: _session.startedAt,
        completedAt: _now(),
        rawMetrics: metrics,
        validity: _state.highestCompletedLevel >= 1
            ? AttemptValidity.valid
            : AttemptValidity.invalid,
        invalidReason:
            _state.highestCompletedLevel >= 1 ? null : 'no_completed_level');
    final result = const SequenceMemoryResultCalculator()
        .calculate(sequenceMemoryDefinition, [attempt]);
    final session = _session.copyWith(
        status: BenchmarkStatus.completed,
        completedAt: _now(),
        attempts: [attempt],
        result: result);
    await repository.save(session);
    _state = SequenceMemoryState(
        phase: SequencePhase.completed,
        level: _state.level,
        highestCompletedLevel: _state.highestCompletedLevel,
        totalCorrectInputs: _state.totalCorrectInputs,
        firstErrorPosition: firstError,
        result: result);
    notifyListeners();
  }

  @override
  void dispose() {
    _task?.cancel();
    super.dispose();
  }
}
