part of '../../../infrastructure/forge_database.dart';

enum ProgramSchedule { weekly, rotating, flexible }

class TrainingProgram {
  const TrainingProgram({
    required this.id,
    required this.name,
    required this.schedule,
    required this.cyclePosition,
    required this.archived,
  });
  final String id;
  final String name;
  final ProgramSchedule schedule;
  final int cyclePosition;
  final bool archived;
}

class WorkoutTemplate {
  const WorkoutTemplate({
    required this.id,
    required this.programId,
    required this.name,
    required this.note,
    required this.archived,
  });
  final String id;
  final String programId;
  final String name;
  final String note;
  final bool archived;
}

class TemplateExercise {
  const TemplateExercise({
    required this.id,
    required this.exerciseId,
    required this.name,
    required this.targetSets,
    this.targetRepsMin,
    this.targetRepsMax,
    required this.archived,
  });
  final String id;
  final String exerciseId;
  final String name;
  final int targetSets;
  final int? targetRepsMin, targetRepsMax;
  String get repsLabel => targetRepsMin == null
      ? '—'
      : targetRepsMin == targetRepsMax
      ? '$targetRepsMin'
      : '$targetRepsMin–$targetRepsMax';
  final bool archived;
}

class ScheduleSlot {
  const ScheduleSlot({
    required this.id,
    required this.position,
    required this.weekday,
    required this.templateId,
  });
  final String id;
  final int position;
  final int? weekday;
  final String? templateId;
  bool get isRest => templateId == null;
}

class ProgramRepository {
  const ProgramRepository(this.database);
  final ForgeDatabase database;

  List<TrainingProgram> programs({bool includeArchived = false}) => database._db
      .select(
        "SELECT * FROM programs ${includeArchived ? '' : 'WHERE archived=0'} ORDER BY name COLLATE NOCASE, id",
      )
      .map(
        (r) => TrainingProgram(
          id: r['id'] as String,
          name: r['name'] as String,
          schedule: ProgramSchedule.values.byName(r['schedule_kind'] as String),
          cyclePosition: r['cycle_position'] as int,
          archived: r['archived'] == 1,
        ),
      )
      .toList(growable: false);

  void createProgram(String id, String name, ProgramSchedule schedule) {
    if (id.trim().isEmpty || name.trim().isEmpty) {
      throw ArgumentError('Program ID and name required');
    }
    database._db.execute(
      'INSERT INTO programs(id,name,schedule_kind) VALUES(?,?,?)',
      [id, name.trim(), schedule.name],
    );
  }

  void renameProgram(String id, String name) {
    if (name.trim().isEmpty) throw ArgumentError('Name required');
    database._db.execute(
      'UPDATE programs SET name=? WHERE id=? AND archived=0',
      [name.trim(), id],
    );
    if (database._db.updatedRows != 1) throw StateError('Program not found');
  }

