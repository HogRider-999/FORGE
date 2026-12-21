import 'package:flutter_test/flutter_test.dart';
import 'package:forge/app/app_shell.dart';
import 'package:forge/features/training/presentation/training_workspace.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Training scroll and expansion survive navigation and resume', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final library = ExerciseRepository(db);
    library.ensureBuiltInExercises(traditionalChinese: false);
    final programs = ProgramRepository(db);
    programs.createProgram('program', 'My program', ProgramSchedule.weekly);
    programs.createTemplate('day', 'program', 'Workout');
    programs.addExercise('exercise', 'day', library.list().first.id, 3);
    programs.setWeekly('slot', 'program', DateTime.now().weekday, 'day');
    db.setPreference('selected_training_program', 'program');
    await tester.pumpWidget(
      MaterialApp(
        home: AppShell(
          destinations: [
            ShellDestination(
              label: 'Training',
              icon: Icons.fitness_center,
              page: TrainingWorkspace(database: db),
            ),
            const ShellDestination(
              label: 'Other',
              icon: Icons.home,
              page: Center(child: Text('Other page')),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('View exercises'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('View exercises'));
    await tester.pumpAndSettle();
    final listFinder = find.byKey(
      const PageStorageKey<String>('training-workspace-list'),
    );
    final offset = tester
        .state<ScrollableState>(
          find
              .descendant(of: listFinder, matching: find.byType(Scrollable))
              .first,
        )
        .position
        .pixels;
    await tester.tap(find.text('Other'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Training').last);
    await tester.pumpAndSettle();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump(const Duration(seconds: 5));
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester
          .state<ScrollableState>(
            find
                .descendant(of: listFinder, matching: find.byType(Scrollable))
                .first,
          )
          .position
          .pixels,
      closeTo(offset, 1),
    );
    expect(
      find.descendant(
        of: find.byType(ExpansionTile),
        matching: find.text(library.list().first.name),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
