import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindmetric/benchmark_engine/domain/benchmark_models.dart';
import 'package:mindmetric/database/local_database.dart';
import 'package:mindmetric/database/local_models.dart';
import 'package:mindmetric/features/settings/application/local_data_export_service.dart';
import 'package:mindmetric/repositories/sqlite_benchmark_repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  test('exports structured JSON and CSV from domain models', () async {
    final database = LocalDatabase.inMemory();
    final repository = SqliteBenchmarkRepository(database);
    await repository.save(BenchmarkSession(
      sessionId: 'session-one',
      benchmarkId: 'reaction-time',
      benchmarkVersion: 1,
      startedAt: DateTime.utc(2026, 7, 15),
      completedAt: DateTime.utc(2026, 7, 15, 0, 1),
      status: BenchmarkStatus.completed,
      seed: 42,
      result: const BenchmarkResult(
          primaryMetric: MetricValue(
              key: 'median',
              displayName: 'Median',
              numericValue: 250,
              unit: 'ms',
              lowerIsBetter: true),
          gameScore: 80,
          consistencyScore: 75,
          validity: AttemptValidity.valid,
          summary: 'Personal result',
          benchmarkVersion: 1),
    ));
    await repository.saveDailyCircuit(const DailyCircuit(
      circuitId: 'circuit-one',
      utcDateKey: '2026-07-15',
      benchmarkIds: ['reaction-time'],
      status: 'completed',
      completionPercentage: 1,
      context: SelfReportContext(note: 'Private note'),
    ));
    final service = LocalDataExportService(repository);
    final document = jsonDecode(
            await service.buildJson(exportedAt: DateTime.utc(2026, 7, 15)))
        as Map<String, dynamic>;
    expect(document['formatVersion'], 1);
    expect(document['sessions'][0]['result']['primaryMetric']['numericValue'],
        250);
    expect(document['dailyCircuits'][0]['optionalContext']['note'],
        'Private note');
    expect(await service.buildCsv(), contains('session-one'));
    await database.close();
  });
}
