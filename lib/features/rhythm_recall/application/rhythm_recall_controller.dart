import 'package:flutter/foundation.dart';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../core/services/audio_cue_service.dart';
import '../../../core/services/haptics_service.dart';
import '../../../core/services/trial_scheduler.dart';
import '../domain/rhythm_recall_logic.dart';

enum RhythmPhase { instructions, playback, input, feedback, ready, completed }

@immutable
class RhythmRecallState {
  const RhythmRecallState(
      {this.phase = RhythmPhase.instructions,
      this.pattern,
      this.patternNumber = 0,
      this.playbackBeat = 0,
      this.tapCount = 0,
      this.lastMatch,
      this.result,
      this.audioAvailable = true});
  final RhythmPhase phase;
  final RhythmPattern? pattern;
  final int patternNumber, playbackBeat, tapCount;
  final RhythmMatch? lastMatch;
  final BenchmarkResult? result;
  final bool audioAvailable;
}

class RhythmRecallController extends ChangeNotifier {
  RhythmRecallController(
      {required this.clock,
      required SeededRandom random,
      required this.repository,
      required this.idGenerator,
      required this.audio,
      required this.haptics,
      required this.seed,
      TrialScheduler scheduler = const TimerTrialScheduler(),
      DateTime Function()? now})
      : _generator = RhythmGenerator(random),
        _scheduler = scheduler,
        _now = now ?? DateTime.now;
  final BenchmarkClock clock;
  final BenchmarkRepository repository;
  final BenchmarkSessionIdGenerator idGenerator;
  final AudioCueService audio;
  final HapticsService haptics;
  final int seed;
  final RhythmGenerator _generator;
  final TrialScheduler _scheduler;
  final DateTime Function() _now;
  final RhythmMatcher _matcher = const RhythmMatcher();
  late final List<RhythmPattern> _patterns = _generator.generate();
  final RhythmPattern _practice = const RhythmPattern(
      index: -1,
      intervals: [Duration(milliseconds: 500), Duration(milliseconds: 700)]);
  final List<RhythmPatternOutcome> _outcomes = [];
  final List<Duration> _taps = [];
  TrialTask? _task;
  int _index = 0, _beat = 0, _failures = 0;
  bool _practiceMode = true;
  late final BenchmarkSession _session = BenchmarkSession(
      sessionId: idGenerator.generate(),
      benchmarkId: BenchmarkIds.rhythmRecall,
      benchmarkVersion: rhythmRecallDefinition.version,
      startedAt: _now(),
      status: BenchmarkStatus.active,
      seed: seed);
  RhythmRecallState _state = const RhythmRecallState();
  RhythmRecallState get state => _state;
  List<RhythmPatternOutcome> get outcomes => List.unmodifiable(_outcomes);

  Future<void> startPractice() async {
    if (_state.phase != RhythmPhase.instructions) return;
    final available = await audio.initialize();
    _state = RhythmRecallState(audioAvailable: available);
    _practiceMode = true;
    _play(_practice);
  }

  void startSession() {
    if (_state.phase != RhythmPhase.ready) return;
    _practiceMode = false;
    _index = 0;
    _play(_patterns.first);
  }

  void _play(RhythmPattern pattern) {
    _taps.clear();
    _beat = 0;
    _emitBeat(pattern);
  }

  void _emitBeat(RhythmPattern pattern) {
    _cue();
    _state = RhythmRecallState(
        phase: RhythmPhase.playback,
        pattern: pattern,
        patternNumber: _practiceMode ? 0 : _index + 1,
        playbackBeat: _beat + 1,
        audioAvailable: _state.audioAvailable);
    notifyListeners();
    if (_beat < pattern.intervals.length) {
      final delay = pattern.intervals[_beat++];
      _task = _scheduler.schedule(delay, () => _emitBeat(pattern));
    } else {
      _task = _scheduler.schedule(const Duration(milliseconds: 250), () {
        _state = RhythmRecallState(
            phase: RhythmPhase.input,
            pattern: pattern,
            patternNumber: _practiceMode ? 0 : _index + 1,
            audioAvailable: _state.audioAvailable);
        notifyListeners();
      });
    }
  }

