part of '../../../infrastructure/forge_database.dart';

enum ExerciseMeasurement { loadReps, bodyweight, assisted, time, distance }

class Exercise {
  const Exercise({
    required this.id,
    required this.name,
    required this.measurement,
    required this.equipment,
    required this.archived,
  });
  final String id;
  final String name;
  final ExerciseMeasurement measurement;
  final String equipment;
  final bool archived;
}

/// Persists user-defined exercises; archived rows remain available to history.
class ExerciseRepository {
  const ExerciseRepository(this.database);
  final ForgeDatabase database;

  /// Independently authored common movements; existing or archived IDs are kept.
  void addCommonExercises({required bool traditionalChinese}) {
    const movements = <(String, String, String, ExerciseMeasurement)>[
      (
        '98e60f8b-1747-479a-b2a7-36a4088d6719',
        'Squat',
        '深蹲',
        ExerciseMeasurement.loadReps,
      ),
      (
        '04667c9a-fb6d-4f0a-95ce-b71726e4c834',
        'Bench press',
        '臥推',
        ExerciseMeasurement.loadReps,
      ),
      (
        '1281291e-7b77-45f3-94c4-c2da6b526008',
        'Deadlift',
        '硬舉',
        ExerciseMeasurement.loadReps,
      ),
      (
        'a8c8c638-c8f0-4876-95f4-e78587985d04',
        'Overhead press',
        '肩推',
        ExerciseMeasurement.loadReps,
      ),
      (
        'c59421b6-c144-4bb9-a08d-a7abeeb6644e',
        'Row',
        '划船',
        ExerciseMeasurement.loadReps,
      ),
      (
        '0de1e311-3666-479e-ac1f-b39c4c1f5e2a',
        'Pull-up',
        '引體向上',
        ExerciseMeasurement.bodyweight,
      ),
      (
        '362f499d-1497-40da-8384-d0709d64cef9',
        'Push-up',
        '伏地挺身',
        ExerciseMeasurement.bodyweight,
      ),
      (
        '712a04fb-dcbf-4aa5-bc9d-b3610cd57f61',
        'Plank',
        '棒式',
        ExerciseMeasurement.time,
      ),
    ];
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      for (final (id, english, chinese, mode) in movements) {
        db.execute(
          'INSERT OR IGNORE INTO exercises(id,name,measurement,equipment,archived) VALUES(?,?,?,?,0)',
          [id, traditionalChinese ? chinese : english, mode.name, ''],
        );
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  List<Exercise> list({bool includeArchived = false}) {
    final rows = database._db.select(
      'SELECT id, name, measurement, equipment, archived FROM exercises ${includeArchived ? '' : 'WHERE archived = 0'} ORDER BY name COLLATE NOCASE, id',
    );
    return rows
        .map(
          (row) => Exercise(
            id: row['id'] as String,
            name: row['name'] as String,
            measurement: ExerciseMeasurement.values.byName(
              row['measurement'] as String,
            ),
            equipment: row['equipment'] as String,
            archived: row['archived'] == 1,
          ),
        )
        .toList(growable: false);
  }

  void save(Exercise exercise) {
    final name = exercise.name.trim();
    if (exercise.id.trim().isEmpty || name.isEmpty) {
      throw ArgumentError('Exercise id and name are required.');
    }
    database._db.execute(
      '''INSERT INTO exercises (id, name, measurement, equipment, archived)
      VALUES (?, ?, ?, ?, ?)
      ON CONFLICT(id) DO UPDATE SET name=excluded.name,
        measurement=excluded.measurement, equipment=excluded.equipment,
        archived=excluded.archived''',
      [
        exercise.id,
        name,
        exercise.measurement.name,
        exercise.equipment.trim(),
        exercise.archived ? 1 : 0,
      ],
    );
  }

  void archive(String id) {
    database._db.execute('UPDATE exercises SET archived = 1 WHERE id = ?', [
      id,
    ]);
    if (database._db.updatedRows != 1) throw StateError('Exercise not found');
  }
}
