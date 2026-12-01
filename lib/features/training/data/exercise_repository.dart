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
