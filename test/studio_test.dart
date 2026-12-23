import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/exercise_assets.dart';
import 'package:forge/features/training/presentation/training_workspace.dart';
import 'package:forge/features/training/application/workout_controller.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Every mapped ID and all 64 case-sensitive asset paths exist', () {
    final ids = ExerciseRepository.movements.map((m) => m.$1).toSet();
    expect(ids.length, ExerciseRepository.catalogSize);
    expect(ids.containsAll(exerciseAssets.keys), isTrue);
    final files = Directory('assets/exercise_icons')
        .listSync()
        .map((e) => e.uri.pathSegments.last)
        .toSet();
    expect(files, {
      for (final k in exerciseAssets.values) '$k.png',
      for (final g in [
        'barbell',
        'dumbbell',
        'machine',
        'kettlebell',
        'bodyweight',
        'cable',
        'band',
      ])
        'generic_$g.png',
    });
  });
  testWidgets(
    'Chinese query finds English exercise, assigns reps, undo preserves order',
    (tester) async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final repo = ProgramRepository(db);
      ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: false);
      repo.createProgram('p', 'Weekly', ProgramSchedule.weekly);
      repo.createTemplate('d', 'p', 'Destination');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TrainingWorkspace(database: db)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byType(TextField),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(find.byType(TextField), '深蹲');
      await tester.pumpAndSettle();
      final add = find.byIcon(Icons.add_circle_outline).first;
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Destination').last);
      await tester.pumpAndSettle();
      for (final (i, v) in ['4', '6', '9'].indexed) {
        await tester.enterText(find.byType(TextFormField).at(i), v);
      }
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final row = repo.templateExercises('d').single;
      expect(row.targetSets, 4);
      expect(row.targetRepsMin, 6);
      expect(row.targetRepsMax, 9);
      repo.addExercise('other', 'd', ExerciseRepository.movements[1].$1, 3);
      repo.removeTemplateExercise('d', row.id);
      repo.restoreExercise('d', row, 0);
      expect(repo.templateExercises('d').first.id, row.id);
      expect(find.text('深蹲'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Tap and hold extend paused rest once, keep default and remove expired timer',
    (tester) async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final r = WorkoutRepository(db);
      final c = WorkoutController(db);
      addTearDown(c.dispose);
      ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: false);
      final eid = ExerciseRepository.movements.first.$1;
      r.start('session', DateTime.now());
      r.addExercise('session', 'ex', eid);
      c.startRest('session', eid, 30);
      c.pauseRest('session');
      final base = c.restRemaining('session')!;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WorkoutPage(database: db)),
        ),
      );
      final extend = find.byKey(const ValueKey('rest_extend'));
      await tester.tap(extend);
      await tester.pump();
      await tester.longPress(extend);
      await tester.pump();
      expect(c.restRemaining('session'), base + const Duration(seconds: 70));
      expect(c.restTarget('session'), 30);
      expect(db.preference('rest_default:$eid'), '30');
      await tester.pumpWidget(const SizedBox.shrink());
      c.resumeRest(
        'session',
        now: DateTime.now().subtract(const Duration(minutes: 5)),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WorkoutPage(database: db)),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const ValueKey('rest_extend')), findsNothing);
      expect(c.restRemaining('session'), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test('duplicate exercise/day and batch set adjustment keep order', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    ExerciseRepository(db).save(
      const Exercise(
        id: 'e',
        name: 'Bench press',
        measurement: ExerciseMeasurement.loadReps,
        equipment: 'Barbell',
        archived: false,
        muscle: 'Chest',
      ),
    );
    final repo = ProgramRepository(db);
    repo.createProgram('p', 'Weekly', ProgramSchedule.weekly);
    repo.createTemplate('d1', 'p', 'Upper A');
    repo.createTemplate('d2', 'p', 'Lower');
    repo.addExercise('i1', 'd1', 'e', 3, minReps: 6, maxReps: 8);
    repo.duplicateTemplateExercise('d1', 'i1', 'i2');
    expect(repo.templateExercises('d1').map((e) => e.id), ['i1', 'i2']);
    repo.adjustAllTargetSets('d1', 1);
    expect(repo.templateExercises('d1').map((e) => e.targetSets), [4, 4]);
    repo.adjustAllTargetSets('d1', -10);
    expect(repo.templateExercises('d1').map((e) => e.targetSets), [1, 1]);
    repo.duplicateTemplate('p', 'd1', 'd1copy', 'Upper A (copy)');
    expect(repo.templates('p').map((t) => t.id), ['d1', 'd1copy', 'd2']);
    expect(repo.templateExercises('d1copy'), hasLength(2));
  });
}
