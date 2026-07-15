import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../benchmark_engine/application/benchmark_services.dart';
import '../benchmark_engine/domain/benchmark_models.dart';
import '../database/local_database.dart';
import '../database/local_models.dart';
import '../features/daily_circuit/domain/daily_circuit_logic.dart';

/// SQLite-backed repository for benchmark sessions and daily circuits.
class SqliteBenchmarkRepository
    implements
        BenchmarkRepository,
        DailyCircuitRepository,
        CircuitSessionRepository {
  SqliteBenchmarkRepository(this.localDatabase,
      {BenchmarkSessionIdGenerator? idGenerator})
      : _idGenerator = idGenerator ?? const UuidBenchmarkSessionIdGenerator();
  final LocalDatabase localDatabase;
  final BenchmarkSessionIdGenerator _idGenerator;

  @override
  Future<void> save(BenchmarkSession session) async {
    final db = await localDatabase.database;
    await db.transaction((txn) async {
      await txn.insert('sessions', _sessionRow(session),
          conflictAlgorithm: ConflictAlgorithm.abort);
      for (final attempt in session.attempts) {
        await txn.insert('attempts', _attemptRow(session.sessionId, attempt),
            conflictAlgorithm: ConflictAlgorithm.abort);
      }
    });
  }

  @override
  Future<BenchmarkSession?> find(String sessionId) async {
    final db = await localDatabase.database;
    final rows = await db.query('sessions',
        where: 'session_id = ?', whereArgs: [sessionId], limit: 1);
    return rows.isEmpty
        ? null
        : _sessionFromRow(rows.single, await _attempts(db, sessionId));
  }

  /// Returns newest sessions, including invalid sessions for history display.
  Future<List<BenchmarkSession>> listRecentSessions({int limit = 20}) =>
      _querySessions(orderBy: 'started_at DESC', limit: limit);

  /// Returns sessions for one benchmark, newest first.
  @override
  Future<List<BenchmarkSession>> listSessionsForBenchmark(String benchmarkId,
          {int limit = 100}) =>
      _querySessions(
          where: 'benchmark_id = ?',
          whereArgs: [benchmarkId],
          orderBy: 'started_at DESC',
          limit: limit);

  /// Finds the best valid primary metric, respecting whether lower is better.
  Future<BenchmarkSession?> getValidPersonalBest(String benchmarkId) async {
    final sessions = await listSessionsForBenchmark(benchmarkId);
    BenchmarkSession? best;
    for (final session in sessions.where((s) =>
        s.result?.validity == AttemptValidity.valid &&
        s.result?.primaryMetric != null)) {
      if (best == null) {
        best = session;
        continue;
      }
      final candidate = session.result!.primaryMetric;
      final current = best.result!.primaryMetric;
      final isBetter = candidate.lowerIsBetter
          ? candidate.numericValue < current.numericValue
          : candidate.numericValue > current.numericValue;
      if (isBetter) best = session;
    }
    return best;
  }

  /// Returns sessions completed in the inclusive UTC date range.
  Future<List<BenchmarkSession>> getDateRangeSessions(
          DateTime from, DateTime to) =>
      _querySessions(
          where: 'completed_at >= ? AND completed_at <= ?',
          whereArgs: [
            from.toUtc().toIso8601String(),
            to.toUtc().toIso8601String()
          ],
          orderBy: 'completed_at ASC');

  @override
  Future<void> saveDailyCircuit(DailyCircuit circuit) async {
    final db = await localDatabase.database;
    await db.insert('daily_circuits', _circuitRow(circuit),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<DailyCircuit?> getDailyCircuit(String utcDateKey) async {
    final db = await localDatabase.database;
    final rows = await db.query('daily_circuits',
        where: 'utc_date_key = ?', whereArgs: [utcDateKey], limit: 1);
    return rows.isEmpty ? null : _circuitFromRow(rows.single);
  }

  /// Returns all locally stored circuits, newest first, for user export.
  Future<List<DailyCircuit>> listDailyCircuits() async {
    final db = await localDatabase.database;
    final rows = await db.query('daily_circuits', orderBy: 'utc_date_key DESC');
    return rows.map(_circuitFromRow).toList(growable: false);
  }

  @override
  Future<List<String>> listCompletedCircuitDateKeys() async {
    final db = await localDatabase.database;
    final rows = await db.query('daily_circuits',
        columns: ['utc_date_key'],
        where: 'status = ?',
        whereArgs: ['completed'],
        orderBy: 'utc_date_key ASC');
    return rows.map((row) => row['utc_date_key']! as String).toList();
  }

  /// Permanently deletes all local sessions, attempts, and circuits.
  Future<void> deleteAllData() async {
    final db = await localDatabase.database;
    await db.transaction((txn) async {
      await txn.delete('attempts');
      await txn.delete('sessions');
      await txn.delete('daily_circuits');
    });
  }

  Future<List<BenchmarkSession>> _querySessions(
      {String? where,
      List<Object?>? whereArgs,
      String? orderBy,
      int? limit}) async {
    final db = await localDatabase.database;
    final rows = await db.query('sessions',
        where: where, whereArgs: whereArgs, orderBy: orderBy, limit: limit);
    return [
      for (final row in rows)
        _sessionFromRow(row, await _attempts(db, row['session_id']! as String))
    ];
  }

  Future<List<BenchmarkAttempt>> _attempts(
      DatabaseExecutor db, String sessionId) async {
    final rows = await db.query('attempts',
        where: 'session_id = ?',
        whereArgs: [sessionId],
        orderBy: 'attempt_number ASC');
    return [for (final row in rows) _attemptFromRow(row)];
  }

  Map<String, Object?> _sessionRow(BenchmarkSession session) => {
        'session_id': session.sessionId,
        'benchmark_id': session.benchmarkId,
        'benchmark_version': session.benchmarkVersion,
        'started_at': session.startedAt.toUtc().toIso8601String(),
        'completed_at': session.completedAt?.toUtc().toIso8601String(),
        'status': session.status.name,
        'seed': session.seed,
        'primary_metric_json': session.result == null
            ? null
            : jsonEncode(session.result!.primaryMetric.toJson()),
        'game_score': session.result?.gameScore,
        'consistency_score': session.result?.consistencyScore,
        'validity': session.result?.validity.name,
        'summary': session.result?.summary
      };
  Map<String, Object?> _attemptRow(
          String sessionId, BenchmarkAttempt attempt) =>
      {
        'attempt_id': attempt.attemptId ?? _idGenerator.generate(),
        'session_id': sessionId,
        'attempt_number': attempt.attemptNumber,
        'started_at': attempt.startedAt.toUtc().toIso8601String(),
        'completed_at': attempt.completedAt?.toUtc().toIso8601String(),
        'raw_metrics_json':
            jsonEncode(attempt.rawMetrics.map((m) => m.toJson()).toList()),
        'raw_events_json':
            jsonEncode(attempt.rawEvents.map((e) => e.toJson()).toList()),
        'validity': attempt.validity.name,
        'invalid_reason': attempt.invalidReason
      };

  BenchmarkSession _sessionFromRow(
      Map<String, Object?> row, List<BenchmarkAttempt> attempts) {
    final metric = _decodeMetric(row['primary_metric_json'] as String?);
    final validity =
        _enumOrNull(AttemptValidity.values, row['validity'] as String?);
    final result = metric == null || validity == null
        ? null
        : BenchmarkResult(
            primaryMetric: metric,
            gameScore: (row['game_score'] as num?)?.toDouble() ?? 0,
            consistencyScore:
                (row['consistency_score'] as num?)?.toDouble() ?? 0,
            validity: validity,
            summary: row['summary'] as String? ?? '',
            benchmarkVersion: row['benchmark_version']! as int);
    return BenchmarkSession(
        sessionId: row['session_id']! as String,
        benchmarkId: row['benchmark_id']! as String,
        benchmarkVersion: row['benchmark_version']! as int,
        startedAt: DateTime.parse(row['started_at']! as String),
        completedAt: row['completed_at'] == null
            ? null
            : DateTime.tryParse(row['completed_at']! as String),
        status: _enumOrNull(BenchmarkStatus.values, row['status']! as String) ??
            BenchmarkStatus.error,
        seed: row['seed']! as int,
        attempts: attempts,
        result: result);
  }

  BenchmarkAttempt _attemptFromRow(Map<String, Object?> row) =>
      BenchmarkAttempt(
          attemptId: row['attempt_id']! as String,
          attemptNumber: row['attempt_number']! as int,
          startedAt: DateTime.parse(row['started_at']! as String),
          completedAt: row['completed_at'] == null
              ? null
              : DateTime.tryParse(row['completed_at']! as String),
          rawMetrics: _decodeMetrics(row['raw_metrics_json'] as String?),
          rawEvents: _decodeEvents(row['raw_events_json'] as String?),
          validity:
              _enumOrNull(AttemptValidity.values, row['validity'] as String?) ??
                  AttemptValidity.invalid,
          invalidReason: row['invalid_reason'] as String?);

  static T? _enumOrNull<T extends Enum>(List<T> values, String? name) {
    for (final value in values) {
      if (value.name == name) return value;
    }
    return null;
  }

  static MetricValue? _decodeMetric(String? raw) {
    try {
      return raw == null
          ? null
          : MetricValue.fromJson(
              Map<String, Object?>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return null;
    }
  }

  static List<MetricValue> _decodeMetrics(String? raw) {
    try {
      return raw == null
          ? const []
          : (jsonDecode(raw) as List)
              .map((e) =>
                  MetricValue.fromJson(Map<String, Object?>.from(e as Map)))
              .toList();
    } catch (_) {
      return const [];
    }
  }

  static List<RawBenchmarkEvent> _decodeEvents(String? raw) {
    try {
      return raw == null
          ? const []
          : (jsonDecode(raw) as List)
              .map((e) => RawBenchmarkEvent.fromJson(
                  Map<String, Object?>.from(e as Map)))
              .toList();
    } catch (_) {
      return const [];
    }
  }

  Map<String, Object?> _circuitRow(DailyCircuit c) => {
        'circuit_id': c.circuitId,
        'utc_date_key': c.utcDateKey,
        'benchmark_ids_json': jsonEncode(c.benchmarkIds),
        'status': c.status,
        'completion_percentage': c.completionPercentage,
        'aggregate_summary': c.aggregateSummary,
        'generator_version': c.generatorVersion,
        'completed_benchmark_ids_json': jsonEncode(c.completedBenchmarkIds),
        'activity_session_ids_json': jsonEncode(c.activitySessionIds),
        'context_json': c.context == null
            ? null
            : jsonEncode({
                'sleepDurationHours': c.context!.sleepDurationHours,
                'caffeineCategory': c.context!.caffeineCategory,
                'moodCategory': c.context!.moodCategory,
                'exercise': c.context!.exercise,
                'note': c.context!.note
              })
      };
  DailyCircuit _circuitFromRow(Map<String, Object?> row) {
    List<String> ids = const [];
    List<String> completedIds = const [];
    Map<String, String> sessionIds = const {};
    SelfReportContext? context;
    try {
      ids = List<String>.from(
          jsonDecode(row['benchmark_ids_json']! as String) as List);
    } catch (_) {}
    try {
      completedIds = List<String>.from(
          jsonDecode(row['completed_benchmark_ids_json']! as String) as List);
    } catch (_) {}
    try {
      sessionIds = Map<String, String>.from(
          jsonDecode(row['activity_session_ids_json']! as String) as Map);
    } catch (_) {}
    try {
      final json = jsonDecode(row['context_json']! as String) as Map;
      context = SelfReportContext(
          sleepDurationHours: (json['sleepDurationHours'] as num?)?.toDouble(),
          caffeineCategory: json['caffeineCategory'] as String?,
          moodCategory: json['moodCategory'] as String?,
          exercise: json['exercise'] as bool? ?? false,
          note: json['note'] as String?);
    } catch (_) {}
    return DailyCircuit(
        circuitId: row['circuit_id']! as String,
        utcDateKey: row['utc_date_key']! as String,
        benchmarkIds: ids,
        status: row['status']! as String,
        completionPercentage: (row['completion_percentage']! as num).toDouble(),
        generatorVersion: row['generator_version'] as int? ?? 1,
        completedBenchmarkIds: completedIds,
        activitySessionIds: sessionIds,
        aggregateSummary: row['aggregate_summary'] as String?,
        context: context);
  }
}
