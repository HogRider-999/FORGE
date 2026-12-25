import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/connect/ai_handoff.dart';
import 'package:forge/infrastructure/forge_database.dart';

ForgeDatabase _seeded() {
  final db = ForgeDatabase.open(':memory:');
  final exercises = ExerciseRepository(db);
  exercises.save(
    const Exercise(
      id: 'bench',
      name: 'Bench press',
      measurement: ExerciseMeasurement.loadReps,
      equipment: 'Barbell',
      archived: false,
      muscle: 'Chest',
    ),
  );
  exercises.save(
    const Exercise(
      id: 'squat',
      name: 'Squat',
      measurement: ExerciseMeasurement.loadReps,
      equipment: 'Barbell',
      archived: false,
      muscle: 'Quadriceps',
    ),
  );
  final workouts = WorkoutRepository(db);
  workouts.start('w1', DateTime.utc(2026, 12, 20, 10));
  workouts.addExercise('w1', 'se1', 'bench');
  workouts.addSet(
    'se1',
    const WorkoutSet(id: 's1', loadKg: 85, repetitions: 5, completed: true),
  );
  workouts.addSet(
    'se1',
    const WorkoutSet(
      id: 's2',
      loadKg: 120,
      repetitions: 1,
      completed: true,
      type: TrainingSetType.warmup,
    ),
  );
  workouts.finish('w1', DateTime.utc(2026, 12, 20, 11));
  final wellness = WellnessRepository(db);
  wellness.saveTargets(const NutritionTargets(2400, 160, 270, 73));
  wellness.saveFood(
    const FoodEntry(
      id: 'f1',
      day: '2026-12-21',
      meal: 'Lunch',
      name: '雞胸便當',
      kcal: 650,
      protein: 45,
      carbs: 70,
      fat: 18,
    ),
  );
  return db;
}

