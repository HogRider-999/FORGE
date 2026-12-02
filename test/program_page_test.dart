import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/program_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('create weekly program, template, schedule and start workout', (
    tester,
  ) async {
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
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ProgramPage(database: db)),
      ),
    );
    await tester.tap(find.text('Add program'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Strength');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Strength'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Add template'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add template'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Leg day');
    await tester.enterText(find.byType(TextFormField).last, 'Template note');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Leg day'));
    await tester.tap(find.text('Leg day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add exercise'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Squat'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Monday'),
      -300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monday'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text('Leg day'),
      ),
    );
    await tester.pumpAndSettle();
    final program = ProgramRepository(db).programs().single;
    expect(ProgramRepository(db).slots(program.id).single.weekday, 1);
    await tester.scrollUntilVisible(
      find.byTooltip('Start workout from template'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Start workout from template'));
    await tester.pumpAndSettle();
    final workouts = WorkoutRepository(db);
    final active = workouts.active()!;
    expect(active.templateName, 'Leg day');
    expect(active.note, 'Template note');
    expect(workouts.sets(workouts.exercises(active.id).single.id).length, 3);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
