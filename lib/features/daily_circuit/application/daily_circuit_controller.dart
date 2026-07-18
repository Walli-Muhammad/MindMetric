import 'package:flutter/foundation.dart';

import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../database/local_models.dart';
import '../domain/daily_circuit_logic.dart';

enum DailyCircuitPhase { loading, overview, transition, completed, error }

@immutable
class DailyCircuitState {
  const DailyCircuitState(
      {this.phase = DailyCircuitPhase.loading,
      this.circuit,
      this.summary,
      this.errorMessage});
  final DailyCircuitPhase phase;
  final DailyCircuit? circuit;
  final CircuitSummary? summary;
  final String? errorMessage;
}

class DailyCircuitController extends ChangeNotifier {
  DailyCircuitController(
      {required this.repository,
      required this.sessionRepository,
      required this.streakStore,
      this.generator = const DailyCircuitGenerator(),
      DateTime Function()? now})
      : _now = now ?? DateTime.now;
  final DailyCircuitRepository repository;
  final CircuitSessionRepository sessionRepository;
  final CircuitStreakStore streakStore;
  final DailyCircuitGenerator generator;
  final DateTime Function() _now;
  DailyCircuitState _state = const DailyCircuitState();
  DailyCircuitState get state => _state;

  Future<void> initialize() async {
    try {
      final generated = generator.generate(_now());
      var circuit = await repository.getDailyCircuit(generated.utcDateKey);
      if (circuit == null) {
        circuit = generated;
        await repository.saveDailyCircuit(circuit);
      } else if (circuit.status != 'completed' &&
          circuit.benchmarkIds.any((id) => !generator.supports(id))) {
        circuit = generator.migrateActive(circuit, generated);
        await repository.saveDailyCircuit(circuit);
      }
      CircuitSummary? summary;
      if (circuit.aggregateSummary != null) {
        try {
          summary = CircuitSummary.fromJson(circuit.aggregateSummary!);
        } catch (_) {}
      }
      _state = DailyCircuitState(
          phase: circuit.status == 'completed'
              ? DailyCircuitPhase.completed
              : DailyCircuitPhase.overview,
          circuit: circuit,
          summary: summary);
    } catch (error) {
      _state = DailyCircuitState(
          phase: DailyCircuitPhase.error, errorMessage: error.toString());
    }
    notifyListeners();
  }

  String? get nextBenchmarkId {
    final circuit = _state.circuit;
    if (circuit == null) return null;
    for (final id in circuit.benchmarkIds) {
      if (!circuit.completedBenchmarkIds.contains(id)) return id;
    }
    return null;
  }

  Future<void> saveContext(SelfReportContext context) async {
    final circuit = _state.circuit;
    if (circuit == null || circuit.status == 'completed') return;
    final updated = circuit.copyWith(context: context);
    await repository.saveDailyCircuit(updated);
    _state = DailyCircuitState(phase: _state.phase, circuit: updated);
    notifyListeners();
  }

  /// Advances only after a benchmark screen explicitly reports valid completion.
  Future<void> activityReturned(
      {required String benchmarkId,
      required bool completed,
      String? sessionId}) async {
    final circuit = _state.circuit;
    if (circuit == null ||
        !completed ||
        sessionId == null ||
        circuit.status == 'completed' ||
        circuit.completedBenchmarkIds.contains(benchmarkId)) {
      return;
    }
    final completedIds = [...circuit.completedBenchmarkIds, benchmarkId];
    final sessionIds = {...circuit.activitySessionIds, benchmarkId: sessionId};
    final isComplete = completedIds.length == circuit.benchmarkIds.length;
    var updated = circuit.copyWith(
        status: isComplete ? 'completed' : 'in_progress',
        completionPercentage: completedIds.length / circuit.benchmarkIds.length,
        completedBenchmarkIds: completedIds,
        activitySessionIds: sessionIds);
    if (isComplete) {
      final streak = const StreakCalculator()
          .complete(await streakStore.read(), circuit.utcDateKey);
      await streakStore.write(streak);
      final summary = await _buildSummary(updated, streak.current);
      updated = updated.copyWith(aggregateSummary: summary.toJson());
      await repository.saveDailyCircuit(updated);
      _state = DailyCircuitState(
          phase: DailyCircuitPhase.completed,
          circuit: updated,
          summary: summary);
    } else {
      await repository.saveDailyCircuit(updated);
      _state = DailyCircuitState(
          phase: DailyCircuitPhase.transition, circuit: updated);
    }
    notifyListeners();
  }

  void continueFromTransition() {
    if (_state.phase == DailyCircuitPhase.transition) {
      _state = DailyCircuitState(
          phase: DailyCircuitPhase.overview, circuit: _state.circuit);
      notifyListeners();
    }
  }

  Future<CircuitSummary> _buildSummary(DailyCircuit circuit, int streak) async {
    final sessions = <BenchmarkSession>[];
    for (final sessionId in circuit.activitySessionIds.values) {
      final session = await sessionRepository.find(sessionId);
      if (session?.result?.validity == AttemptValidity.valid) {
        sessions.add(session!);
      }
    }
    final strongest = sessions.isEmpty
        ? null
        : sessions.reduce((a, b) =>
            (a.result?.gameScore ?? 0) >= (b.result?.gameScore ?? 0) ? a : b);
    final consistent = sessions.isEmpty
        ? null
        : sessions.reduce((a, b) => (a.result?.consistencyScore ?? 0) >=
                (b.result?.consistencyScore ?? 0)
            ? a
            : b);
    final currentScores = sessions.map((s) => s.result!.gameScore).toList();
    final history = <double>[];
    for (final id in circuit.benchmarkIds) {
      final recent =
          await sessionRepository.listSessionsForBenchmark(id, limit: 6);
      history.addAll(recent
          .where((s) =>
              !circuit.activitySessionIds.values.contains(s.sessionId) &&
              s.result?.validity == AttemptValidity.valid)
          .map((s) => s.result!.gameScore)
          .take(5));
    }
    final average = currentScores.isEmpty
        ? 0.0
        : currentScores.reduce((a, b) => a + b) / currentScores.length;
    return CircuitSummary(
        activitiesCompleted: circuit.completedBenchmarkIds.length,
        strongestCategory: strongest == null
            ? 'Not available'
            : benchmarkCategory(strongest.benchmarkId),
        mostConsistentActivity: consistent == null
            ? 'Not available'
            : benchmarkName(consistent.benchmarkId),
        baselineMessage: recentBaselineMessage(average, history),
        totalGameScore: currentScores.fold(0, (sum, score) => sum + score),
        streak: streak,
        contextNote: circuit.context?.note);
  }

  Future<void> refreshForDateChange() async {
    final key = generator.generate(_now()).utcDateKey;
    if (_state.circuit?.utcDateKey != key) {
      _state = const DailyCircuitState();
      notifyListeners();
      await initialize();
    }
  }
}
