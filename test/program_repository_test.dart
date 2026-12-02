import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';

void main() {
  test('weekly, rotating and flexible schedules retain explicit rest days', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = ProgramRepository(db);
    repo.createProgram('weekly', 'Weekly', ProgramSchedule.weekly);
    repo.createTemplate('day', 'weekly', 'Monday');
    repo.setWeekly('mon', 'weekly', 1, 'day');
    repo.setWeekly('wed', 'weekly', 3, null);
    final weekly = repo.programs().firstWhere((p) => p.id == 'weekly');
    expect(repo.scheduledSlot(weekly, DateTime(2026, 1, 5))!.templateId, 'day');
    expect(repo.scheduledSlot(weekly, DateTime(2026, 1, 7))!.isRest, isTrue);
    expect(repo.scheduledSlot(weekly, DateTime(2026, 1, 6)), isNull);
    repo.createProgram('rotation', 'Rotation', ProgramSchedule.rotating);
    repo.createTemplate('rday', 'rotation', 'Day');
    repo.appendRotation('r1', 'rotation', 'rday');
    repo.appendRotation('r2', 'rotation', null);
    TrainingProgram rotation() =>
        repo.programs().firstWhere((p) => p.id == 'rotation');
    expect(repo.scheduledSlot(rotation(), DateTime(2026))!.templateId, 'rday');
    repo.advanceRotation('rotation');
    expect(repo.scheduledSlot(rotation(), DateTime(2026))!.isRest, isTrue);
    repo.moveRotation('rotation', 'r2', 0);
    expect(rotation().cyclePosition, 0);
    expect(repo.scheduledSlot(rotation(), DateTime(2026))!.isRest, isTrue);
    repo.removeRotation('rotation', 'r2');
    expect(rotation().cyclePosition, 0);
    expect(repo.scheduledSlot(rotation(), DateTime(2026))!.templateId, 'rday');
    repo.advanceRotation('rotation');
    expect(rotation().cyclePosition, 0);
    repo.createProgram('flex', 'Flexible', ProgramSchedule.flexible);
    final flex = repo.programs().firstWhere((p) => p.id == 'flex');
    expect(repo.scheduledSlot(flex, DateTime(2026)), isNull);
    expect(() => repo.setWeekly('bad', 'weekly', 2, 'rday'), throwsStateError);
    expect(repo.slots('weekly').length, 2);
  });

  test('starting template atomically snapshots exercises and target sets', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final exercises = ExerciseRepository(db);
    exercises.save(
      const Exercise(
        id: 'ex',
        name: 'Squat',
        measurement: ExerciseMeasurement.loadReps,
        equipment: 'Barbell',
        archived: false,
      ),
    );
    final repo = ProgramRepository(db);
    repo.createProgram('program', 'Program', ProgramSchedule.flexible);
    repo.createTemplate(
      'template',
      'program',
      'Leg day',
      note: 'Template note',
    );
    repo.addExercise('item', 'template', 'ex', 3);
    repo.startTemplate('session', 'template', DateTime.utc(2026));
    final workouts = WorkoutRepository(db);
    final active = workouts.active()!;
    expect(active.templateId, 'template');
    expect(active.templateName, 'Leg day');
    expect(active.programId, 'program');
    expect(active.programName, 'Program');
    expect(active.note, 'Template note');
    final snapshot = workouts.exercises(active.id).single;
    expect(snapshot.name, 'Squat');
    expect(workouts.sets(snapshot.id).length, 3);
    exercises.save(
      const Exercise(
        id: 'ex',
        name: 'Renamed',
        measurement: ExerciseMeasurement.time,
        equipment: '',
        archived: true,
      ),
    );
    expect(workouts.exercises(active.id).single.name, 'Squat');
    expect(
      () => repo.startTemplate('second', 'template', DateTime.utc(2026)),
      throwsStateError,
    );
    expect(workouts.active()!.id, 'session');
    workouts.finish('session', DateTime.utc(2026));
    expect(
      () => repo.startTemplate('third', 'template', DateTime.utc(2026)),
      throwsStateError,
    );
    expect(workouts.active(), isNull);
    expect(workouts.history().single.templateName, 'Leg day');
  });

  test(
    'duplicating a program copies templates and rotation with fresh IDs',
    () {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      ExerciseRepository(db).save(
        const Exercise(
          id: 'ex',
          name: 'Squat',
          measurement: ExerciseMeasurement.loadReps,
          equipment: '',
          archived: false,
        ),
      );
      final repo = ProgramRepository(db);
      repo.createProgram('original', 'Original', ProgramSchedule.rotating);
      repo.createTemplate('day', 'original', 'Day', note: 'note');
      repo.addExercise('item', 'day', 'ex', 2);
      repo.appendRotation('one', 'original', 'day');
      repo.appendRotation('two', 'original', null);
      repo.advanceRotation('original');
      repo.duplicateProgram('original', 'copy', 'Copy');
      final copy = repo.programs().firstWhere((p) => p.id == 'copy');
      final template = repo.templates('copy').single;
      expect(copy.cyclePosition, 0);
      expect(template.id, isNot('day'));
      expect(template.note, 'note');
      expect(repo.templateExercises(template.id).single.targetSets, 2);
      expect(repo.slots('copy').first.templateId, template.id);
      expect(repo.slots('copy').last.isRest, isTrue);
    },
  );
}