  bool tap() {
    if (_state.phase != RhythmPhase.input) return false;
    _taps.add(clock.elapsed);
    haptics.selection();
    _state = RhythmRecallState(
        phase: RhythmPhase.input,
        pattern: _state.pattern,
        patternNumber: _state.patternNumber,
        tapCount: _taps.length,
        audioAvailable: _state.audioAvailable);
    notifyListeners();
    return true;
  }

  void submit() {
    if (_state.phase != RhythmPhase.input || _state.pattern == null) return;
    final match = _matcher.compare(_state.pattern!.intervals, _taps);
    if (_practiceMode) {
      _state = RhythmRecallState(
          phase: RhythmPhase.ready,
          lastMatch: match,
          audioAvailable: _state.audioAvailable);
      notifyListeners();
      return;
    }
    final outcome = RhythmPatternOutcome(
        pattern: _state.pattern!,
        tapTimestamps: List.unmodifiable(_taps),
        match: match);
    _outcomes.add(outcome);
    if (match.accuracy < .5) _failures++;
    _index++;
    _state = RhythmRecallState(
        phase: RhythmPhase.feedback,
        patternNumber: _index,
        lastMatch: match,
        audioAvailable: _state.audioAvailable);
    notifyListeners();
    if (_index >= _patterns.length || _failures >= 2) {
      _task = _scheduler.schedule(const Duration(milliseconds: 600), _finish);
    } else {
      _task = _scheduler.schedule(
          const Duration(milliseconds: 600), () => _play(_patterns[_index]));
    }
  }

  void handleLifecycleInterruption() {
    if (_state.phase != RhythmPhase.playback &&
        _state.phase != RhythmPhase.input) {
      return;
    }
    _task?.cancel();
    if (!_practiceMode && _state.pattern != null) {
      _outcomes.add(RhythmPatternOutcome(
          pattern: _state.pattern!,
          tapTimestamps: List.unmodifiable(_taps),
          match: _matcher.compare(_state.pattern!.intervals, _taps),
          invalidReason: 'lifecycle_interruption'));
      _index++;
    }
    _state = RhythmRecallState(
        phase: _practiceMode ? RhythmPhase.instructions : RhythmPhase.feedback,
        patternNumber: _index,
        audioAvailable: _state.audioAvailable);
    notifyListeners();
    if (!_practiceMode) {
      _task = _scheduler.schedule(
          const Duration(milliseconds: 600),
          _index >= _patterns.length
              ? _finish
              : () => _play(_patterns[_index]));
    }
  }

  Future<void> _cue() async {
    await audio.pulse();
    await haptics.selection();
  }

  Future<void> _finish() async {
    final result = const RhythmRecallCalculator().calculate(_outcomes);
    final attempts = [
      for (final outcome in _outcomes)
        BenchmarkAttempt(
            attemptNumber: outcome.pattern.index + 1,
            startedAt: _session.startedAt,
            completedAt: _now(),
            rawEvents: [
              for (final tap in outcome.tapTimestamps)
                RawBenchmarkEvent(type: 'tap', monotonicTimestamp: tap)
            ],
            rawMetrics: [
              MetricValue(
                  key: 'interval_error',
                  displayName: 'Interval error',
                  numericValue: outcome.match.intervalError,
                  unit: 'ratio'),
              MetricValue(
                  key: 'missing_beats',
                  displayName: 'Missing beats',
                  numericValue: outcome.match.missingBeats.toDouble(),
                  unit: 'count'),
              MetricValue(
                  key: 'extra_beats',
                  displayName: 'Extra beats',
                  numericValue: outcome.match.extraBeats.toDouble(),
                  unit: 'count'),
              MetricValue(
                  key: 'tempo_ratio',
                  displayName: 'Tempo ratio',
                  numericValue: outcome.match.tempoRatio,
                  unit: '×')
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
    _state = RhythmRecallState(
        phase: RhythmPhase.completed,
        patternNumber: _outcomes.length,
        result: result,
        audioAvailable: _state.audioAvailable);
    notifyListeners();
  }

  @override
  void dispose() {
    _task?.cancel();
    audio.dispose();
    super.dispose();
  }
}
