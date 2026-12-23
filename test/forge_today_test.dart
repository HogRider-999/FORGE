import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';

void main() {
  late ForgeDatabase db;
  late ProgramRepository programs;
  late WorkoutRepository workouts;
  late String id;
  setUp(() {
    db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final library = ExerciseRepository(db);
    library.ensureBuiltInExercises(traditionalChinese: false);
    id = library.list().first.id;
    programs = ProgramRepository(db);
    workouts = WorkoutRepository(db);
  });

  test('Free workout starts with the chosen number of sets', () {
    programs.startFree('s', [(id, 2)], DateTime.now());
    expect(workouts.sets(workouts.exercises('s').single.id), hasLength(2));
  });

  test('Invalid exercise rolls back the whole session', () {
    expect(
      () => programs.startFree('s', [(id, 2), ('missing', 1)], DateTime.now()),
      throwsStateError,
    );
    expect(workouts.active(), isNull);
    expect(workouts.exercises('s'), isEmpty);
  });

  test('Set overrides leave the original program intact', () {
    programs.createProgram('p', 'Test', ProgramSchedule.flexible);
    programs.createTemplate('t', 'p', 'A');
    programs.addExercise('i', 't', id, 3);
    programs.startTemplate('s', 't', DateTime.now(), overrides: {'i': 2});
    expect(workouts.sets(workouts.exercises('s').single.id), hasLength(2));
    expect(programs.templateExercises('t').single.targetSets, 3);
  });

  test('Swap exercise keeps planned sets, refused after a completed set', () {
    programs.startFree('s', [(id, 2)], DateTime.now());
    final other = ExerciseRepository(db)
        .list()
        .firstWhere((x) => x.id != id)
        .id;
    final sessionExercise = workouts.exercises('s').single;
    workouts.replaceExercise('s', sessionExercise.id, other);
    expect(workouts.exercises('s').single.exerciseId, other);
    expect(workouts.sets(sessionExercise.id), hasLength(2));
    final set = workouts.sets(sessionExercise.id).first;
    workouts.updateSet(set.withCompletion(true));
    expect(
      () => workouts.replaceExercise('s', sessionExercise.id, id),
      throwsStateError,
    );
    expect(workouts.exercises('s').single.exerciseId, other);
  });

  test('Overnight sleep is assigned to the wake date', () {
    final sleep = SleepLogRepository(db);
    final start = DateTime(2026, 12, 19, 23);
    sleep.start(start);
    sleep.stop(start.add(const Duration(hours: 8)));
    final session = sleep.read().sessions.first;
    expect(session.day, '2026-12-20');
    expect(WellnessRepository(db).metrics('2026-12-19')['sleep'], isNull);
    expect(WellnessRepository(db).metrics('2026-12-20')['sleep'], 8);
    expect(session.hours, 8);
  });
}
