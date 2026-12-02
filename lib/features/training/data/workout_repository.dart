part of '../../../infrastructure/forge_database.dart';

class WorkoutSession {
  const WorkoutSession({
    required this.id,
    required this.startedAt,
    required this.finishedAt,
    required this.note,
    this.templateId,
    this.templateName,
    this.programId,
    this.programName,
  });
  final String id;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final String note;
  final String? templateId;
  final String? templateName;
  final String? programId;
  final String? programName;
  bool get isFinished => finishedAt != null;
}

class WorkoutExercise {
  const WorkoutExercise({
    required this.id,
    required this.exerciseId,
    required this.name,
    required this.measurement,
    required this.equipment,
  });
  final String id;
  final String exerciseId;
  final String name;
  final ExerciseMeasurement measurement;
  final String equipment;
}

class WorkoutSet {
  const WorkoutSet({
    required this.id,
    this.loadKg,
    this.repetitions,
    this.durationSeconds,
    this.distanceMeters,
    this.completed = false,
  });
  final String id;
  final double? loadKg;
  final int? repetitions;
  final int? durationSeconds;
  final double? distanceMeters;
  final bool completed;
}

class WorkoutRepository {
  const WorkoutRepository(this.database);
  final ForgeDatabase database;

  ({int sessions, int sets, int minutes}) weekTotals(DateTime date) {
    final local = date.toLocal();
    final monday = DateTime(
      local.year,
      local.month,
      local.day - local.weekday + 1,
    );
    final next = DateTime(monday.year, monday.month, monday.day + 7);
    final row = database._db
        .select(
          """
      WITH sessions AS (
        SELECT *, CASE WHEN substr(started_at_utc,20,1)='.' THEN
          substr(started_at_utc,1,19) || ltrim(substr(started_at_utc,21),'0123456789')
          ELSE started_at_utc END AS whole_second FROM workout_sessions WHERE status='finished'
      ), week AS (
        SELECT id, started_at_utc, finished_at_utc FROM sessions
        WHERE unixepoch(whole_second)>=? AND unixepoch(whole_second)<?
      )
      SELECT COUNT(*) AS sessions, COALESCE(SUM(ROUND((julianday(finished_at_utc)-julianday(started_at_utc))*86400000)),0) AS ms,
        (SELECT COUNT(*) FROM week w JOIN session_exercises e ON e.session_id=w.id
        JOIN training_sets t ON t.session_exercise_id=e.id WHERE t.completed=1) AS sets FROM week
    """,
          [
            monday.millisecondsSinceEpoch ~/ 1000,
            next.millisecondsSinceEpoch ~/ 1000,
          ],
        )
        .single;
    return (
      sessions: row['sessions'] as int,
      sets: row['sets'] as int,
      minutes: (row['ms'] as num) ~/ 60000,
    );
  }

  WorkoutSession? latestFinished() {
    final rows = database._db.select("""
      SELECT * FROM workout_sessions WHERE status='finished'
      ORDER BY julianday(finished_at_utc) DESC, id LIMIT 1
    """);
    return rows.isEmpty ? null : _session(rows.first);
  }

  WorkoutSession? active() {
    final rows = database._db.select(
      "SELECT * FROM workout_sessions WHERE status = 'active'",
    );
    return rows.isEmpty ? null : _session(rows.first);
  }

  List<WorkoutSession> history() {
    final sessions = database._db
        .select("SELECT * FROM workout_sessions WHERE status = 'finished'")
        .map(_session)
        .toList();
    sessions.sort((a, b) {
      final byTime = b.startedAt.compareTo(a.startedAt);
      return byTime == 0 ? a.id.compareTo(b.id) : byTime;
    });
    return List.unmodifiable(sessions);
  }

