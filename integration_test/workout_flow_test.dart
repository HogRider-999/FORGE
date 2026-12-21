import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:forge/features/training/presentation/training_workspace.dart';
import 'package:forge/features/training/presentation/exercise_page.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('offline workout draft survives restart and exports', (
    tester,
  ) async {
    final root = await getApplicationSupportDirectory();
    final dir = await Directory(root.path).createTemp('forge_flow_');
    final path = p.join(dir.path, 'training.sqlite');
    try {
      var db = ForgeDatabase.open(path);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: ExercisePage(database: db)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Test squat');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      db.setPreference('workout_view', 'table');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TrainingWorkspace(database: db)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Start empty workout'));
      await tester.tap(find.text('Start empty workout'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Workout notes'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Test note');
      Navigator.pop(tester.element(find.byType(TextField).first));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Add exercise'));
      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Test squat'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Add set'));
      await tester.tap(find.text('Add set'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '40');
      await tester.pump();
      await tester.enterText(find.byType(TextField).at(1), '8');
      await tester.pump();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Not completed').first);
      await tester.pumpAndSettle();
      final repo = WorkoutRepository(db);
      expect(
        repo.sets(repo.exercises(repo.active()!.id).single.id).single.completed,
        isTrue,
      );
      final id = repo.active()!.id;
      final exerciseId = repo.exercises(id).single.id;
      for (final mode in ['Focus', 'Mixed', 'Table']) {
        await tester.ensureVisible(find.byType(PopupMenuButton<WorkoutView>));
        await tester.tap(find.byType(PopupMenuButton<WorkoutView>));
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(CheckedPopupMenuItem<WorkoutView>, mode),
        );
        await tester.pumpAndSettle();
        expect(repo.active()!.id, id);
        expect(db.preference('workout_view'), mode.toLowerCase());
      }
      await tester.pumpWidget(const SizedBox.shrink());
      db.close();
      db = ForgeDatabase.open(path);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TrainingWorkspace(database: db)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resume workout'));
      await tester.pumpAndSettle();
      expect(WorkoutRepository(db).active()!.note, 'Test note');
      expect(WorkoutRepository(db).sets(exerciseId).single.repetitions, 8);
      await tester.ensureVisible(find.text('Finish'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Save & finish'),
        ),
      );
      await tester.pumpAndSettle();
      expect(WorkoutRepository(db).history().single.id, id);
      await tester.pumpWidget(
        MaterialApp(
          home: WorkoutRecordPage(
            workouts: WorkoutRepository(db),
            session: WorkoutRepository(db).history().single,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Workout notes'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Corrected note');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(WorkoutRepository(db).history().single.note, 'Corrected note');
      final archive = BackupExporter(db).export(createdAt: DateTime.now());
      final clean = ForgeDatabase.open(p.join(dir.path, 'clean.sqlite'));
      await BackupRestorer(clean).replace(
        archive,
        confirmed: true,
        safetyDirectory: dir,
        now: DateTime.now(),
      );
      expect(WorkoutRepository(clean).history().single.id, id);
      expect(WorkoutRepository(clean).sets(exerciseId).single.repetitions, 8);
      clean.close();
      await tester.pumpWidget(const SizedBox.shrink());
      db.close();
    } finally {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });
}
