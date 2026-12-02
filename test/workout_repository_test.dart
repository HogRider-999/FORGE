import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('dashboard counts only finished sessions starting in this local week and completed sets', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WorkoutRepository(db);
    final monday = DateTime(2026, 1, 5);
    repo.start('old', monday.subtract(const Duration(microseconds: 1)));
    repo.finish('old', monday);
    repo.start('first', monday);
    ExerciseRepository(db).save(
      const Exercise(
        id: 'squat',
        name: 'Squat',
        measurement: ExerciseMeasurement.loadReps,
        equipment: '',
        archived: false,
      ),
    );
    repo.addExercise('first', 'one', 'squat');
    repo.addSet(
      'one',
      const WorkoutSet(id: 'done', loadKg: 40, repetitions: 6, completed: true),
    );
    repo.addSet('one', const WorkoutSet(id: 'draft'));
    repo.finish('first', monday.add(const Duration(minutes: 45)));
    repo.start('active', monday);
    expect(repo.weekTotals(monday), (sessions: 1, sets: 1, minutes: 45));
  });

  test(
    'finished workout changes require confirmation and a recoverable snapshot',
    () async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final dir = await Directory.systemTemp.createTemp('forge-history-');
      addTearDown(() => dir.delete(recursive: true));
      final repo = WorkoutRepository(db);
      ExerciseRepository(db).save(
        const Exercise(
          id: 'ex',
          name: 'Squat',
          measurement: ExerciseMeasurement.loadReps,
          equipment: '',
          archived: false,
        ),
      );
      final now = DateTime.utc(2026);
      repo.start('one', now);
      repo.addExercise('one', 'item', 'ex');
      repo.addSet('item', const WorkoutSet(id: 'entry', repetitions: 5));
      repo.finish('one', now, note: 'Original');
      final edited = const WorkoutSet(id: 'entry', repetitions: 8);
      expect(() => repo.updateSet(edited), throwsStateError);
      await expectLater(
        repo.changeHistory(
          'one',
          confirmed: false,
          safetyDirectory: dir,
          delete: true,
        ),
        throwsArgumentError,
      );
      final invalidPath = File(p.join(dir.path, 'file'))..createSync();
      await expectLater(
        repo.changeHistory(
          'one',
          confirmed: true,
          safetyDirectory: Directory(invalidPath.path),
          note: 'Invalid',
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(repo.history().single.note, 'Original');
      await expectLater(
        repo.changeHistory(
          'other',
          confirmed: true,
          safetyDirectory: dir,
          set: edited,
        ),
        throwsStateError,
      );
      expect(repo.sets('item').single.repetitions, 5);
      await repo.changeHistory(
        'one',
        confirmed: true,
        safetyDirectory: dir,
        set: edited,
      );
      final beforeDelete = await repo.changeHistory(
        'one',
        confirmed: true,
        safetyDirectory: dir,
        delete: true,
      );
      expect(repo.history(), isEmpty);
      expect(repo.sets('item'), isEmpty);
      await BackupRestorer(db).replace(
        await beforeDelete.readAsBytes(),
        confirmed: true,
        safetyDirectory: dir,
        now: now,
      );
      expect(repo.history().single.note, 'Original');
      expect(repo.sets('item').single.repetitions, 8);
    },
  );

  test('active workout items can be reordered and removed without affecting history', () {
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
    final repo = WorkoutRepository(db);
    final now = DateTime.utc(2026);
    repo.start('draft', now);
    for (final id in ['a', 'b', 'c']) {
      repo.addExercise('draft', id, 'ex');
    }
    repo.moveExercise('draft', 'a', 2);
    expect(repo.exercises('draft').map((e) => e.id), ['b', 'c', 'a']);
    expect(() => repo.moveExercise('draft', 'b', 5), throwsArgumentError);
    expect(repo.exercises('draft').map((e) => e.id), ['b', 'c', 'a']);
    for (final id in ['one', 'two', 'three']) {
      repo.addSet('a', WorkoutSet(id: id));
    }
    repo.moveSet('a', 'three', 0);
    expect(repo.sets('a').map((s) => s.id), ['three', 'one', 'two']);
    repo.removeSet('a', 'one');
    expect(repo.sets('a').map((s) => s.id), ['three', 'two']);
    repo.removeExercise('draft', 'b');
    expect(repo.exercises('draft').map((e) => e.id), ['c', 'a']);
    repo.finish('draft', now);
    expect(() => repo.removeExercise('draft', 'a'), throwsStateError);
    expect(() => repo.removeSet('a', 'two'), throwsStateError);
    expect(repo.sets('a').map((s) => s.id), ['three', 'two']);
  });

  test(
    'previous performance uses completed comparable position and snapshot mode',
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
      final repo = WorkoutRepository(db);
      repo.start('first', DateTime.utc(2026));
      repo.addExercise('first', 'item', 'ex');
      repo.addSet(
        'item',
        const WorkoutSet(
          id: 'set1',
          loadKg: 40,
          repetitions: 8,
          completed: true,
        ),
      );
      repo.addSet(
        'item',
        const WorkoutSet(id: 'set2', loadKg: 60, repetitions: 5),
      );
      repo.finish('first', DateTime.utc(2026, 1, 1, 1));
      repo.start('second', DateTime.utc(2026, 1, 2));
      expect(
        repo.previousComparable('ex', ExerciseMeasurement.loadReps, 0)!.loadKg,
        40,
      );
      expect(
        repo.previousComparable('ex', ExerciseMeasurement.loadReps, 1),
        isNull,
      );
      expect(
        repo.previousComparable('ex', ExerciseMeasurement.time, 0),
        isNull,
      );
    },
  );

  test('v2 migration preserves library and settings', () {
    final dir = Directory.systemTemp.createTempSync('forge_migration_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, 'data.sqlite');
    final old = sqlite3.open(path);
    old.execute(
      'CREATE TABLE preferences (key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)',
    );
    old.execute("INSERT INTO preferences VALUES ('theme', 'dark')");
    old.execute(
      '''CREATE TABLE exercises (id TEXT PRIMARY KEY NOT NULL, name TEXT NOT NULL,
      measurement TEXT NOT NULL, equipment TEXT NOT NULL DEFAULT '', archived INTEGER NOT NULL DEFAULT 0)''',
    );
    old.execute(
      "INSERT INTO exercises VALUES ('ex', 'Squat', 'loadReps', 'Barbell', 0)",
    );
    old.execute('PRAGMA user_version = 2');
    old.close();
    final db = ForgeDatabase.open(path);
    expect(db.preference('theme'), 'dark');
    expect(ExerciseRepository(db).list().single.name, 'Squat');
    WorkoutRepository(db).start('draft', DateTime.utc(2026));
    db.close();
    final reopened = ForgeDatabase.open(path);
    expect(WorkoutRepository(reopened).active()!.id, 'draft');
    reopened.close();
  });

  test(
    'draft survives reopen and exercise snapshots survive library edits',
    () {
      final dir = Directory.systemTemp.createTempSync('forge_workout_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = p.join(dir.path, 'workouts.sqlite');
      final first = ForgeDatabase.open(path);
      final exercises = ExerciseRepository(first);
      exercises.save(
        const Exercise(
          id: 'exercise',
          name: 'Squat',
          measurement: ExerciseMeasurement.loadReps,
          equipment: 'Barbell',
          archived: false,
        ),
      );
      final workouts = WorkoutRepository(first);
      final start = DateTime.utc(2026, 1, 1, 10);
      workouts.start('workout', start);
      workouts.saveDraftNote('workout', 'draft note');
      workouts.addExercise('workout', 'workout-exercise', 'exercise');
      workouts.addSet(
        'workout-exercise',
        const WorkoutSet(
          id: 'set',
          loadKg: 42.5,
          repetitions: 8,
          completed: true,
        ),
      );
      exercises.save(
        const Exercise(
          id: 'exercise',
          name: 'Changed',
          measurement: ExerciseMeasurement.time,
          equipment: '',
          archived: true,
        ),
      );
      first.close();

      final reopened = ForgeDatabase.open(path);
      final saved = WorkoutRepository(reopened);
      expect(saved.active()!.id, 'workout');
      expect(saved.active()!.note, 'draft note');
      expect(saved.exercises('workout').single.name, 'Squat');
      expect(
        saved.exercises('workout').single.measurement,
        ExerciseMeasurement.loadReps,
      );
      expect(saved.sets('workout-exercise').single.loadKg, 42.5);
      expect(saved.sets('workout-exercise').single.completed, isTrue);
      saved.finish(
        'workout',
        start.add(const Duration(minutes: 30)),
        note: 'note',
      );
      expect(saved.active(), isNull);
      expect(saved.history().single.note, 'note');
      reopened.close();
    },
  );

  test('rejects concurrent drafts, invalid sets and backwards finish time', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WorkoutRepository(db);
    final now = DateTime.utc(2026, 1, 1, 1);
    repo.start('one', now);
    repo.saveDraftNote('one', 'preserved');
    expect(() => repo.start('two', now), throwsA(isA<Exception>()));
    expect(
      () => repo.addSet('missing', const WorkoutSet(id: 'set', loadKg: -1)),
      throwsArgumentError,
    );
    expect(
      () => repo.finish('one', now.subtract(const Duration(microseconds: 1))),
      throwsStateError,
    );
    expect(repo.active()!.id, 'one');
    repo.finish('one', now.add(const Duration(microseconds: 1)));
    expect(repo.history().length, 1);
    expect(repo.history().single.note, 'preserved');
  });

  test('multiple workouts on one date are retained and sorted by instant', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WorkoutRepository(db);
    final first = DateTime.utc(2026, 1, 1, 1);
    final second = first.add(const Duration(microseconds: 1));
    repo.start('first', first);
    repo.finish('first', first);
    repo.start('second', second);
    repo.finish('second', second);
    expect(repo.history().map((session) => session.id), ['second', 'first']);
  });
}