  WorkoutSession _session(Row row) => WorkoutSession(
    id: row['id'] as String,
    startedAt: DateTime.parse(row['started_at_utc'] as String).toUtc(),
    finishedAt: row['finished_at_utc'] == null
        ? null
        : DateTime.parse(row['finished_at_utc'] as String).toUtc(),
    note: row['note'] as String,
    templateId: row['template_id'] as String?,
    templateName: row['template_name_snapshot'] as String?,
    programId: row['program_id'] as String?,
    programName: row['program_name_snapshot'] as String?,
  );

  void start(String id, DateTime at) {
    if (id.trim().isEmpty) throw ArgumentError('ID is required');
    database._db.execute(
      "INSERT INTO workout_sessions(id,status,started_at_utc) VALUES (?, 'active', ?)",
      [id, at.toUtc().toIso8601String()],
    );
  }

  void saveDraftNote(String sessionId, String note) {
    database._db.execute(
      "UPDATE workout_sessions SET note=? WHERE id=? AND status='active'",
      [note, sessionId],
    );
    if (database._db.updatedRows != 1) {
      throw StateError('Active workout not found');
    }
  }

  void discardActive(String sessionId) {
    database._db.execute(
      "DELETE FROM workout_sessions WHERE id=? AND status='active'",
      [sessionId],
    );
    if (database._db.updatedRows != 1) {
      throw StateError('Active workout not found');
    }
  }

  void addExercise(String sessionId, String id, String exerciseId) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final session = db.select(
        "SELECT id FROM workout_sessions WHERE id = ? AND status = 'active'",
        [sessionId],
      );
      final exercise = db.select(
        'SELECT * FROM exercises WHERE id = ? AND archived = 0',
        [exerciseId],
      );
      if (session.isEmpty || exercise.isEmpty || id.trim().isEmpty) {
        throw StateError('Active workout and available exercise required');
      }
      final position = db.select(
        'SELECT COALESCE(MAX(position), -1) + 1 AS next FROM session_exercises WHERE session_id = ?',
        [sessionId],
      ).first['next'];
      final row = exercise.first;
      db.execute('INSERT INTO session_exercises VALUES (?, ?, ?, ?, ?, ?, ?)', [
        id,
        sessionId,
        exerciseId,
        position,
        row['name'],
        row['measurement'],
        row['equipment'],
      ]);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  List<WorkoutExercise> exercises(String sessionId) => database._db
      .select(
        'SELECT * FROM session_exercises WHERE session_id = ? ORDER BY position',
        [sessionId],
      )
      .map(
        (row) => WorkoutExercise(
          id: row['id'] as String,
          exerciseId: row['exercise_id'] as String,
          name: row['name_snapshot'] as String,
          measurement: ExerciseMeasurement.values.byName(
            row['measurement_snapshot'] as String,
          ),
          equipment: row['equipment_snapshot'] as String,
        ),
      )
      .toList(growable: false);

  List<WorkoutSet> sets(String sessionExerciseId) => database._db
      .select(
        'SELECT * FROM training_sets WHERE session_exercise_id = ? ORDER BY position',
        [sessionExerciseId],
      )
      .map(
        (row) => WorkoutSet(
          id: row['id'] as String,
          loadKg: (row['load_kg'] as num?)?.toDouble(),
          repetitions: row['repetitions'] as int?,
          durationSeconds: row['duration_seconds'] as int?,
          distanceMeters: (row['distance_meters'] as num?)?.toDouble(),
          completed: row['completed'] == 1,
        ),
      )
      .toList(growable: false);

