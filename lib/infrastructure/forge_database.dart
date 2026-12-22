import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:sqlite3/common.dart';
import 'package:uuid/uuid.dart';

import 'platform_database_stub.dart'
    if (dart.library.io) 'platform_database_io.dart'
    if (dart.library.js_interop) 'platform_database_web.dart'
    as platform_db;
import 'safety_backup_store.dart';
import '../features/wellness/data/weekly_plan.dart';
import '../features/wellness/foods/library.dart';

export 'safety_backup_store.dart';

part '../features/training/data/preset_program_repository.dart';
part 'local_account.dart';
part '../features/training/data/exercise_repository.dart';
part '../features/training/data/workout_repository.dart';
part '../features/training/data/program_repository.dart';
part '../features/backup/data/backup_export.dart';
part '../features/backup/data/backup_validation.dart';
part '../features/backup/data/backup_restore.dart';
part '../features/wellness/data/wellness_repository.dart';
part '../features/connect/data/connect_repository.dart';

class UnsupportedDatabaseVersion implements Exception {
  const UnsupportedDatabaseVersion(this.version);
  final int version;
}

/// Owns the versioned local database. Callers must close it when finished.
class ForgeDatabase {
  ForgeDatabase._(this._db);
  final CommonDatabase _db;
  static const schemaVersion = 5;

  static Future<ForgeDatabase> openApp() async =>
      _initialize(await platform_db.openPlatformDatabase('forge.sqlite'));

  static const _catalogName = 'forge_food_catalog.sqlite';
  static Future<CommonDatabase> openCatalog() =>
      platform_db.openPlatformDatabase(_catalogName);
  static Future<String> catalogPath() => platform_db.databasePath(_catalogName);

  static Future<SafetyBackupStore> defaultSafetyStore() =>
      platform_db.openPlatformSafetyStore();

  static ForgeDatabase open(String path) =>
      _initialize(platform_db.openSyncDatabase(path));

