part of '../../../infrastructure/forge_database.dart';

class WorkoutSession {
  const WorkoutSession({
    required this.id,
    required this.startedAt,
    required this.finishedAt,
    required this.note,
  });
  final String id;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final String note;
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

  void updateSet(WorkoutSet set) {
    _validateSet(set);
    database._db.execute(
      'UPDATE training_sets SET load_kg=?, repetitions=?, duration_seconds=?, distance_meters=?, completed=? WHERE id=?',
      [
        set.loadKg,
        set.repetitions,
        set.durationSeconds,
        set.distanceMeters,
        set.completed ? 1 : 0,
        set.id,
      ],
    );
    if (database._db.updatedRows != 1) throw StateError('Set not found');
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
