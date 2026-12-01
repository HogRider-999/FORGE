import 'package:sqlite3/sqlite3.dart';

part '../features/training/data/exercise_repository.dart';

class UnsupportedDatabaseVersion implements Exception {
  const UnsupportedDatabaseVersion(this.version);
  final int version;
}

/// Owns the versioned local database. Callers must close it when finished.
class ForgeDatabase {
  ForgeDatabase._(this._db);
  final Database _db;
  static const schemaVersion = 2;

  static ForgeDatabase open(String path) {
    final db = sqlite3.open(path);
    try {
      db.execute('PRAGMA foreign_keys = ON');
      final version =
          db.select('PRAGMA user_version').first.values.first as int;
      if (version > schemaVersion) {
        throw UnsupportedDatabaseVersion(version);
      }
      if (version == 0) {
        db.execute('BEGIN IMMEDIATE');
        try {
          db.execute(
            'CREATE TABLE preferences (key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)',
          );
          db.execute('PRAGMA user_version = 1');
          db.execute('COMMIT');
        } catch (_) {
          db.execute('ROLLBACK');
          rethrow;
        }
      }
      if (version < 2) {
        db.execute('BEGIN IMMEDIATE');
        try {
          db.execute('''CREATE TABLE exercises (
            id TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL CHECK(length(trim(name)) > 0),
            measurement TEXT NOT NULL CHECK(measurement IN ('loadReps', 'bodyweight', 'assisted', 'time', 'distance')),
            equipment TEXT NOT NULL DEFAULT '',
            archived INTEGER NOT NULL DEFAULT 0 CHECK(archived IN (0, 1))
          )''');
          db.execute(
            'CREATE INDEX exercises_active_name ON exercises(archived, name)',
          );
          db.execute('PRAGMA user_version = 2');
          db.execute('COMMIT');
        } catch (_) {
          db.execute('ROLLBACK');
          rethrow;
        }
      }
      return ForgeDatabase._(db);
    } catch (_) {
      db.close();
      rethrow;
    }
  }

  String? preference(String key) {
    final rows = _db.select('SELECT value FROM preferences WHERE key = ?', [
      key,
    ]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  void setPreference(String key, String value) {
    _db.execute(
      'INSERT INTO preferences (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value',
      [key, value],
    );
  }

  void close() => _db.close();
}
