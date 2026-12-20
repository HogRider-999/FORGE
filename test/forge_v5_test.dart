import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';

void main() {
  late ForgeDatabase database;
  setUp(() => database = ForgeDatabase.open(':memory:'));
  tearDown(() => database.close());

  test(
    'template rep ranges and intensity are preserved in session history',
    () {
      final library = ExerciseRepository(database);
      library.save(
        const Exercise(
          id: 'e',
          name: 'Bench press',
          measurement: ExerciseMeasurement.loadReps,
          equipment: 'Barbell',
          archived: false,
          muscle: 'Chest',
          favorite: true,
        ),
      );
      final programs = ProgramRepository(database);
      programs.createProgram('p', 'Upper / Lower', ProgramSchedule.weekly);
      programs.createTemplate('t', 'p', 'Upper A');
      programs.addExercise('te', 't', 'e', 2, minReps: 6, maxReps: 8);
      expect(programs.templateExercises('t').single.repsLabel, '6–8');
      expect(library.list().single.favorite, true);
      programs.duplicateProgram('p', 'copy', 'Copy');
      expect(
        programs
            .templateExercises(programs.templates('copy').single.id)
            .single
            .repsLabel,
        '6–8',
      );
      final start = DateTime.utc(2026, 12, 10, 8);
      programs.startTemplate('s', 't', start);
      final workouts = WorkoutRepository(database);
      final exercise = workouts.exercises('s').single;
      expect(exercise.targetLabel, '6–8');
      final set = workouts.sets(exercise.id).first;
      workouts.updateSet(
        WorkoutSet(
          id: set.id,
          loadKg: 70,
          repetitions: 8,
          completed: true,
          type: TrainingSetType.top,
          rir: 0,
          rpe: 10,
          failure: true,
        ),
      );
      workouts.finish('s', start.add(const Duration(hours: 1)));
      final saved = workouts.sets(exercise.id).first;
      expect(saved.type, TrainingSetType.top);
      expect(saved.rir, 0);
      expect(saved.failure, true);
      programs.startTemplate('s2', 't', start.add(const Duration(days: 1)));
      final draft = workouts.sets(workouts.exercises('s2').single.id).first;
      expect(draft.loadKg, 70);
      expect(draft.repetitions, 8);
      expect(draft.completed, false);
    },
  );

  test('rotating schedule advances only after matching completed workout', () {
    ExerciseRepository(database).save(
      const Exercise(
        id: 'e',
        name: 'Row',
        measurement: ExerciseMeasurement.loadReps,
        equipment: 'Cable',
        archived: false,
      ),
    );
    final p = ProgramRepository(database);
    p.createProgram('p', 'HIT', ProgramSchedule.rotating);
    p.createTemplate('t', 'p', 'Back');
    p.addExercise('te', 't', 'e', 1);
    p.appendRotation('slot', 'p', 't');
    p.appendRotation('rest', 'p', null);
    final start = DateTime.utc(2026, 12, 10, 8);
    p.startTemplate('s', 't', start);
    final w = WorkoutRepository(database),
        setId = WorkoutRepository(database)
            .sets(WorkoutRepository(database).exercises('s').single.id)
            .single
            .id;
    w.updateSet(
      WorkoutSet(id: setId, loadKg: 40, repetitions: 10, completed: true),
    );
    w.finish('s', start.add(const Duration(minutes: 45)));
    expect(p.programs().single.cyclePosition, 1);
    expect(p.scheduledSlot(p.programs().single, DateTime.now())!.isRest, true);
  });

  test(
    'nutrition and recovery persist independently and export together',
    () async {
      final repo = WellnessRepository(database);
      const day = '2026-12-10';
      repo.saveFood(
        const FoodEntry(
          id: 'f1',
          day: day,
          meal: 'Breakfast',
          name: 'Oats',
          kcal: 250,
          protein: 10,
          carbs: 40,
          fat: 5,
        ),
      );
      repo.saveFood(
        const FoodEntry(
          id: 'f2',
          day: day,
          meal: 'Lunch',
          name: 'Rice',
          kcal: 300,
          protein: 5,
          carbs: 65,
          fat: 1,
        ),
      );
      expect(repo.totals(day).kcal, 550);
      expect(repo.totals(day).protein, 15);
      repo.saveTargets(const NutritionTargets(2500, 140, 330, 70));
      repo.saveMetrics(day, {'weight': 57.7});
      repo.saveMetrics(day, {'sleep': 8, 'energy': 4});
      expect(repo.metrics(day)['weight'], 57.7);
      expect(repo.metrics(day)['sleep'], 8);
      final now = DateTime.utc(2026, 12, 10);
      final bytes = BackupExporter(database).export(createdAt: now);
      final preview = const BackupValidator().validate(bytes);
      expect(preview.counts['food_entries'], 2);
      expect(preview.counts['daily_metrics'], 1);
      final restored = ForgeDatabase.open(':memory:');
      final safety = await Directory.systemTemp.createTemp('forge-test-');
      try {
        await BackupRestorer(restored)
            .replace(bytes, confirmed: true, safetyDirectory: safety, now: now);
        final copy = WellnessRepository(restored);
        expect(copy.totals(day).kcal, 550);
        expect(copy.targets?.kcal, 2500);
        expect(copy.metrics(day)['weight'], 57.7);
        copy.deleteFood('f1');
        expect(copy.totals(day).kcal, 300);
      } finally {
        restored.close();
        await safety.delete(recursive: true);
      }
    },
  );

  test('adult TDEE estimation does not write targets automatically', () {
    final repo = WellnessRepository(database);
    final estimated = NutritionTargets.estimate(
      kg: 75,
      cm: 180,
      age: 25,
      male: true,
      activity: 1.55,
      adjustment: 250,
    );
    expect(estimated.kcal, 2970); // (750 + 1125 - 125 + 5)*1.55 + 250
    expect(repo.targets, isNull);
    repo.saveTargets(estimated);
    expect(repo.targets?.kcal, estimated.kcal);
    expect(
      () => NutritionTargets.estimate(
        kg: 75,
        cm: 180,
        age: 17,
        male: true,
        activity: 1.55,
        adjustment: 0,
      ),
      throwsArgumentError,
    );
  });
  test('recent foods retain distinct nutrition snapshots and copied meals get new IDs', () {
    final repo = WellnessRepository(database);
    const a = '2026-12-08', b = '2026-12-09', c = '2026-12-10';
    repo.saveFood(
      const FoodEntry(
        id: 'a1',
        day: a,
        meal: 'Breakfast',
        name: 'Rice',
        kcal: 200,
        protein: 4,
        carbs: 45,
        fat: 0,
      ),
    );
    repo.saveFood(
      const FoodEntry(
        id: 'a2',
        day: a,
        meal: 'Lunch',
        name: 'Milk',
        kcal: 100,
        protein: 7,
        carbs: 10,
        fat: 3,
      ),
    );
    repo.saveFood(
      const FoodEntry(
        id: 'b1',
        day: b,
        meal: 'Breakfast',
        name: 'rice',
        kcal: 200,
        protein: 4,
        carbs: 45,
        fat: 0,
      ),
    );
    repo.saveFood(
      const FoodEntry(
        id: 'b2',
        day: b,
        meal: 'Lunch',
        name: 'Rice',
        kcal: 300,
        protein: 6,
        carbs: 67,
        fat: 0,
      ),
    );
    expect(repo.recentFoods().length, 3);
    expect(repo.copyDay(a, c, meal: 'Breakfast'), 1);
    expect(repo.foods(c).single.id, isNot('a1'));
    expect(repo.foods(a).length, 2);
    expect(repo.totals(c).kcal, 200);
    expect(repo.copyDay(b, c), 2);
    expect(repo.totals(c).kcal, 700);
    expect(repo.calorieHistory(c, days: 2).map((x) => x.$2).toList(), [
      500,
      700,
    ]);
    expect(() => repo.copyDay(c, c), throwsArgumentError);
  });
  test('pending measurements can change without clearing set metadata', () {
    ExerciseRepository(database).save(
      const Exercise(
        id: 'e',
        name: 'Row',
        measurement: ExerciseMeasurement.loadReps,
        equipment: 'Cable',
        archived: false,
      ),
    );
    final repo = WorkoutRepository(database);
    repo.start('s', DateTime.utc(2026, 12, 10, 8));
    repo.addExercise('s', 'se', 'e');
    repo.addSet(
      'se',
      const WorkoutSet(
        id: 't',
        loadKg: 45,
        repetitions: 8,
        type: TrainingSetType.top,
        rir: 1,
        note: 'Seat 4',
      ),
    );
    repo.updateSet(
      const WorkoutSet(
        id: 't',
        loadKg: 47.5,
        repetitions: 8,
        type: TrainingSetType.top,
        rir: 1,
        note: 'Seat 4',
      ),
    );
    final saved = repo.sets('se').single;
    expect(saved.loadKg, 47.5);
    expect(saved.type, TrainingSetType.top);
    expect(saved.rir, 1);
    expect(saved.note, 'Seat 4');
    repo.updateSet(saved.withCompletion(true));
    expect(repo.sets('se').single.completed, true);
  });
}
