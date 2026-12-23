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
    this.targetRepsMin,
    this.targetRepsMax,
  });
  final String id;
  final String exerciseId;
  final String name;
  final ExerciseMeasurement measurement;
  final String equipment;
  final int? targetRepsMin, targetRepsMax;
  String get targetLabel => targetRepsMin == null
      ? ''
      : targetRepsMin == targetRepsMax
      ? '$targetRepsMin'
      : '$targetRepsMin–$targetRepsMax';
}

enum TrainingSetType { working, warmup, top, backoff, drop, restPause, cluster }

class WorkoutSet {
  const WorkoutSet({
    required this.id,
    this.loadKg,
    this.repetitions,
    this.durationSeconds,
    this.distanceMeters,
    this.completed = false,
    this.type = TrainingSetType.working,
    this.rir,
    this.rpe,
    this.failure = false,
    this.technique = '',
    this.note = '',
  });
  final String id;
  final double? loadKg;
  final int? repetitions;
  final int? durationSeconds;
  final double? distanceMeters;
  final bool completed;
  final TrainingSetType type;
  final int? rir;
  final double? rpe;
  final bool failure;
  final String technique, note;
  WorkoutSet withCompletion(bool value) => WorkoutSet(
    id: id,
    loadKg: loadKg,
    repetitions: repetitions,
    durationSeconds: durationSeconds,
    distanceMeters: distanceMeters,
    completed: value,
    type: type,
    rir: rir,
    rpe: rpe,
    failure: failure,
    technique: technique,
    note: note,
  );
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
      db.execute(
        'INSERT INTO session_exercises(id,session_id,exercise_id,position,name_snapshot,measurement_snapshot,equipment_snapshot) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [
          id,
          sessionId,
          exerciseId,
          position,
          row['name'],
          row['measurement'],
          row['equipment'],
        ],
      );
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
          targetRepsMin: row['target_reps_min'] as int?,
          targetRepsMax: row['target_reps_max'] as int?,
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
          type: TrainingSetType.values.byName(row['set_type'] as String),
          rir: row['rir'] as int?,
          rpe: (row['rpe'] as num?)?.toDouble(),
          failure: row['failure'] == 1,
          technique: row['technique'] as String,
          note: row['set_note'] as String,
        ),
      )
      .toList(growable: false);

  /// The same exercise, measurement mode and set position from a finished workout.
  WorkoutSet? previousComparable(
    String exerciseId,
    ExerciseMeasurement mode,
    int position, {
    bool warmup = false,
  }) {
    if (position < 0) throw ArgumentError('Set position must be nonnegative');
    final rows = database._db
        .select(
          '''SELECT ts.*, s.started_at_utc, s.id AS workout_id,
        se.position AS exercise_position FROM training_sets ts
      JOIN session_exercises se ON se.id = ts.session_exercise_id
      JOIN workout_sessions s ON s.id = se.session_id
      WHERE s.status = 'finished' AND se.exercise_id = ? AND se.measurement_snapshot = ?
        AND ts.completed = 1 AND (ts.set_type='warmup')=?
        AND (SELECT COUNT(*) FROM training_sets prior WHERE prior.session_exercise_id=ts.session_exercise_id AND prior.position<ts.position AND (prior.set_type='warmup')=?) = ?''',
          [exerciseId, mode.name, warmup ? 1 : 0, warmup ? 1 : 0, position],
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
      type: TrainingSetType.values.byName(row['set_type'] as String),
      rir: row['rir'] as int?,
      rpe: (row['rpe'] as num?)?.toDouble(),
      failure: row['failure'] == 1,
      technique: row['technique'] as String,
      note: row['set_note'] as String,
    );
  }

  /// Recent exercises from finished workouts, ordered by last usage.
  Set<String> recentExerciseIds({int limit = 60}) => database._db
      .select(
        "SELECT se.exercise_id, MAX(ws.started_at_utc) AS latest FROM session_exercises se JOIN workout_sessions ws ON ws.id=se.session_id WHERE ws.status='finished' GROUP BY se.exercise_id ORDER BY latest DESC LIMIT ?",
        [limit],
      )
      .map((r) => r['exercise_id'] as String)
      .toSet();

  /// Inserts generated, pending warm-ups before all work sets in one transaction.
  /// Rejects duplicates and changes after training of this exercise has begun.
  void insertWarmups(String exerciseId, List<WorkoutSet> warmups) {
    if (warmups.isEmpty ||
        warmups.length > 8 ||
        warmups.map((s) => s.id).toSet().length != warmups.length) {
      throw ArgumentError('Invalid warm-up batch');
    }
    for (final s in warmups) {
      _validateSet(s);
      if (s.type != TrainingSetType.warmup ||
          s.completed ||
          s.failure ||
          s.loadKg == null ||
          s.repetitions == null ||
          s.repetitions! < 1) {
        throw ArgumentError('Invalid warm-up');
      }
    }
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireActiveExercise(exerciseId);
      if (db.select(
        "SELECT 1 FROM session_exercises WHERE id=? AND measurement_snapshot='loadReps'",
        [exerciseId],
      ).isEmpty) {
        throw StateError('Load and reps exercise required');
      }
      final old = db.select(
        'SELECT id,position,completed,set_type FROM training_sets WHERE session_exercise_id=? ORDER BY position',
        [exerciseId],
      );
      if (old.isEmpty ||
          old.any((r) => r['completed'] == 1 || r['set_type'] == 'warmup')) {
        throw StateError('Warm-up already present or exercise started');
      }
      if (old.isNotEmpty) {
        final offset = (old.last['position'] as int) + warmups.length + 1;
        if (offset > 1000000000) throw StateError('Invalid position');
        db.execute(
          'UPDATE training_sets SET position=position+? WHERE session_exercise_id=?',
          [offset, exerciseId],
        );
        for (final (i, r) in old.indexed) {
          db.execute('UPDATE training_sets SET position=? WHERE id=?', [
            i + warmups.length,
            r['id'],
          ]);
        }
      }
      for (final (i, s) in warmups.indexed) {
        db.execute(
          "INSERT INTO training_sets(id,session_exercise_id,position,load_kg,repetitions,completed,set_type,set_note) VALUES(?,?,?,?,?,0,'warmup',?)",
          [s.id, exerciseId, i, s.loadKg, s.repetitions, s.note],
        );
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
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
      db.execute(
        'INSERT INTO training_sets(id,session_exercise_id,position,load_kg,repetitions,duration_seconds,distance_meters,completed,set_type,rir,rpe,failure,technique,set_note) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?)',
        [
          set.id,
          exerciseId,
          position,
          set.loadKg,
          set.repetitions,
          set.durationSeconds,
          set.distanceMeters,
          set.completed ? 1 : 0,
          set.type.name,
          set.rir,
          set.rpe,
          set.failure ? 1 : 0,
          set.technique,
          set.note,
        ],
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void updateSet(WorkoutSet set) => _writeSet(set, 'active');

  Future<SafetyBackupHandle> changeHistory(
    String sessionId, {
    required bool confirmed,
    Object? safetyDirectory,
    SafetyBackupStore? safetyStore,
    WorkoutSet? set,
    String? note,
    bool delete = false,
  }) async {
    if (!confirmed ||
        [set != null, note != null, delete].where((v) => v).length != 1) {
      throw ArgumentError('Confirm one history change');
    }
    final store =
        safetyStore ?? platform_db.safetyStoreFromDirectory(safetyDirectory);
    return _withSafetyCopy(database, store, DateTime.now(), (db) {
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
      'UPDATE training_sets SET load_kg=?, repetitions=?, duration_seconds=?, distance_meters=?, completed=?, set_type=?,rir=?,rpe=?,failure=?,technique=?,set_note=? WHERE id=? AND session_exercise_id IN (SELECT se.id FROM session_exercises se JOIN workout_sessions ws ON ws.id=se.session_id WHERE ws.status=? AND (? IS NULL OR ws.id=?))',
      [
        set.loadKg,
        set.repetitions,
        set.durationSeconds,
        set.distanceMeters,
        set.completed ? 1 : 0,
        set.type.name,
        set.rir,
        set.rpe,
        set.failure ? 1 : 0,
        set.technique,
        set.note,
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

  /// Swaps one exercise in the active workout for another, keeping its
  /// position, target reps and planned sets. Refused once any set is
  /// completed, so finished work is never re-attributed to a new exercise.
  void replaceExercise(
    String sessionId,
    String sessionExerciseId,
    String newExerciseId,
  ) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireActiveSession(sessionId);
      final exercise = db.select(
        'SELECT * FROM exercises WHERE id = ? AND archived = 0',
        [newExerciseId],
      );
      final completed =
          db.select(
                'SELECT COUNT(*) AS n FROM training_sets WHERE session_exercise_id = ? AND completed = 1',
                [sessionExerciseId],
              ).first['n']
              as int;
      if (exercise.isEmpty || completed > 0) {
        throw StateError('Exercise cannot be swapped');
      }
      final row = exercise.first;
      db.execute(
        '''UPDATE session_exercises
        SET exercise_id = ?, name_snapshot = ?, measurement_snapshot = ?,
            equipment_snapshot = ?
        WHERE id = ? AND session_id = ?''',
        [
          newExerciseId,
          row['name'],
          row['measurement'],
          row['equipment'],
          sessionExerciseId,
          sessionId,
        ],
      );
      if (db.updatedRows != 1) throw StateError('Exercise not found');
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
        (set.durationSeconds != null && set.durationSeconds! < 0) ||
        (set.rir != null &&
            (set.rir! < 0 || set.rir! > 10 || (set.failure && set.rir != 0))) ||
        (set.rpe != null &&
            (!set.rpe!.isFinite || set.rpe! < 1 || set.rpe! > 10))) {
      throw ArgumentError('Set values must be nonnegative and finite');
    }
  }

  void finish(String sessionId, DateTime at, {String? note}) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final rows = db.select(
        "SELECT started_at_utc,program_id,template_id FROM workout_sessions WHERE id=? AND status='active'",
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
      if (database.preference('auto_advance_rotation') != 'false' &&
          rows.first['program_id'] != null &&
          rows.first['template_id'] != null) {
        final programId = rows.first['program_id'];
        final templateId = rows.first['template_id'];
        final matches = db.select(
          "SELECT p.cycle_position,(SELECT COUNT(*) FROM schedule_slots WHERE program_id=p.id) AS count FROM programs p JOIN schedule_slots s ON s.program_id=p.id AND s.position=p.cycle_position WHERE p.id=? AND p.schedule_kind='rotating' AND p.archived=0 AND s.template_id=?",
          [programId, templateId],
        );
        final hasSets = db.select(
          'SELECT 1 FROM training_sets t JOIN session_exercises e ON e.id=t.session_exercise_id WHERE e.session_id=? AND t.completed=1 LIMIT 1',
          [sessionId],
        ).isNotEmpty;
        if (matches.isNotEmpty && hasSets) {
          final m = matches.first;
          db.execute('UPDATE programs SET cycle_position=? WHERE id=?', [
            ((m['cycle_position'] as int) + 1) % (m['count'] as int),
            programId,
          ]);
        }
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
}
