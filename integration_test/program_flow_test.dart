import 'package:forge/features/training/presentation/training_workspace.dart';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/program_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('weekly program creates scheduled workout and restores', (
    tester,
  ) async {
    final root = await getApplicationSupportDirectory();
    final dir = await Directory(root.path).createTemp('forge_program_flow_');
    final db = ForgeDatabase.open(p.join(dir.path, 'data.sqlite'));
    try {
      ExerciseRepository(db).save(
        const Exercise(
          id: 'test-exercise',
          name: 'Test squat',
          measurement: ExerciseMeasurement.loadReps,
          equipment: '',
          archived: false,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ProgramPage(database: db)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add program'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Test program');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Test day');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test squat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add 1 exercises'));
      await tester.pumpAndSettle();
      expect(
        ProgramRepository(db).templateExercises(
          ProgramRepository(db)
              .templates(ProgramRepository(db).programs().single.id)
              .single
              .id,
        ),
        hasLength(1),
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Schedule'));
      await tester.pumpAndSettle();
      const days = [
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday',
      ];
      final today = days[DateTime.now().weekday - 1];
      await tester.scrollUntilVisible(
        find.text(today),
        -300,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.text(today));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(SimpleDialog),
          matching: find.text('Test day'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TrainingWorkspace(database: db)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Start workout'));
      await tester.tap(find.text('Start workout'));
      await tester.pumpAndSettle();
      final session = WorkoutRepository(db).active()!;
      expect(session.programName, 'Test program');
      expect(session.templateName, 'Test day');
      final exercise = WorkoutRepository(db).exercises(session.id).single;
      expect(WorkoutRepository(db).sets(exercise.id).length, 3);
      final archive = BackupExporter(db).export(createdAt: DateTime.now());
      final clean = ForgeDatabase.open(p.join(dir.path, 'clean.sqlite'));
      await BackupRestorer(clean).replace(
        archive,
        confirmed: true,
        safetyDirectory: dir,
        now: DateTime.now(),
      );
      expect(ProgramRepository(clean).programs().single.name, 'Test program');
      expect(WorkoutRepository(clean).active()!.templateName, 'Test day');
      clean.close();
      await tester.pumpWidget(const SizedBox.shrink());
    } finally {
      db.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });
}