  /// The same exercise, measurement mode and set position from a finished workout.
  WorkoutSet? previousComparable(
    String exerciseId,
    ExerciseMeasurement mode,
    int position,
  ) {
    if (position < 0) throw ArgumentError('Set position must be nonnegative');
    final rows = database._db
        .select(
          '''SELECT ts.*, s.started_at_utc, s.id AS workout_id,
        se.position AS exercise_position FROM training_sets ts
      JOIN session_exercises se ON se.id = ts.session_exercise_id
      JOIN workout_sessions s ON s.id = se.session_id
      WHERE s.status = 'finished' AND se.exercise_id = ? AND se.measurement_snapshot = ?
        AND ts.position = ? AND ts.completed = 1''',
          [exerciseId, mode.name, position],
        )
        .toList();
    rows.sort((a, b) {
      final byDate = DateTime.parse(b['started_at_utc'] as String)
          .compareTo(DateTime.parse(a['started_at_utc'] as String));
      if (byDate != 0) return byDate;
      final byWorkout = (a['workout_id'] as String).compareTo(
        b['workout_id'] as String,
      );
      if (byWorkout != 0) return byWorkout;
      return (b['exercise_position'] as int).compareTo(
        a['exercise_position'] as int,
      );
    });
    if (rows.isEmpty) return null;
    final row = rows.first;
    return WorkoutSet(
      id: row['id'] as String,
      loadKg: (row['load_kg'] as num?)?.toDouble(),
      repetitions: row['repetitions'] as int?,
      durationSeconds: row['duration_seconds'] as int?,
      distanceMeters: (row['distance_meters'] as num?)?.toDouble(),
      completed: true,
    );
  }

