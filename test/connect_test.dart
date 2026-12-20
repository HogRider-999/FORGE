import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';

void main() {
  late ForgeDatabase db;
  setUp(() {
    db = ForgeDatabase.open(':memory:');
    ExerciseRepository(db).save(
      const Exercise(
        id: 'row',
        name: 'Cable row',
        measurement: ExerciseMeasurement.loadReps,
        equipment: 'Cable',
        archived: false,
      ),
    );
  });
  tearDown(() => db.close());
  String plan({String id = 'row', int min = 8, int max = 12}) => jsonEncode({
    'schema': 'forge.plan.v1',
    'program': {
      'name': 'Upper',
      'days': [
        {
          'weekday': 1,
          'name': 'A',
          'exercises': [
            {'exercise_id': id, 'sets': 2, 'reps_min': min, 'reps_max': max},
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
  });
  test('plan is read-only until apply, imported weekly schedule preserves existing program and prevents exact duplicate', () {
    final programs = ProgramRepository(db), repo = ForgeConnectRepository(db);
    programs.createProgram('existing', 'Old', ProgramSchedule.flexible);
    final draft = repo.validatePlan(plan());
    expect(draft.days.single.exercises.single.name, 'Cable row');
    expect(programs.programs().length, 1);
    expect(WellnessRepository(db).targets, isNull);
    repo.applyPlan(plan());
    expect(programs.programs().length, 2);
    final imported = programs.programs().firstWhere((p) => p.name == 'Upper');
    expect(programs.slots(imported.id).single.weekday, 1);
    expect(
      programs
          .templateExercises(programs.templates(imported.id).single.id)
          .single
          .repsLabel,
      '8–12',
    );
    expect(WellnessRepository(db).targets?.kcal, 2400);
    expect(() => repo.applyPlan(plan()), throwsStateError);
  });
  test('invalid exercise or rep targets cannot change database', () {
    final repo = ForgeConnectRepository(db);
    expect(() => repo.applyPlan(plan(id: 'unknown')), throwsFormatException);
    expect(() => repo.applyPlan(plan(min: 10, max: 3)), throwsFormatException);
    expect(ProgramRepository(db).programs(), isEmpty);
    expect(WellnessRepository(db).targets, isNull);
  });
  test('snapshot respects opt-in sections and excludes health notes', () {
    final repo = ForgeConnectRepository(db), wellness = WellnessRepository(db);
    wellness.saveMetrics('2026-12-10', {'weight': 58, 'note': 'private'});
    final no = repo.snapshot(now: DateTime(2026, 12, 11), training: false);
    expect(no.containsKey('workouts'), false);
    expect(no.containsKey('recovery_days'), false);
    expect(no.containsKey('nutrition_days'), false);
    final yes = repo.snapshot(
      now: DateTime(2026, 12, 11),
      training: false,
      recovery: true,
    );
    expect(jsonEncode(yes), isNot(contains('private')));
    expect(jsonEncode(yes), contains('58'));
  });
}
