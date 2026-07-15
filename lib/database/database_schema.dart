import 'package:sqflite/sqflite.dart';

/// Versioned SQLite schema for local benchmark history.
abstract final class DatabaseSchema {
  static const version = 2;

  static Future<void> create(Database db, int version) async {
    await db.execute('''CREATE TABLE sessions (
      session_id TEXT PRIMARY KEY,
      benchmark_id TEXT NOT NULL,
      benchmark_version INTEGER NOT NULL,
      started_at TEXT NOT NULL,
      completed_at TEXT,
      status TEXT NOT NULL,
      seed INTEGER NOT NULL,
      primary_metric_json TEXT,
      game_score REAL,
      consistency_score REAL,
      validity TEXT,
      summary TEXT
    )''');
    await db.execute('''CREATE TABLE attempts (
      attempt_id TEXT PRIMARY KEY,
      session_id TEXT NOT NULL REFERENCES sessions(session_id) ON DELETE CASCADE,
      attempt_number INTEGER NOT NULL,
      started_at TEXT NOT NULL,
      completed_at TEXT,
      raw_metrics_json TEXT NOT NULL,
      raw_events_json TEXT NOT NULL,
      validity TEXT NOT NULL,
      invalid_reason TEXT
    )''');
    await db.execute('''CREATE TABLE daily_circuits (
      circuit_id TEXT PRIMARY KEY,
      utc_date_key TEXT NOT NULL UNIQUE,
      benchmark_ids_json TEXT NOT NULL,
      status TEXT NOT NULL,
      completion_percentage REAL NOT NULL,
      aggregate_summary TEXT,
      context_json TEXT,
      generator_version INTEGER NOT NULL DEFAULT 1,
      completed_benchmark_ids_json TEXT NOT NULL DEFAULT '[]',
      activity_session_ids_json TEXT NOT NULL DEFAULT '{}'
    )''');
    await db.execute(
        'CREATE INDEX sessions_benchmark_idx ON sessions(benchmark_id)');
    await db.execute(
        'CREATE INDEX sessions_completion_idx ON sessions(completed_at)');
    await db
        .execute('CREATE INDEX sessions_validity_idx ON sessions(validity)');
    await db
        .execute('CREATE INDEX attempts_session_idx ON attempts(session_id)');
    await db
        .execute('CREATE INDEX attempts_validity_idx ON attempts(validity)');
    await db.execute(
        'CREATE INDEX circuits_date_idx ON daily_circuits(utc_date_key)');
  }

  static Future<void> migrate(
      Database db, int oldVersion, int newVersion) async {
    for (var version = oldVersion + 1; version <= newVersion; version++) {
      switch (version) {
        // Future migrations must be additive and receive their own version.
        case 1:
          await create(db, version);
        case 2:
          await db.execute(
              'ALTER TABLE daily_circuits ADD COLUMN generator_version INTEGER NOT NULL DEFAULT 1');
          await db.execute(
              "ALTER TABLE daily_circuits ADD COLUMN completed_benchmark_ids_json TEXT NOT NULL DEFAULT '[]'");
          await db.execute(
              "ALTER TABLE daily_circuits ADD COLUMN activity_session_ids_json TEXT NOT NULL DEFAULT '{}'");
      }
    }
  }
}
