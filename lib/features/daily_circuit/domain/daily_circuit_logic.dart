import 'dart:convert';

import '../../../benchmark_engine/application/app_benchmark_registry.dart';
import '../../../benchmark_engine/application/benchmark_services.dart';
import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../database/local_models.dart';

abstract interface class DailyCircuitRepository {
  Future<void> saveDailyCircuit(DailyCircuit circuit);
  Future<DailyCircuit?> getDailyCircuit(String utcDateKey);
  Future<List<String>> listCompletedCircuitDateKeys();
}

abstract interface class CircuitSessionRepository {
  Future<BenchmarkSession?> find(String sessionId);
  Future<List<BenchmarkSession>> listSessionsForBenchmark(String benchmarkId,
      {int limit = 100});
}

/// Versioned deterministic UTC circuit generator.
class DailyCircuitGenerator {
  const DailyCircuitGenerator({this.version = 3});
  final int version;
  static const availableIds = [
    BenchmarkIds.reactionTime,
    BenchmarkIds.sequenceMemory,
    BenchmarkIds.numberMemory,
    BenchmarkIds.visualMemory,
    BenchmarkIds.verbalMemory,
    BenchmarkIds.chimpTest,
    BenchmarkIds.timeSense
  ];

  bool supports(String benchmarkId) => availableIds.contains(benchmarkId);

  /// Replaces removed activities while preserving supported completed work.
  DailyCircuit migrateActive(DailyCircuit existing, DailyCircuit generated) {
    final ids = existing.benchmarkIds.where(supports).take(4).toList();
    for (final id in generated.benchmarkIds) {
      if (ids.length == 4) break;
      if (!ids.contains(id)) ids.add(id);
    }
    final completed =
        existing.completedBenchmarkIds.where((id) => ids.contains(id)).toList();
    final sessions = Map<String, String>.fromEntries(existing
        .activitySessionIds.entries
        .where((entry) => completed.contains(entry.key)));
    return DailyCircuit(
        circuitId: generated.circuitId,
        utcDateKey: generated.utcDateKey,
        benchmarkIds: List.unmodifiable(ids),
        status: completed.isEmpty ? 'not_started' : 'in_progress',
        completionPercentage: completed.length / ids.length,
        generatorVersion: version,
        completedBenchmarkIds: List.unmodifiable(completed),
        activitySessionIds: Map.unmodifiable(sessions),
        context: existing.context);
  }

  DailyCircuit generate(DateTime instant) {
    final utc = instant.toUtc();
    final key = _dateKey(utc);
    final selected = _selectionFor(key);
    final previous =
        _selectionFor(_dateKey(utc.subtract(const Duration(days: 1))));
    if (selected.toSet().containsAll(previous) &&
        previous.toSet().containsAll(selected)) {
      final replacement =
          availableIds.firstWhere((id) => !selected.contains(id));
      selected[selected.length - 1] = replacement;
    }
    return DailyCircuit(
        circuitId: 'daily-v$version-$key',
        utcDateKey: key,
        benchmarkIds: List.unmodifiable(selected),
        status: 'not_started',
        completionPercentage: 0,
        generatorVersion: version);
  }

  List<String> _selectionFor(String key) {
    final values = [...availableIds];
    final random = RandomSeeded(_stableSeed('v$version:$key'));
    for (var i = values.length - 1; i > 0; i--) {
      final j = random.nextInt(i + 1);
      final item = values[i];
      values[i] = values[j];
      values[j] = item;
    }
    return values.take(4).toList();
  }

  static int _stableSeed(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  static String _dateKey(DateTime utc) =>
      '${utc.year.toString().padLeft(4, '0')}-${utc.month.toString().padLeft(2, '0')}-${utc.day.toString().padLeft(2, '0')}';
}

class StreakState {
  const StreakState(
      {required this.current,
      required this.longest,
      this.lastCompletedDateKey});
  final int current, longest;
  final String? lastCompletedDateKey;
}

abstract interface class CircuitStreakStore {
  Future<StreakState> read();
  Future<void> write(StreakState state);
}

class StreakCalculator {
  const StreakCalculator();
  StreakState complete(StreakState current, String utcDateKey) {
    if (current.lastCompletedDateKey == utcDateKey) return current;
    final date = DateTime.parse('${utcDateKey}T00:00:00Z');
    final previous = current.lastCompletedDateKey == null
        ? null
        : DateTime.parse('${current.lastCompletedDateKey}T00:00:00Z');
    final nextCurrent =
        previous != null && date.difference(previous).inDays == 1
            ? current.current + 1
            : 1;
    return StreakState(
        current: nextCurrent,
        longest: nextCurrent > current.longest ? nextCurrent : current.longest,
        lastCompletedDateKey: utcDateKey);
  }
}

class CircuitSummary {
  const CircuitSummary(
      {required this.activitiesCompleted,
      required this.strongestCategory,
      required this.mostConsistentActivity,
      required this.baselineMessage,
      required this.totalGameScore,
      required this.streak,
      this.contextNote});
  final int activitiesCompleted, streak;
  final String strongestCategory, mostConsistentActivity, baselineMessage;
  final double totalGameScore;
  final String? contextNote;
  String toJson() => jsonEncode({
        'activitiesCompleted': activitiesCompleted,
        'strongestCategory': strongestCategory,
        'mostConsistentActivity': mostConsistentActivity,
        'baselineMessage': baselineMessage,
        'totalGameScore': totalGameScore,
        'streak': streak,
        'contextNote': contextNote
      });
  factory CircuitSummary.fromJson(String raw) {
    final json = jsonDecode(raw) as Map;
    return CircuitSummary(
        activitiesCompleted: json['activitiesCompleted'] as int,
        strongestCategory: json['strongestCategory'] as String,
        mostConsistentActivity: json['mostConsistentActivity'] as String,
        baselineMessage: json['baselineMessage'] as String,
        totalGameScore: (json['totalGameScore'] as num).toDouble(),
        streak: json['streak'] as int,
        contextNote: json['contextNote'] as String?);
  }
}

String recentBaselineMessage(double currentAverage, List<double> recentScores) {
  if (recentScores.length < 3) return 'Not enough history yet';
  final recent = recentScores.reduce((a, b) => a + b) / recentScores.length;
  if (currentAverage > recent * 1.05) return 'Above your recent average';
  if (currentAverage < recent * .95) return 'Below your recent average';
  return 'Near your usual range';
}

String benchmarkCategory(String id) => switch (id) {
      BenchmarkIds.reactionTime => 'Speed',
      BenchmarkIds.sequenceMemory => 'Memory',
      BenchmarkIds.numberMemory => 'Memory',
      BenchmarkIds.visualMemory => 'Memory',
      BenchmarkIds.verbalMemory => 'Memory',
      BenchmarkIds.chimpTest => 'Focus',
      BenchmarkIds.timeSense => 'Timing',
      _ => 'General'
    };
String benchmarkName(String id) =>
    appBenchmarkRegistry.findById(id)?.name ??
    switch (id) {
      'signal_control' => 'Signal Control',
      'rule_switch' => 'Rule Switch',
      _ => id,
    };
String benchmarkRoute(String id) => '/benchmark/${id.replaceAll('_', '-')}';
