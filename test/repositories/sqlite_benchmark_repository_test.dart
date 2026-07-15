import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/database/local_database.dart';
import 'package:mindmetric/database/local_models.dart';
import 'package:mindmetric/database/database_schema.dart';
import 'package:mindmetric/repositories/sqlite_benchmark_repository.dart';

BenchmarkSession session(String id,
        {DateTime? completedAt,
        AttemptValidity validity = AttemptValidity.valid,
        double metric = 100}) =>
    BenchmarkSession(
        sessionId: id,
        benchmarkId: 'reaction',
        benchmarkVersion: 1,
        startedAt: DateTime.utc(2026, 1, 1),
        completedAt: completedAt,
        status: completedAt == null
            ? BenchmarkStatus.active
            : BenchmarkStatus.completed,
        seed: 12,
        attempts: [
          BenchmarkAttempt(
              attemptId: '$id-attempt',
              attemptNumber: 1,
              startedAt: DateTime.utc(2026, 1, 1),
              completedAt: completedAt,
              rawMetrics: [
                MetricValue(
                    key: 'reaction',
                    displayName: 'Reaction',
                    numericValue: metric,
                    unit: 'ms',
                    lowerIsBetter: true)
              ],
              rawEvents: [
                RawBenchmarkEvent(
                    type: 'tap',
                    monotonicTimestamp: const Duration(milliseconds: 100))
              ],
              validity: validity,
              invalidReason:
                  validity == AttemptValidity.invalid ? 'Early tap' : null)
        ],
        result: BenchmarkResult(
            primaryMetric: MetricValue(
                key: 'reaction',
                displayName: 'Reaction',
                numericValue: metric,
                unit: 'ms',
                lowerIsBetter: true),
            gameScore: 50,
            consistencyScore: .8,
            validity: validity,
            summary: 'Summary',
            benchmarkVersion: 1));

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late LocalDatabase database;
  late SqliteBenchmarkRepository repository;
  setUp(() {
    database = LocalDatabase.inMemory();
    repository = SqliteBenchmarkRepository(database);
  });
  tearDown(() async => database.close());

  test('creates the first schema and round trips sessions and attempts',
      () async {
    final original = session('one', completedAt: DateTime.utc(2026, 1, 2));
    await repository.save(original);
    final loaded = await repository.find('one');
    expect(loaded?.benchmarkId, 'reaction');
    expect(loaded?.attempts.single.rawEvents.single.type, 'tap');
  });

  test('selects valid personal best and excludes invalid attempts', () async {
    await repository.save(
        session('slow', completedAt: DateTime.utc(2026, 1, 2), metric: 300));
    await repository.save(session('invalid',
        completedAt: DateTime.utc(2026, 1, 3),
        metric: 10,
        validity: AttemptValidity.invalid));
    await repository.save(
        session('fast', completedAt: DateTime.utc(2026, 1, 4), metric: 150));
    expect(
        (await repository.getValidPersonalBest('reaction'))?.sessionId, 'fast');
  });

  test('supports date ranges and prevents duplicate session IDs', () async {
    await repository
        .save(session('one', completedAt: DateTime.utc(2026, 1, 2)));
    await repository
        .save(session('two', completedAt: DateTime.utc(2026, 2, 2)));
    expect(
        (await repository.getDateRangeSessions(
                DateTime.utc(2026, 1, 1), DateTime.utc(2026, 1, 31)))
            .map((s) => s.sessionId),
        ['one']);
    await expectLater(
        repository.save(session('one', completedAt: DateTime.utc(2026, 1, 2))),
        throwsA(isA<Exception>()));
  });

  test('handles malformed optional JSON and deletes all data', () async {
    final db = await database.database;
    await db.insert('sessions', {
      'session_id': 'broken',
      'benchmark_id': 'reaction',
      'benchmark_version': 1,
      'started_at': '2026-01-01T00:00:00.000Z',
      'status': 'completed',
      'seed': 1,
      'primary_metric_json': '{bad',
      'validity': 'valid'
    });
    expect((await repository.find('broken'))?.result, isNull);
    await repository
        .save(session('good', completedAt: DateTime.utc(2026, 1, 2)));
    await repository.deleteAllData();
    expect(await repository.listRecentSessions(), isEmpty);
  });

  test('round trips resumable daily circuit fields', () async {
    const circuit = DailyCircuit(
        circuitId: 'daily-v1-2026-07-15',
        utcDateKey: '2026-07-15',
        benchmarkIds: ['a', 'b', 'c', 'd'],
        status: 'in_progress',
        completionPercentage: .25,
        generatorVersion: 1,
        completedBenchmarkIds: ['a'],
        activitySessionIds: {'a': 'session-a'},
        context: SelfReportContext(note: 'Focused'));
    await repository.saveDailyCircuit(circuit);
    final loaded = await repository.getDailyCircuit('2026-07-15');
    expect(loaded?.completedBenchmarkIds, ['a']);
    expect(loaded?.activitySessionIds['a'], 'session-a');
    expect(loaded?.context?.note, 'Focused');
  });

  test('migrates version one daily circuits to resumable schema', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute(
        "CREATE TABLE daily_circuits (circuit_id TEXT PRIMARY KEY, utc_date_key TEXT NOT NULL UNIQUE, benchmark_ids_json TEXT NOT NULL, status TEXT NOT NULL, completion_percentage REAL NOT NULL, aggregate_summary TEXT, context_json TEXT)");
    await DatabaseSchema.migrate(db, 1, 2);
    final columns = await db.rawQuery('PRAGMA table_info(daily_circuits)');
    final names = columns.map((row) => row['name']).toSet();
    expect(
        names,
        containsAll([
          'generator_version',
          'completed_benchmark_ids_json',
          'activity_session_ids_json'
        ]));
    await db.close();
  });
}