  void addSet(String exerciseId, WorkoutSet set) {
    _validateSet(set);
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final exists = db.select(
        "SELECT se.id FROM session_exercises se JOIN workout_sessions s ON s.id=se.session_id WHERE se.id=? AND s.status='active'",
        [exerciseId],
      );
      if (exists.isEmpty) throw StateError('Active session exercise required');
      final position = db.select(
        'SELECT COALESCE(MAX(position), -1) + 1 AS next FROM training_sets WHERE session_exercise_id = ?',
        [exerciseId],
      ).first['next'];
      db.execute('INSERT INTO training_sets VALUES (?, ?, ?, ?, ?, ?, ?, ?)', [
        set.id,
        exerciseId,
        position,
        set.loadKg,
        set.repetitions,
        set.durationSeconds,
        set.distanceMeters,
        set.completed ? 1 : 0,
      ]);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void updateSet(WorkoutSet set) => _writeSet(set, 'active');

  Future<File> changeHistory(
    String sessionId, {
    required bool confirmed,
    required Directory safetyDirectory,
    WorkoutSet? set,
    String? note,
    bool delete = false,
  }) async {
    if (!confirmed ||
        [set != null, note != null, delete].where((v) => v).length != 1) {
      throw ArgumentError('Confirm one history change');
    }
    return _withSafetyCopy(database, safetyDirectory, DateTime.now(), (db) {
      if (set != null) {
        _writeSet(set, 'finished', sessionId: sessionId);
      } else {
        if (delete) {
          db.execute(
            "DELETE FROM workout_sessions WHERE id=? AND status='finished'",
            [sessionId],
          );
        } else {
          db.execute(
            "UPDATE workout_sessions SET note=? WHERE id=? AND status='finished'",
            [note, sessionId],
          );
        }
        if (db.updatedRows != 1) throw StateError('Finished session not found');
      }
    });
  }

  void _writeSet(WorkoutSet set, String status, {String? sessionId}) {
    _validateSet(set);
    database._db.execute(
      'UPDATE training_sets SET load_kg=?, repetitions=?, duration_seconds=?, distance_meters=?, completed=? WHERE id=? AND session_exercise_id IN (SELECT se.id FROM session_exercises se JOIN workout_sessions ws ON ws.id=se.session_id WHERE ws.status=? AND (? IS NULL OR ws.id=?))',
      [
        set.loadKg,
        set.repetitions,
        set.durationSeconds,
        set.distanceMeters,
        set.completed ? 1 : 0,
        set.id,
        status,
        sessionId,
        sessionId,
      ],
    );
    if (database._db.updatedRows != 1) throw StateError('Set not found');
  }

  void removeExercise(String sessionId, String exerciseId) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireActiveSession(sessionId);
      db.execute('DELETE FROM session_exercises WHERE id=? AND session_id=?', [
        exerciseId,
        sessionId,
      ]);
      if (db.updatedRows != 1) throw StateError('Exercise not found');
      _reorder('session_exercises', 'session_id', sessionId);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void moveExercise(String sessionId, String exerciseId, int destination) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireActiveSession(sessionId);
      _reorder(
        'session_exercises',
        'session_id',
        sessionId,
        movingId: exerciseId,
        destination: destination,
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void removeSet(String sessionExerciseId, String setId) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireActiveExercise(sessionExerciseId);
      db.execute(
        'DELETE FROM training_sets WHERE id=? AND session_exercise_id=?',
        [setId, sessionExerciseId],
      );
      if (db.updatedRows != 1) throw StateError('Set not found');
      _reorder('training_sets', 'session_exercise_id', sessionExerciseId);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void moveSet(String sessionExerciseId, String setId, int destination) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireActiveExercise(sessionExerciseId);
      _reorder(
        'training_sets',
        'session_exercise_id',
        sessionExerciseId,
        movingId: setId,
        destination: destination,
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void _requireActiveSession(String id) {
    if (database._db.select(
      "SELECT id FROM workout_sessions WHERE id=? AND status='active'",
      [id],
    ).isEmpty) {
      throw StateError('Active workout required');
    }
  }

  void _requireActiveExercise(String id) {
    if (database._db.select(
      "SELECT se.id FROM session_exercises se JOIN workout_sessions s ON s.id=se.session_id WHERE se.id=? AND s.status='active'",
      [id],
    ).isEmpty) {
      throw StateError('Active session exercise required');
    }
  }

  // All rows are shifted above the current maximum before assigning contiguous
  // positions; this avoids transient uniqueness collisions during a reorder.
  void _reorder(
    String table,
    String parentColumn,
    String parentId, {
    String? movingId,
    int? destination,
  }) {
    final db = database._db;
    final rows = db.select(
      'SELECT id, position FROM $table WHERE $parentColumn=? ORDER BY position',
      [parentId],
    );
    final ids = rows.map((row) => row['id'] as String).toList();
    if (movingId != null) {
      final old = ids.indexOf(movingId);
      if (old < 0 ||
          destination == null ||
          destination < 0 ||
          destination >= ids.length) {
        throw ArgumentError('Invalid reorder destination');
      }
      ids.insert(destination, ids.removeAt(old));
    }
    if (rows.isEmpty) return;
    final maxPosition = rows.last['position'] as int;
    if (maxPosition > 1000000000) throw StateError('Invalid item position');
    db.execute('UPDATE $table SET position=position+? WHERE $parentColumn=?', [
      maxPosition + 1,
      parentId,
    ]);
    for (final (index, id) in ids.indexed) {
      db.execute(
        'UPDATE $table SET position=? WHERE id=? AND $parentColumn=?',
        [index, id, parentId],
      );
    }
  }

  void _validateSet(WorkoutSet set) {
    if (set.id.trim().isEmpty ||
        (set.loadKg != null && (!set.loadKg!.isFinite || set.loadKg! < 0)) ||
        (set.distanceMeters != null &&
            (!set.distanceMeters!.isFinite || set.distanceMeters! < 0)) ||
        (set.repetitions != null && set.repetitions! < 0) ||
        (set.durationSeconds != null && set.durationSeconds! < 0)) {
      throw ArgumentError('Set values must be nonnegative and finite');
    }
  }

  void finish(String sessionId, DateTime at, {String? note}) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final rows = db.select(
        "SELECT started_at_utc FROM workout_sessions WHERE id=? AND status='active'",
        [sessionId],
      );
      if (rows.isEmpty ||
          at.toUtc().isBefore(
            DateTime.parse(rows.first['started_at_utc'] as String),
          )) {
        throw StateError(
          'Active workout not found or finish time precedes start',
        );
      }
      db.execute(
        "UPDATE workout_sessions SET status='finished', finished_at_utc=?, note=COALESCE(?, note) WHERE id=? AND status='active'",
        [at.toUtc().toIso8601String(), note, sessionId],
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
}
