import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'exercise picker filters by equipment and adds the selected exercise',
    (tester) async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final library = ExerciseRepository(db);
      library.save(
        const Exercise(
          id: 'a',
          name: 'Squat',
          measurement: ExerciseMeasurement.loadReps,
          equipment: 'Barbell',
          archived: false,
        ),
      );
      library.save(
        const Exercise(
          id: 'b',
          name: 'Row',
          measurement: ExerciseMeasurement.loadReps,
          equipment: 'Cable',
          archived: false,
        ),
      );
      final repo = WorkoutRepository(db);
      repo.start('draft', DateTime.now());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: WorkoutPage(database: db)),
        ),
      );
      await tester.ensureVisible(find.text('Add exercise'));
      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.byType(TextField),
        ),
        'cable',
      );
      await tester.pumpAndSettle();
      expect(find.text('Squat'), findsNothing);
      await tester.tap(find.text('Row'));
      await tester.pumpAndSettle();
      expect(repo.exercises('draft').single.exerciseId, 'b');
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('new set copies current exercise values without completion', (
    tester,
  ) async {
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
    repo.start('draft', DateTime.now());
    repo.addExercise('draft', 'item', 'ex');
    repo.addSet(
      'item',
      const WorkoutSet(id: 'one', loadKg: 40, repetitions: 8, completed: true),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WorkoutPage(database: db)),
      ),
    );
    await tester.ensureVisible(find.text('Add set'));
    await tester.tap(find.text('Add set'));
    await tester.pumpAndSettle();
    expect(find.text('40.0'), findsWidgets);
    expect(find.text('8'), findsWidgets);
    await tester.tap(find.byTooltip('Increase Load (kg)'));
    await tester.tap(find.byTooltip('Decrease Repetitions'));
    expect(find.text('40.5'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repo.sets('item').last.loadKg, 40.5);
    expect(repo.sets('item').last.repetitions, 7);
    expect(repo.sets('item').last.completed, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('discarding a draft requires confirmation', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WorkoutRepository(db);
    repo.start('draft', DateTime.now());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WorkoutPage(database: db)),
      ),
    );
    await tester.ensureVisible(find.text('Discard workout'));
    await tester.tap(find.text('Discard workout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.active()!.id, 'draft');
    await tester.tap(find.text('Discard workout'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Discard workout'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.active(), isNull);
    expect(repo.history(), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('removing a set requires confirmation', (tester) async {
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
    repo.start('draft', DateTime.now());
    repo.addExercise('draft', 'item', 'ex');
    repo.addSet(
      'item',
      const WorkoutSet(id: 'set', loadKg: 10, repetitions: 5, completed: true),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WorkoutPage(database: db)),
      ),
    );
    await tester.ensureVisible(find.byTooltip('More actions').last);
    await tester.tap(find.byTooltip('More actions').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.sets('item').length, 1);
    await tester.tap(find.byTooltip('More actions').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Remove'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.sets('item'), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('logs a set and resumes the persisted draft', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    ExerciseRepository(db).save(
      const Exercise(
        id: 'squat',
        name: 'Squat',
        measurement: ExerciseMeasurement.loadReps,
        equipment: 'Barbell',
        archived: false,
      ),
    );
    Widget app() => MaterialApp(
      home: Scaffold(body: WorkoutPage(database: db)),
    );
    await tester.pumpWidget(app());
    await tester.tap(find.text('Start workout'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Draft note');
    await tester.tap(find.text('Add exercise'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Squat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add set'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '50');
    await tester.enterText(find.byType(TextFormField).at(1), '8');
    await tester.tap(find.byType(SwitchListTile));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('50.0'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    final repo = WorkoutRepository(db);
    expect(repo.active()!.note, 'Draft note');
    final sessionId = repo.active()!.id;
    final exerciseId = repo.exercises(sessionId).single.id;
    expect(repo.sets(exerciseId).single.completed, isTrue);
    await tester.ensureVisible(find.text('Start rest timer').first);
    await tester.tap(find.text('Start rest timer').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, '120');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Start rest timer'),
      ),
    );
    await tester.pumpAndSettle();
    expect(db.preference('rest_default:squat'), '120');
    expect(find.textContaining('Rest remaining'), findsOneWidget);
    for (final label in ['Focus', 'Mixed', 'Table']) {
      await tester.ensureVisible(
        find.byType(DropdownButtonFormField<WorkoutView>),
      );
      await tester.tap(find.byType(DropdownButtonFormField<WorkoutView>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
      expect(repo.active()!.id, sessionId);
      expect(repo.sets(exerciseId).length, 1);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('50.0'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    expect(find.text('Draft note'), findsOneWidget);
    expect(find.textContaining('Rest remaining'), findsOneWidget);
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish workout'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Finish workout'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.active(), isNull);
    expect(repo.history().length, 1);
    await tester.tap(find.text('Workout history'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('Squat'), findsOneWidget);
    expect(find.text('50.0 kg · 8 reps'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