  /// Soft deletion preserves template/session foreign keys and training history.
  void archiveProgram(String id) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute('UPDATE programs SET archived=1 WHERE id=? AND archived=0', [
        id,
      ]);
      if (db.updatedRows != 1) throw StateError('Program not found');
      db.execute(
        "DELETE FROM preferences WHERE key='selected_training_program' AND value=?",
        [id],
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void restoreProgram(String id) {
    final db = database._db;
    db.execute('UPDATE programs SET archived=0 WHERE id=? AND archived=1', [
      id,
    ]);
    if (db.updatedRows != 1) throw StateError('Archived program not found');
  }

  void duplicateProgram(String sourceId, String newId, String name) {
    if (newId.trim().isEmpty || name.trim().isEmpty) {
      throw ArgumentError('Program ID and name required');
    }
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final source = db.select(
        'SELECT * FROM programs WHERE id=? AND archived=0',
        [sourceId],
      );
      if (source.isEmpty) throw StateError('Program not found');
      db.execute('INSERT INTO programs(id,name,schedule_kind) VALUES(?,?,?)', [
        newId,
        name.trim(),
        source.first['schedule_kind'],
      ]);
      const uuid = Uuid();
      final mapping = <String, String>{};
      final templates = db.select(
        'SELECT * FROM workout_templates WHERE program_id=? ORDER BY position',
        [sourceId],
      );
      for (final row in templates) {
        final oldId = row['id'] as String;
        final newTemplateId = uuid.v4();
        mapping[oldId] = newTemplateId;
        db.execute(
          'INSERT INTO workout_templates(id,program_id,name,position,note,archived) VALUES(?,?,?,?,?,?)',
          [
            newTemplateId,
            newId,
            row['name'],
            row['position'],
            row['note'],
            row['archived'],
          ],
        );
        final items = db.select(
          'SELECT * FROM template_exercises WHERE template_id=? ORDER BY position',
          [oldId],
        );
        for (final item in items) {
          db.execute(
            'INSERT INTO template_exercises(id,template_id,exercise_id,position,target_sets,target_reps_min,target_reps_max) VALUES(?,?,?,?,?,?,?)',
            [
              uuid.v4(),
              newTemplateId,
              item['exercise_id'],
              item['position'],
              item['target_sets'],
              item['target_reps_min'],
              item['target_reps_max'],
            ],
          );
        }
      }
      for (final row in db.select(
        'SELECT * FROM schedule_slots WHERE program_id=? ORDER BY position',
        [sourceId],
      )) {
        final original = row['template_id'] as String?;
        if (original != null && !mapping.containsKey(original)) {
          throw StateError('Invalid schedule template');
        }
        db.execute(
          'INSERT INTO schedule_slots(id,program_id,position,weekday,template_id) VALUES(?,?,?,?,?)',
          [
            uuid.v4(),
            newId,
            row['position'],
            row['weekday'],
            original == null ? null : mapping[original],
          ],
        );
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  List<WorkoutTemplate> templates(
    String programId, {
    bool includeArchived = false,
  }) => database._db
      .select(
        'SELECT * FROM workout_templates WHERE program_id=? ${includeArchived ? '' : 'AND archived=0'} ORDER BY position',
        [programId],
      )
      .map(
        (r) => WorkoutTemplate(
          id: r['id'] as String,
          programId: r['program_id'] as String,
          name: r['name'] as String,
          note: r['note'] as String,
          archived: r['archived'] == 1,
        ),
      )
      .toList(growable: false);

  void createTemplate(
    String id,
    String programId,
    String name, {
    String note = '',
  }) {
    if (id.trim().isEmpty || name.trim().isEmpty) {
      throw ArgumentError('Template ID and name required');
    }
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      if (db.select('SELECT id FROM programs WHERE id=? AND archived=0', [
        programId,
      ]).isEmpty) {
        throw StateError('Program not found');
      }
      final position = db.select(
        'SELECT COALESCE(MAX(position),-1)+1 AS next FROM workout_templates WHERE program_id=?',
        [programId],
      ).first['next'];
      db.execute(
        'INSERT INTO workout_templates(id,program_id,name,position,note) VALUES(?,?,?,?,?)',
        [id, programId, name.trim(), position, note],
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void editTemplate(String id, String name, String note) {
    if (name.trim().isEmpty) throw ArgumentError('Template name required');
    final db = database._db;
    db.execute(
      '''UPDATE workout_templates SET name=?, note=? WHERE id=? AND archived=0
      AND EXISTS(SELECT 1 FROM programs WHERE programs.id=workout_templates.program_id AND programs.archived=0)''',
      [name.trim(), note, id],
    );
    if (db.updatedRows != 1) throw StateError('Template unavailable');
  }

  /// Remove a day from the active program without losing workout snapshots.
  /// Its schedule assignments are removed; restoring it leaves it unscheduled.
  void archiveTemplate(String programId, String templateId) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final programs = db.select(
        'SELECT schedule_kind,cycle_position FROM programs WHERE id=? AND archived=0',
        [programId],
      );
      if (programs.isEmpty) throw StateError('Program unavailable');
      final program = programs.single;
      db.execute(
        'UPDATE workout_templates SET archived=1 WHERE id=? AND program_id=? AND archived=0',
        [templateId, programId],
      );
      if (db.updatedRows != 1) throw StateError('Template unavailable');
      if (program['schedule_kind'] == 'rotating') {
        final before = db.select(
          'SELECT id,template_id FROM schedule_slots WHERE program_id=? ORDER BY position',
          [programId],
        );
        final current = program['cycle_position'] as int;
        String? nextId;
        if (before.isNotEmpty) {
          for (var offset = 0; offset < before.length; offset++) {
            final slot = before[(current + offset) % before.length];
            if (slot['template_id'] != templateId) {
              nextId = slot['id'] as String;
              break;
            }
          }
        }
        db.execute(
          'DELETE FROM schedule_slots WHERE program_id=? AND template_id=?',
          [programId, templateId],
        );
        WorkoutRepository(database)
            ._reorder('schedule_slots', 'program_id', programId);
        final after = db.select(
          'SELECT id FROM schedule_slots WHERE program_id=? ORDER BY position',
          [programId],
        );
        final next = nextId == null
            ? 0
            : after.indexWhere((r) => r['id'] == nextId);
        if (next < 0) throw StateError('Rotation cursor unavailable');
        db.execute('UPDATE programs SET cycle_position=? WHERE id=?', [
          next,
          programId,
        ]);
      } else {
        db.execute(
          'DELETE FROM schedule_slots WHERE program_id=? AND template_id=?',
          [programId, templateId],
        );
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void restoreTemplate(String programId, String templateId) {
    final db = database._db;
    db.execute(
      '''UPDATE workout_templates SET archived=0 WHERE id=? AND program_id=? AND archived=1
      AND EXISTS(SELECT 1 FROM programs WHERE id=workout_templates.program_id AND archived=0)''',
      [templateId, programId],
    );
    if (db.updatedRows != 1) throw StateError('Archived template unavailable');
  }

  void moveTemplate(String programId, String templateId, int destination) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      if (db.select('SELECT id FROM programs WHERE id=? AND archived=0', [
        programId,
      ]).isEmpty) {
        throw StateError('Program unavailable');
      }
      WorkoutRepository(database)._reorder(
        'workout_templates',
        'program_id',
        programId,
        movingId: templateId,
        destination: destination,
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  List<TemplateExercise> templateExercises(String templateId) => database._db
      .select(
        '''SELECT te.*, e.name, e.archived FROM template_exercises te JOIN exercises e ON e.id=te.exercise_id
       WHERE te.template_id=? ORDER BY te.position''',
        [templateId],
      )
      .map(
        (r) => TemplateExercise(
          id: r['id'] as String,
          exerciseId: r['exercise_id'] as String,
          name: r['name'] as String,
          targetSets: r['target_sets'] as int,
          targetRepsMin: r['target_reps_min'] as int?,
          targetRepsMax: r['target_reps_max'] as int?,
          archived: r['archived'] == 1,
        ),
      )
      .toList(growable: false);

  void addExercise(
    String id,
    String templateId,
    String exerciseId,
    int targetSets, {
    int? minReps,
    int? maxReps,
  }) {
    _checkRange(minReps, maxReps);
    if (id.trim().isEmpty || targetSets < 1 || targetSets > 20) {
      throw ArgumentError('Invalid target sets');
    }
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      if (db
              .select(
                '''SELECT t.id FROM workout_templates t JOIN programs p ON p.id=t.program_id
          WHERE t.id=? AND t.archived=0 AND p.archived=0''',
                [templateId],
              )
              .isEmpty ||
          db.select('SELECT id FROM exercises WHERE id=? AND archived=0', [
            exerciseId,
          ]).isEmpty) {
        throw StateError('Template or exercise unavailable');
      }
      final position = db.select(
        'SELECT COALESCE(MAX(position),-1)+1 AS next FROM template_exercises WHERE template_id=?',
        [templateId],
      ).first['next'];
      db.execute(
        'INSERT INTO template_exercises(id,template_id,exercise_id,position,target_sets,target_reps_min,target_reps_max) VALUES(?,?,?,?,?,?,?)',
        [id, templateId, exerciseId, position, targetSets, minReps, maxReps],
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Append the selected exercises atomically, keeping the selection order.
  void addExercisesBatch(
    String templateId,
    List<Exercise> exercises, {
    int targetSets = 3,
    int? minReps,
    int? maxReps,
  }) {
    _checkRange(minReps, maxReps);
    if (exercises.isEmpty ||
        targetSets < 1 ||
        targetSets > 20 ||
        exercises.map((e) => e.id).toSet().length != exercises.length) {
      throw ArgumentError('Invalid exercise selection');
    }
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireEditableTemplate(templateId);
      var position =
          db.select(
                'SELECT COALESCE(MAX(position),-1)+1 AS next FROM template_exercises WHERE template_id=?',
                [templateId],
              ).single['next']
              as int;
      for (final e in exercises) {
        if (db.select('SELECT id FROM exercises WHERE id=? AND archived=0', [
          e.id,
        ]).isEmpty) {
          throw StateError('Exercise unavailable');
        }
        db.execute(
          'INSERT INTO template_exercises(id,template_id,exercise_id,position,target_sets,target_reps_min,target_reps_max) VALUES(?,?,?,?,?,?,?)',
          [
            const Uuid().v4(),
            templateId,
            e.id,
            position++,
            targetSets,
            minReps,
            maxReps,
          ],
        );
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void _checkRange(int? min, int? max) {
    if ((min == null) != (max == null) ||
        (min != null && max != null && (min < 1 || max < min || max > 999))) {
      throw ArgumentError('Invalid rep range');
    }
  }

  void updateTargets(
    String templateId,
    String itemId,
    int targetSets,
    int? minReps,
    int? maxReps,
  ) {
    _checkRange(minReps, maxReps);
    if (targetSets < 1 || targetSets > 20) {
      throw ArgumentError('Invalid target sets');
    }
    final db = database._db;
    db.execute(
      '''UPDATE template_exercises SET target_sets=?,target_reps_min=?,target_reps_max=? WHERE id=? AND template_id=?
      AND EXISTS(SELECT 1 FROM workout_templates t JOIN programs p ON p.id=t.program_id WHERE t.id=template_exercises.template_id AND t.archived=0 AND p.archived=0)''',
      [targetSets, minReps, maxReps, itemId, templateId],
    );
    if (db.updatedRows != 1) throw StateError('Template exercise unavailable');
  }

  void updateTargetSets(String templateId, String itemId, int targetSets) {
    if (targetSets < 1 || targetSets > 20) {
      throw ArgumentError('Invalid target sets');
    }
    final db = database._db;
    db.execute(
      '''UPDATE template_exercises SET target_sets=? WHERE id=? AND template_id=?
      AND EXISTS(SELECT 1 FROM workout_templates t JOIN programs p ON p.id=t.program_id
        WHERE t.id=template_exercises.template_id AND t.archived=0 AND p.archived=0)''',
      [targetSets, itemId, templateId],
    );
    if (db.updatedRows != 1) throw StateError('Template exercise unavailable');
  }

  void restoreExercise(String templateId, TemplateExercise item, int index) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireEditableTemplate(templateId);
      final count = templateExercises(templateId).length;
      db.execute(
        'INSERT INTO template_exercises(id,template_id,exercise_id,position,target_sets,target_reps_min,target_reps_max) VALUES(?,?,?,?,?,?,?)',
        [
          item.id,
          templateId,
          item.exerciseId,
          count,
          item.targetSets,
          item.targetRepsMin,
          item.targetRepsMax,
        ],
      );
      WorkoutRepository(database)._reorder(
        'template_exercises',
        'template_id',
        templateId,
        movingId: item.id,
        destination: index.clamp(0, count),
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void removeTemplateExercise(String templateId, String itemId) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireEditableTemplate(templateId);
      db.execute(
        'DELETE FROM template_exercises WHERE id=? AND template_id=?',
        [itemId, templateId],
      );
      if (db.updatedRows != 1) throw StateError('Template exercise not found');
      WorkoutRepository(database)
          ._reorder('template_exercises', 'template_id', templateId);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void moveTemplateExercise(String templateId, String itemId, int destination) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireEditableTemplate(templateId);
      WorkoutRepository(database)._reorder(
        'template_exercises',
        'template_id',
        templateId,
        movingId: itemId,
        destination: destination,
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Copy one template exercise directly below the original, same targets.
  void duplicateTemplateExercise(
    String templateId,
    String itemId,
    String newId,
  ) {
    if (newId.trim().isEmpty) throw ArgumentError('Exercise copy ID required');
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireEditableTemplate(templateId);
      final rows = db.select(
        'SELECT * FROM template_exercises WHERE id=? AND template_id=?',
        [itemId, templateId],
      );
      if (rows.isEmpty) throw StateError('Template exercise not found');
      final source = rows.first;
      db.execute(
        'UPDATE template_exercises SET position=position+1 WHERE template_id=? AND position>?',
        [templateId, source['position']],
      );
      db.execute(
        'INSERT INTO template_exercises(id,template_id,exercise_id,position,target_sets,target_reps_min,target_reps_max) VALUES(?,?,?,?,?,?,?)',
        [
          newId,
          templateId,
          source['exercise_id'],
          (source['position'] as int) + 1,
          source['target_sets'],
          source['target_reps_min'],
          source['target_reps_max'],
        ],
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Copy a training day (with its exercises) below the original.
  /// Schedule assignments are not copied; the copy starts unscheduled.
  void duplicateTemplate(
    String programId,
    String templateId,
    String newId,
    String name,
  ) {
    if (newId.trim().isEmpty || name.trim().isEmpty) {
      throw ArgumentError('Template ID and name required');
    }
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final rows = db.select(
        '''SELECT t.* FROM workout_templates t JOIN programs p ON p.id=t.program_id
        WHERE t.id=? AND t.program_id=? AND t.archived=0 AND p.archived=0''',
        [templateId, programId],
      );
      if (rows.isEmpty) throw StateError('Template unavailable');
      final source = rows.first;
      db.execute(
        'UPDATE workout_templates SET position=position+1 WHERE program_id=? AND position>?',
        [programId, source['position']],
      );
      db.execute(
        'INSERT INTO workout_templates(id,program_id,name,position,note) VALUES(?,?,?,?,?)',
        [
          newId,
          programId,
          name.trim(),
          (source['position'] as int) + 1,
          source['note'],
        ],
      );
      for (final item in db.select(
        'SELECT * FROM template_exercises WHERE template_id=? ORDER BY position',
        [templateId],
      )) {
        db.execute(
          'INSERT INTO template_exercises(id,template_id,exercise_id,position,target_sets,target_reps_min,target_reps_max) VALUES(?,?,?,?,?,?,?)',
          [
            const Uuid().v4(),
            newId,
            item['exercise_id'],
            item['position'],
            item['target_sets'],
            item['target_reps_min'],
            item['target_reps_max'],
          ],
        );
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// Add [delta] sets to every exercise in a day, clamped to 1–20 each.
  void adjustAllTargetSets(String templateId, int delta) {
    if (delta == 0) return;
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      _requireEditableTemplate(templateId);
      db.execute(
        '''UPDATE template_exercises
        SET target_sets=MIN(20, MAX(1, target_sets + ?))
        WHERE template_id=?''',
        [delta, templateId],
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void _requireEditableTemplate(String templateId) {
    if (database._db
        .select(
          '''SELECT t.id FROM workout_templates t JOIN programs p ON p.id=t.program_id
      WHERE t.id=? AND t.archived=0 AND p.archived=0''',
          [templateId],
        )
        .isEmpty) {
      throw StateError('Template unavailable');
    }
  }

  List<ScheduleSlot> slots(String programId) => database._db
      .select(
        'SELECT * FROM schedule_slots WHERE program_id=? ORDER BY position',
        [programId],
      )
      .map(
        (r) => ScheduleSlot(
          id: r['id'] as String,
          position: r['position'] as int,
          weekday: r['weekday'] as int?,
          templateId: r['template_id'] as String?,
        ),
      )
      .toList(growable: false);

  void _requireTemplateInProgram(String programId, String? templateId) {
    if (templateId != null &&
        database._db.select(
          'SELECT id FROM workout_templates WHERE id=? AND program_id=? AND archived=0',
          [templateId, programId],
        ).isEmpty) {
      throw StateError('Template does not belong to program');
    }
  }

  void setWeekly(String id, String programId, int weekday, String? templateId) {
    if (id.trim().isEmpty || weekday < 1 || weekday > 7) {
      throw ArgumentError('Invalid weekday');
    }
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      if (db.select(
        "SELECT id FROM programs WHERE id=? AND archived=0 AND schedule_kind='weekly'",
        [programId],
      ).isEmpty) {
        throw StateError('Weekly program required');
      }
      _requireTemplateInProgram(programId, templateId);
      db.execute(
        '''INSERT INTO schedule_slots(id,program_id,position,weekday,template_id) VALUES(?,?,?,?,?)
        ON CONFLICT(program_id,weekday) DO UPDATE SET template_id=excluded.template_id''',
        [id, programId, weekday - 1, weekday, templateId],
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void clearWeekly(String programId, int weekday) {
    final db = database._db;
    if (weekday < 1 ||
        weekday > 7 ||
        db.select(
          "SELECT id FROM programs WHERE id=? AND archived=0 AND schedule_kind='weekly'",
          [programId],
        ).isEmpty) {
      throw StateError('Weekly program required');
    }
    db.execute('DELETE FROM schedule_slots WHERE program_id=? AND weekday=?', [
      programId,
      weekday,
    ]);
  }

  void appendRotation(String id, String programId, String? templateId) {
    if (id.trim().isEmpty) throw ArgumentError('ID required');
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      if (db.select(
        "SELECT id FROM programs WHERE id=? AND archived=0 AND schedule_kind='rotating'",
        [programId],
      ).isEmpty) {
        throw StateError('Rotating program required');
      }
      _requireTemplateInProgram(programId, templateId);
      final position = db.select(
        'SELECT COALESCE(MAX(position),-1)+1 AS next FROM schedule_slots WHERE program_id=?',
        [programId],
      ).first['next'];
      db.execute(
        'INSERT INTO schedule_slots(id,program_id,position,weekday,template_id) VALUES(?,?,?,NULL,?)',
        [id, programId, position, templateId],
      );
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void removeRotation(String programId, String slotId) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final program = db.select(
        "SELECT cycle_position FROM programs WHERE id=? AND archived=0 AND schedule_kind='rotating'",
        [programId],
      );
      final before = db
          .select(
            'SELECT id FROM schedule_slots WHERE program_id=? ORDER BY position',
            [programId],
          )
          .map((r) => r['id'] as String)
          .toList();
      if (program.isEmpty || before.isEmpty) {
        throw StateError('Rotation unavailable');
      }
      final current = program.first['cycle_position'] as int;
      final removed = before.indexOf(slotId);
      if (removed < 0 || current >= before.length) {
        throw StateError('Rotation slot unavailable');
      }
      final currentId = before[current];
      db.execute('DELETE FROM schedule_slots WHERE id=? AND program_id=?', [
        slotId,
        programId,
      ]);
      WorkoutRepository(database)
          ._reorder('schedule_slots', 'program_id', programId);
      final after = db
          .select(
            'SELECT id FROM schedule_slots WHERE program_id=? ORDER BY position',
            [programId],
          )
          .map((r) => r['id'] as String)
          .toList();
      final next = after.isEmpty
          ? 0
          : currentId == slotId
          ? current % after.length
          : after.indexOf(currentId);
      db.execute('UPDATE programs SET cycle_position=? WHERE id=?', [
        next,
        programId,
      ]);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void moveRotation(String programId, String slotId, int destination) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final program = db.select(
        "SELECT cycle_position FROM programs WHERE id=? AND archived=0 AND schedule_kind='rotating'",
        [programId],
      );
      final before = db
          .select(
            'SELECT id FROM schedule_slots WHERE program_id=? ORDER BY position',
            [programId],
          )
          .map((r) => r['id'] as String)
          .toList();
      if (program.isEmpty || before.isEmpty) {
        throw StateError('Rotation unavailable');
      }
      final current = program.first['cycle_position'] as int;
      if (current >= before.length) {
        throw StateError('Invalid rotation position');
      }
      final currentId = before[current];
      WorkoutRepository(database)._reorder(
        'schedule_slots',
        'program_id',
        programId,
        movingId: slotId,
        destination: destination,
      );
      final after = db
          .select(
            'SELECT id FROM schedule_slots WHERE program_id=? ORDER BY position',
            [programId],
          )
          .map((r) => r['id'] as String)
          .toList();
      db.execute('UPDATE programs SET cycle_position=? WHERE id=?', [
        after.indexOf(currentId),
        programId,
      ]);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void advanceRotation(String programId) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final rows = db.select(
        "SELECT cycle_position FROM programs WHERE id=? AND archived=0 AND schedule_kind='rotating'",
        [programId],
      );
      final count =
          db.select(
                'SELECT COUNT(*) AS n FROM schedule_slots WHERE program_id=?',
                [programId],
              ).first['n']
              as int;
      if (rows.isEmpty || count == 0) throw StateError('Rotation has no slots');
      final next = ((rows.first['cycle_position'] as int) + 1) % count;
      db.execute('UPDATE programs SET cycle_position=? WHERE id=?', [
        next,
        programId,
      ]);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  List<({String programName, String? templateName, String? templateId})>
  dashboardSchedule(DateTime today) => database._db
      .select(
        """
      SELECT p.name AS program_name,t.name AS template_name,ss.template_id FROM programs p
      JOIN schedule_slots ss ON ss.program_id=p.id
      LEFT JOIN workout_templates t ON t.id=ss.template_id
      WHERE p.archived=0 AND (ss.template_id IS NULL OR t.archived=0) AND
        ((p.schedule_kind='weekly' AND ss.weekday=?) OR
         (p.schedule_kind='rotating' AND ss.position=p.cycle_position))
      ORDER BY p.name COLLATE NOCASE,p.id
    """,
        [today.toLocal().weekday],
      )
      .map(
        (r) => (
          programName: r['program_name'] as String,
          templateName: r['template_name'] as String?,
          templateId: r['template_id'] as String?,
        ),
      )
      .toList();

  ScheduleSlot? scheduledSlot(TrainingProgram program, DateTime localDate) {
    final all = slots(program.id);
    if (program.schedule == ProgramSchedule.flexible || all.isEmpty) {
      return null;
    }
    return all
        .where(
          (slot) => program.schedule == ProgramSchedule.weekly
              ? slot.weekday == localDate.weekday
              : slot.position == program.cyclePosition,
        )
        .firstOrNull;
  }

  /// Creates the workout, snapshots and target sets in a single transaction.
  void startFree(String sessionId, List<(String, int)> choices, DateTime now) {
    if (choices.isEmpty || choices.any((x) => x.$2 < 1 || x.$2 > 20)) {
      throw ArgumentError('Invalid selection');
    }
    final db = database._db;
    final workouts = WorkoutRepository(database);
    const uuid = Uuid();
    db.execute('BEGIN IMMEDIATE');
    try {
      if (workouts.active() != null) throw StateError('Active workout exists');
      workouts.start(sessionId, now);
      for (final (i, choice) in choices.indexed) {
        final ex = db.select(
          'SELECT * FROM exercises WHERE archived=0 AND id=?',
          [choice.$1],
        ).single;
        final id = uuid.v4();
        db.execute(
          'INSERT INTO session_exercises(id,session_id,exercise_id,position,name_snapshot,measurement_snapshot,equipment_snapshot) VALUES(?,?,?,?,?,?,?)',
          [
            id,
            sessionId,
            choice.$1,
            i,
            ex['name'],
            ex['measurement'],
            ex['equipment'],
          ],
        );
        for (var j = 0; j < choice.$2; j++) {
          final previous = database.preference('prefill_previous') == 'false'
              ? null
              : workouts.previousComparable(
                  choice.$1,
                  ExerciseMeasurement.values.byName(
                    ex['measurement'] as String,
                  ),
                  j,
                );
          db.execute(
            'INSERT INTO training_sets(id,session_exercise_id,position,load_kg,repetitions,duration_seconds,distance_meters) VALUES(?,?,?,?,?,?,?)',
            [
              uuid.v4(),
              id,
              j,
              previous?.loadKg,
              previous?.repetitions,
              previous?.durationSeconds,
              previous?.distanceMeters,
            ],
          );
        }
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  void startTemplate(
    String sessionId,
    String templateId,
    DateTime now, {
    Map<String, int>? overrides,
  }) {
    if (overrides != null && overrides.values.any((n) => n < 1 || n > 20)) {
      throw ArgumentError('Invalid set count');
    }
    if (sessionId.trim().isEmpty) throw ArgumentError('Session ID required');
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      final templates = db.select(
        '''SELECT t.*, p.name AS program_name FROM workout_templates t JOIN programs p ON p.id=t.program_id
        WHERE t.id=? AND t.archived=0 AND p.archived=0''',
        [templateId],
      );
      if (templates.isEmpty) throw StateError('Template unavailable');
      final items = db.select(
        '''SELECT te.*, e.name, e.measurement, e.equipment, e.archived FROM template_exercises te
        JOIN exercises e ON e.id=te.exercise_id WHERE te.template_id=? ORDER BY te.position''',
        [templateId],
      );
      if (items.any((row) => row['archived'] == 1)) {
        throw StateError('Template contains archived exercise');
      }
      db.execute(
        "INSERT INTO workout_sessions(id,status,started_at_utc,template_id,template_name_snapshot,program_id,program_name_snapshot,note) VALUES(?,'active',?,?,?,?,?,?)",
        [
          sessionId,
          now.toUtc().toIso8601String(),
          templateId,
          templates.first['name'],
          templates.first['program_id'],
          templates.first['program_name'],
          templates.first['note'],
        ],
      );
      const uuid = Uuid();
      for (final (index, row) in items.indexed) {
        final sessionExerciseId = uuid.v4();
        db.execute(
          'INSERT INTO session_exercises(id,session_id,exercise_id,position,name_snapshot,measurement_snapshot,equipment_snapshot,target_reps_min,target_reps_max) VALUES(?,?,?,?,?,?,?,?,?)',
          [
            sessionExerciseId,
            sessionId,
            row['exercise_id'],
            index,
            row['name'],
            row['measurement'],
            row['equipment'],
            row['target_reps_min'],
            row['target_reps_max'],
          ],
        );
        for (
          var setIndex = 0;
          setIndex < (overrides?[row['id']] ?? (row['target_sets'] as int));
          setIndex++
        ) {
          final previous = database.preference('prefill_previous') == 'false'
              ? null
              : WorkoutRepository(database).previousComparable(
                  row['exercise_id'] as String,
                  ExerciseMeasurement.values.byName(
                    row['measurement'] as String,
                  ),
                  setIndex,
                );
          db.execute(
            'INSERT INTO training_sets(id,session_exercise_id,position,load_kg,repetitions,duration_seconds,distance_meters) VALUES(?,?,?,?,?,?,?)',
            [
              uuid.v4(),
              sessionExerciseId,
              setIndex,
              previous?.loadKg,
              previous?.repetitions,
              previous?.durationSeconds,
              previous?.distanceMeters,
            ],
          );
        }
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
}
