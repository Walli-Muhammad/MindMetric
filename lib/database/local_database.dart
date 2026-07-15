import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'database_schema.dart';

/// Opens the app database and applies schema migrations in one place.
class LocalDatabase {
  LocalDatabase({this.factory, this.databasePath});
  LocalDatabase.inMemory({DatabaseFactory? factory})
      : this(factory: factory, databasePath: inMemoryDatabasePath);
  final DatabaseFactory? factory;
  final String? databasePath;
  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    final dbFactory = factory ?? databaseFactory;
    final dbPath =
        databasePath ?? path.join(await getDatabasesPath(), 'mindmetric.db');
    _database = await dbFactory.openDatabase(dbPath,
        options: OpenDatabaseOptions(
            version: DatabaseSchema.version,
            onCreate: DatabaseSchema.create,
            onUpgrade: DatabaseSchema.migrate,
            onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON')));
    return _database!;
  }

  Future<void> close() async {
    await _database?.close();
    _database = null;
  }
}
