import 'dart:convert';

import '../../../benchmark_engine/domain/benchmark_models.dart';
import '../../../database/local_models.dart';
import '../../../repositories/sqlite_benchmark_repository.dart';

/// Builds portable exports from domain models rather than database rows.
class LocalDataExportService {
  const LocalDataExportService(this.repository);

  final SqliteBenchmarkRepository repository;

  /// Returns a versioned JSON document containing all local history.
  Future<String> buildJson({DateTime? exportedAt}) async {
    final sessions = await repository.listRecentSessions(limit: 100000);
    final circuits = await repository.listDailyCircuits();
    return const JsonEncoder.withIndent('  ').convert({
      'formatVersion': 1,
      'exportedAt': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'sessions': sessions.map(_sessionJson).toList(),
      'dailyCircuits': circuits.map(_circuitJson).toList(),
    });
  }

  /// Returns one summary row per session for spreadsheet use.
  Future<String> buildCsv() async {
    final sessions = await repository.listRecentSessions(limit: 100000);
    final rows = <List<Object?>>[
      const [
        'session_id',
        'benchmark_id',
        'completed_at_utc',
        'status',
        'validity',
        'primary_metric',
        'primary_value',
        'unit',
        'game_score',
        'consistency_score'
      ],
      for (final session in sessions)
        [
          session.sessionId,
          session.benchmarkId,
          session.completedAt?.toUtc().toIso8601String(),
          session.status.name,
          session.result?.validity.name,
          session.result?.primaryMetric.key,
          session.result?.primaryMetric.numericValue,
          session.result?.primaryMetric.unit,
          session.result?.gameScore,
          session.result?.consistencyScore,
        ]
    ];
    return rows.map((row) => row.map(_csvCell).join(',')).join('\r\n');
  }

  static Map<String, Object?> _sessionJson(BenchmarkSession session) => {
        'sessionId': session.sessionId,
        'benchmarkId': session.benchmarkId,
        'benchmarkVersion': session.benchmarkVersion,
        'startedAt': session.startedAt.toUtc().toIso8601String(),
        'completedAt': session.completedAt?.toUtc().toIso8601String(),
        'status': session.status.name,
        'seed': session.seed,
        'attempts':
            session.attempts.map((attempt) => attempt.toJson()).toList(),
        'result': session.result?.toJson(),
      };

  static Map<String, Object?> _circuitJson(DailyCircuit circuit) => {
        'circuitId': circuit.circuitId,
        'utcDateKey': circuit.utcDateKey,
        'generatorVersion': circuit.generatorVersion,
        'benchmarkIds': circuit.benchmarkIds,
        'completedBenchmarkIds': circuit.completedBenchmarkIds,
        'activitySessionIds': circuit.activitySessionIds,
        'status': circuit.status,
        'completionPercentage': circuit.completionPercentage,
        'aggregateSummary': circuit.aggregateSummary,
        'optionalContext': circuit.context == null
            ? null
            : {
                'sleepDurationHours': circuit.context!.sleepDurationHours,
                'caffeineCategory': circuit.context!.caffeineCategory,
                'moodCategory': circuit.context!.moodCategory,
                'exercise': circuit.context!.exercise,
                'note': circuit.context!.note,
              },
      };

  static String _csvCell(Object? value) {
    final text = value?.toString() ?? '';
    return '"${text.replaceAll('"', '""')}"';
  }
}