  static ForgeDatabase _initialize(CommonDatabase db) {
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
      if (version < 3) {
        db.execute('BEGIN IMMEDIATE');
        try {
          db.execute('''CREATE TABLE workout_sessions (
            id TEXT PRIMARY KEY NOT NULL,
            status TEXT NOT NULL CHECK(status IN ('active', 'finished')),
            started_at_utc TEXT NOT NULL,
            finished_at_utc TEXT,
            note TEXT NOT NULL DEFAULT '',
            CHECK((status = 'active' AND finished_at_utc IS NULL) OR
                  (status = 'finished' AND finished_at_utc IS NOT NULL))
          )''');
          db.execute(
            "CREATE UNIQUE INDEX one_active_workout ON workout_sessions(status) WHERE status = 'active'",
          );
          db.execute('''CREATE TABLE session_exercises (
            id TEXT PRIMARY KEY NOT NULL,
            session_id TEXT NOT NULL REFERENCES workout_sessions(id) ON DELETE CASCADE,
            exercise_id TEXT NOT NULL REFERENCES exercises(id),
            position INTEGER NOT NULL CHECK(position >= 0),
            name_snapshot TEXT NOT NULL,
            measurement_snapshot TEXT NOT NULL,
            equipment_snapshot TEXT NOT NULL,
            UNIQUE(session_id, position)
          )''');
          db.execute('''CREATE TABLE training_sets (
            id TEXT PRIMARY KEY NOT NULL,
            session_exercise_id TEXT NOT NULL REFERENCES session_exercises(id) ON DELETE CASCADE,
            position INTEGER NOT NULL CHECK(position >= 0),
            load_kg REAL CHECK(load_kg IS NULL OR load_kg >= 0),
            repetitions INTEGER CHECK(repetitions IS NULL OR repetitions >= 0),
            duration_seconds INTEGER CHECK(duration_seconds IS NULL OR duration_seconds >= 0),
            distance_meters REAL CHECK(distance_meters IS NULL OR distance_meters >= 0),
            completed INTEGER NOT NULL DEFAULT 0 CHECK(completed IN (0,1)),
            UNIQUE(session_exercise_id, position)
          )''');
          db.execute(
            'CREATE INDEX workout_history ON workout_sessions(status, started_at_utc DESC)',
          );
          db.execute('PRAGMA user_version = 3');
          db.execute('COMMIT');
        } catch (_) {
          db.execute('ROLLBACK');
          rethrow;
        }
      }
      if (version < 4) {
        db.execute('BEGIN IMMEDIATE');
        try {
          db.execute('''CREATE TABLE programs (
            id TEXT PRIMARY KEY NOT NULL,
            name TEXT NOT NULL CHECK(length(trim(name)) > 0),
            schedule_kind TEXT NOT NULL CHECK(schedule_kind IN ('weekly','rotating','flexible')),
            cycle_position INTEGER NOT NULL DEFAULT 0 CHECK(cycle_position >= 0),
            archived INTEGER NOT NULL DEFAULT 0 CHECK(archived IN (0,1))
          )''');
          db.execute('''CREATE TABLE workout_templates (
            id TEXT PRIMARY KEY NOT NULL,
            program_id TEXT NOT NULL REFERENCES programs(id),
            name TEXT NOT NULL CHECK(length(trim(name)) > 0),
            position INTEGER NOT NULL CHECK(position >= 0),
            note TEXT NOT NULL DEFAULT '',
            archived INTEGER NOT NULL DEFAULT 0 CHECK(archived IN (0,1)),
            UNIQUE(program_id, position)
          )''');
          db.execute('''CREATE TABLE template_exercises (
            id TEXT PRIMARY KEY NOT NULL,
            template_id TEXT NOT NULL REFERENCES workout_templates(id),
            exercise_id TEXT NOT NULL REFERENCES exercises(id),
            position INTEGER NOT NULL CHECK(position >= 0),
            target_sets INTEGER NOT NULL CHECK(target_sets BETWEEN 1 AND 20),
            UNIQUE(template_id, position)
          )''');
          db.execute('''CREATE TABLE schedule_slots (
            id TEXT PRIMARY KEY NOT NULL,
            program_id TEXT NOT NULL REFERENCES programs(id),
            position INTEGER NOT NULL CHECK(position >= 0),
            weekday INTEGER CHECK(weekday IS NULL OR weekday BETWEEN 1 AND 7),
            template_id TEXT REFERENCES workout_templates(id),
            UNIQUE(program_id, position), UNIQUE(program_id, weekday)
          )''');
          db.execute(
            'ALTER TABLE workout_sessions ADD COLUMN template_id TEXT REFERENCES workout_templates(id)',
          );
          db.execute(
            'ALTER TABLE workout_sessions ADD COLUMN template_name_snapshot TEXT',
          );
          db.execute(
            'ALTER TABLE workout_sessions ADD COLUMN program_id TEXT REFERENCES programs(id)',
          );
          db.execute(
            'ALTER TABLE workout_sessions ADD COLUMN program_name_snapshot TEXT',
          );
          db.execute('PRAGMA user_version = 4');
          db.execute('COMMIT');
        } catch (_) {
          db.execute('ROLLBACK');
          rethrow;
        }
      }
      if (version < 5) {
        db.execute('BEGIN IMMEDIATE');
        try {
          db.execute(
            'ALTER TABLE template_exercises ADD COLUMN target_reps_min INTEGER CHECK(target_reps_min IS NULL OR target_reps_min BETWEEN 1 AND 999)',
          );
          db.execute(
            'ALTER TABLE template_exercises ADD COLUMN target_reps_max INTEGER CHECK((target_reps_min IS NULL AND target_reps_max IS NULL) OR (target_reps_min IS NOT NULL AND target_reps_max IS NOT NULL AND target_reps_max BETWEEN target_reps_min AND 999))',
          );
          db.execute(
            "ALTER TABLE exercises ADD COLUMN muscle TEXT NOT NULL DEFAULT ''",
          );
          db.execute(
            'ALTER TABLE exercises ADD COLUMN favorite INTEGER NOT NULL DEFAULT 0 CHECK(favorite IN (0,1))',
          );
          db.execute('''CREATE TABLE food_entries (
            id TEXT PRIMARY KEY NOT NULL,
            day TEXT NOT NULL, meal TEXT NOT NULL CHECK(meal IN ('Breakfast','Lunch','Dinner','Snack','Pre-workout','Post-workout')),
            name TEXT NOT NULL CHECK(length(trim(name)) > 0),
            kcal REAL NOT NULL CHECK(kcal BETWEEN 0 AND 100000),
            protein REAL NOT NULL CHECK(protein BETWEEN 0 AND 10000),
            carbs REAL NOT NULL CHECK(carbs BETWEEN 0 AND 10000),
            fat REAL NOT NULL CHECK(fat BETWEEN 0 AND 10000)
          )''');
          db.execute('CREATE INDEX food_entries_day ON food_entries(day)');
          db.execute(
            'ALTER TABLE session_exercises ADD COLUMN target_reps_min INTEGER CHECK(target_reps_min IS NULL OR target_reps_min BETWEEN 1 AND 999)',
          );
          db.execute(
            'ALTER TABLE session_exercises ADD COLUMN target_reps_max INTEGER CHECK((target_reps_min IS NULL AND target_reps_max IS NULL) OR (target_reps_min IS NOT NULL AND target_reps_max IS NOT NULL AND target_reps_max BETWEEN target_reps_min AND 999))',
          );
          db.execute(
            "ALTER TABLE training_sets ADD COLUMN set_type TEXT NOT NULL DEFAULT 'working' CHECK(set_type IN ('working','warmup','top','backoff','drop','restPause','cluster'))",
          );
          db.execute(
            'ALTER TABLE training_sets ADD COLUMN rir INTEGER CHECK(rir IS NULL OR rir BETWEEN 0 AND 10)',
          );
          db.execute(
            'ALTER TABLE training_sets ADD COLUMN rpe REAL CHECK(rpe IS NULL OR rpe BETWEEN 1 AND 10)',
          );
          db.execute(
            'ALTER TABLE training_sets ADD COLUMN failure INTEGER NOT NULL DEFAULT 0 CHECK(failure IN (0,1) AND (failure=0 OR rir IS NULL OR rir=0))',
          );
          db.execute(
            "ALTER TABLE training_sets ADD COLUMN technique TEXT NOT NULL DEFAULT ''",
          );
          db.execute(
            "ALTER TABLE training_sets ADD COLUMN set_note TEXT NOT NULL DEFAULT ''",
          );
          db.execute('''CREATE TABLE daily_metrics (
            day TEXT PRIMARY KEY NOT NULL,
            weight REAL CHECK(weight IS NULL OR weight BETWEEN 1 AND 500),
            body_fat REAL CHECK(body_fat IS NULL OR body_fat BETWEEN 0 AND 100),
            waist REAL CHECK(waist IS NULL OR waist BETWEEN 1 AND 500),
            sleep REAL CHECK(sleep IS NULL OR sleep BETWEEN 0 AND 24),
            sleep_quality INTEGER CHECK(sleep_quality IS NULL OR sleep_quality BETWEEN 1 AND 5),
            energy INTEGER CHECK(energy IS NULL OR energy BETWEEN 1 AND 5),
            fatigue INTEGER CHECK(fatigue IS NULL OR fatigue BETWEEN 1 AND 5),
            stress INTEGER CHECK(stress IS NULL OR stress BETWEEN 1 AND 5),
            soreness INTEGER CHECK(soreness IS NULL OR soreness BETWEEN 1 AND 5),
            heart_rate INTEGER CHECK(heart_rate IS NULL OR heart_rate BETWEEN 1 AND 300),
            hrv REAL CHECK(hrv IS NULL OR hrv BETWEEN 0 AND 1000),
            steps INTEGER CHECK(steps IS NULL OR steps BETWEEN 0 AND 1000000),
            water REAL CHECK(water IS NULL OR water BETWEEN 0 AND 100),
            note TEXT NOT NULL DEFAULT ''
          )''');
          db.execute('PRAGMA user_version = 5');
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

  void setPreferences(Map<String, String> values) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      for (final entry in values.entries) {
        setPreference(entry.key, entry.value);
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void close() => _db.close();
}