void main() {
  late ForgeDatabase db;
  late AiHandoff handoff;
  setUp(() {
    db = _seeded();
    handoff = AiHandoff(db);
  });
  tearDown(() => db.close());

  test('prompt carries real summary and JSON spec, omits nothing invented', () {
    final zh = handoff.prompt(
      AiTemplate.mealPlan,
      now: DateTime(2026, 12, 21),
      zh: true,
    );
    expect(zh, contains('2400 kcal'));
    expect(zh, contains('Bench press: 85'));
    expect(zh, contains('雞胸便當'));
    expect(zh, contains('"type":"meal_plan"'));
    // Warmup 120 kg must not become the PR.
    expect(zh, isNot(contains('120')));
    final en = handoff.prompt(
      AiTemplate.pr,
      now: DateTime(2026, 12, 21),
      zh: false,
    );
    expect(en, contains('"type":"pr_goals"'));
    expect(en, contains('Daily targets'));
    final program = handoff.prompt(
      AiTemplate.program,
      now: DateTime(2026, 12, 21),
      zh: true,
    );
    expect(program, contains('"type":"program"'));
  });

  test('empty database summary stays honest', () {
    final empty = ForgeDatabase.open(':memory:');
    addTearDown(empty.close);
    final prompt = AiHandoff(empty).prompt(AiTemplate.mealPlan, zh: true);
    expect(prompt, isNot(contains('kcal，')));
    expect(prompt, contains('不要自己編'));
  });

  test('meal plan in a code fence previews then writes on confirm only', () {
    final reply = '''
好的，這是菜單：
```json
{"schema":"forge.ai.v1","type":"meal_plan","name":"一週菜單","days":[
 {"weekday":1,"meals":[{"meal":"早餐","foods":[{"name":"雞蛋 2 顆","kcal":143,"protein":13,"carbs":1,"fat":10}]},
 {"meal":"Lunch","foods":[{"name":"雞胸便當","kcal":650,"protein":45,"carbs":70,"fat":18}]}]}]}
```
希望有幫助！''';
    // 2026-12-21 is a Monday.
    final preview = handoff.parse(reply, now: DateTime(2026, 12, 21));
    expect(preview.kind, AiPreviewKind.mealPlan);
    expect(preview.mealDays.single.date, '2026-12-21');
    expect(preview.mealFoodCount, 2);
    // Preview alone writes nothing.
    expect(WellnessRepository(db).foods('2026-12-21'), hasLength(1));
    final result = handoff.apply(preview);
    expect(result.foodsAdded, 2);
    final foods = WellnessRepository(db).foods('2026-12-21');
    // Existing entry kept, two added.
    expect(foods, hasLength(3));
    expect(foods.map((f) => f.meal), containsAll(['Breakfast', 'Lunch']));
  });

  test('meal weekday maps to the next matching date', () {
    final preview = handoff.parse(
      jsonEncode({
        'schema': 'forge.ai.v1',
        'type': 'meal_plan',
        'days': [
          {
            'weekday': 3,
            'meals': [
              {
                'meal': 'Dinner',
                'foods': [
                  {
                    'name': '鮭魚飯',
                    'kcal': 700,
                    'protein': 40,
                    'carbs': 80,
                    'fat': 20,
                  },
                ],
              },
            ],
          },
        ],
      }),
      now: DateTime(2026, 12, 21), // Monday
    );
    expect(preview.mealDays.single.date, '2026-12-23');
  });

  test('program resolves names, skips unknown, adds without replacing', () {
    ProgramRepository(db).createProgram('old', 'Old', ProgramSchedule.flexible);
    final preview = handoff.parse(
      jsonEncode({
        'schema': 'forge.ai.v1',
        'type': 'program',
        'name': 'Upper/Lower',
        'days': [
          {
            'weekday': 1,
            'name': 'Upper A',
            'exercises': [
              {'name': 'Bench press', 'sets': 4, 'reps_min': 6, 'reps_max': 10},
              {'name': '不存在的動作', 'sets': 3},
            ],
          },
          {
            'weekday': 3,
            'name': 'Lower',
            'exercises': [
              {'name': 'squat', 'sets': 4, 'reps_min': 5, 'reps_max': 8},
            ],
          },
        ],
      }),
    );
    expect(preview.resolvedExercises, 2);
    expect(preview.warningsZh.single, contains('不存在的動作'));
    expect(ProgramRepository(db).programs(), hasLength(1));
    final result = handoff.apply(preview);
    expect(result.programCreated, isTrue);
    final programs = ProgramRepository(db).programs();
    expect(programs.map((p) => p.name), containsAll(['Old', 'Upper/Lower']));
    // Exact re-apply is refused instead of duplicating.
    expect(() => handoff.apply(preview), throwsStateError);
    expect(ProgramRepository(db).programs(), hasLength(2));
  });

  test('legacy forge.plan.v1 paste still previews and applies', () {
    final preview = handoff.parse(
      jsonEncode({
        'schema': 'forge.plan.v1',
        'program': {
          'name': 'Legacy',
          'days': [
            {
              'weekday': 2,
              'name': 'A',
              'exercises': [
                {
                  'exercise_id': 'bench',
                  'sets': 3,
                  'reps_min': 8,
                  'reps_max': 12,
                },
              ],
            },
          ],
        },
        'nutrition_targets': {
          'kcal': 2400,
          'protein': 150,
          'carbs': 270,
          'fat': 80,
        },
      }),
    );
    expect(preview.kind, AiPreviewKind.program);
    expect(preview.targets?.kcal, 2400);
    handoff.apply(preview);
    expect(
      ProgramRepository(db).programs().map((p) => p.name),
      contains('Legacy'),
    );
    expect(WellnessRepository(db).targets?.protein, 150);
  });

  test('pr goals preview against current PR and merge on apply', () {
    final preview = handoff.parse(
      jsonEncode({
        'schema': 'forge.ai.v1',
        'type': 'pr_goals',
        'summary': '臥推進步穩定',
        'goals': [
          {
            'name': 'Bench press',
            'target_kg': 90,
            'target_reps': 5,
            'note': '慢慢來',
          },
          {'name': 'Moon lift', 'target_kg': 10},
        ],
      }),
    );
    expect(preview.prGoals.first.current?.loadKg, 85);
    expect(preview.resolvedGoals, 1);
    expect(handoff.savedPrGoals(), isEmpty);
    final result = handoff.apply(preview);
    expect(result.goalsSaved, 1);
    expect(handoff.savedPrGoals().single.targetKg, 90);
    // A second reply for another lift keeps the first goal.
    handoff.apply(
      handoff.parse(
        jsonEncode({
          'schema': 'forge.ai.v1',
          'type': 'pr_goals',
          'goals': [
            {'name': 'Squat', 'target_kg': 120},
          ],
        }),
      ),
    );
    expect(handoff.savedPrGoals(), hasLength(2));
  });

  test('bad replies fail friendly and write nothing', () {
    for (final bad in [
      '這週吃雞胸就好',
      '{"schema":"forge.ai.v1","type":"meal_plan","days":[]}',
      '{"schema":"forge.ai.v1","type":"unknown"}',
      '{"schema":"forge.ai.v1","type":"meal_plan","days":[{"weekday":9,"meals":[]}]}',
      '{"schema":"forge.ai.v1","type":"meal_plan","days":[{"weekday":1,"meals":[{"meal":"Brunch","foods":[{"name":"x","kcal":1}]}]}]}',
      '{"schema":"forge.ai.v1","type":"pr_goals","goals":[{"name":"Bench press","target_kg":-5}]}',
      '```json\n{not json}\n```',
    ]) {
      expect(
        () => handoff.parse(bad),
        throwsA(isA<AiParseException>()),
        reason: bad,
      );
    }
    expect(WellnessRepository(db).foods('2026-12-21'), hasLength(1));
    expect(ProgramRepository(db).programs(), isEmpty);
    expect(handoff.savedPrGoals(), isEmpty);
  });
}
