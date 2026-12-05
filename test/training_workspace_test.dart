import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/training_workspace.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'empty training workspace offers program and empty workout actions',
    (tester) async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TrainingWorkspace(database: db)),
        ),
      );
      expect(find.text('Build your first program'), findsOneWidget);
      await tester.tap(find.text('Add program'));
      await tester.pumpAndSettle();
      expect(find.text('No programs yet.'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Start empty workout'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Start empty workout'));
      await tester.pumpAndSettle();
      expect(WorkoutRepository(db).active(), isNotNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets('scheduled workout opens and resumes its persisted session', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final programs = ProgramRepository(db);
    programs.createProgram('p', 'Strength', ProgramSchedule.weekly);
    programs.createTemplate('t', 'p', 'Leg day');
    programs.setWeekly('s', 'p', DateTime.now().weekday, 't');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TrainingWorkspace(database: db)),
      ),
    );
    await tester.tap(find.byTooltip('Start scheduled workout'));
    await tester.pumpAndSettle();
    final id = WorkoutRepository(db).active()!.id;
    expect(WorkoutRepository(db).active()!.templateName, 'Leg day');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume workout'));
    await tester.pumpAndSettle();
    expect(WorkoutRepository(db).active()!.id, id);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
