import 'dart:ui' show Tristate;

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/app/app_shell.dart';
import 'package:forge/features/training/presentation/equipment_icon.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _harness(Widget child, {Locale locale = const Locale('en')}) =>
    MaterialApp(
      locale: locale,
      supportedLocales: const [Locale('en'), _zh],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: child),
    );

/// Active workout: bench press with two pending sets, no rest timer.
ForgeDatabase _seeded({bool withSets = true}) {
  final db = ForgeDatabase.open(':memory:');
  db.setPreference('auto_rest', 'false');
  db.setPreference('haptic_enabled', 'false');
  db.setPreference('first_workout_hint_dismissed', 'true');
  ExerciseRepository(db).save(
    const Exercise(
      id: 'bench',
      name: 'Bench press',
      measurement: ExerciseMeasurement.loadReps,
      equipment: 'Barbell',
      archived: false,
      muscle: 'Chest',
    ),
  );
  final workouts = WorkoutRepository(db);
  workouts.start('now', DateTime.now().toUtc());
  workouts.addExercise('now', 'se_now', 'bench');
  if (withSets) {
    workouts.addSet(
      'se_now',
      const WorkoutSet(id: 's1', loadKg: 60, repetitions: 8),
    );
    workouts.addSet(
      'se_now',
      const WorkoutSet(id: 's2', loadKg: 65, repetitions: 6),
    );
  }
  return db;
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('bottom navigation exposes label, selected state and tap', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    _phone(tester);
    await tester.pumpWidget(
      _harness(
        const AppShell(
          destinations: [
            ShellDestination(
              label: 'Today',
              icon: Icons.home_outlined,
              page: Text('home page'),
            ),
            ShellDestination(
              label: 'Training',
              icon: Icons.fitness_center,
              page: Text('training page'),
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    final today = tester.getSemantics(find.bySemanticsLabel('Today'));
    expect(today.flagsCollection.isSelected, Tristate.isTrue);
    expect(today.flagsCollection.isButton, isTrue);
    final training = tester.getSemantics(find.bySemanticsLabel('Training'));
    expect(training.flagsCollection.isSelected, Tristate.isFalse);
    expect(training.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    await tester.tap(find.bySemanticsLabel('Training'));
    await tester.pump();
    expect(find.text('training page'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('exercise icons decode near display size', (tester) async {
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_harness(const ExerciseIcon('Barbell', size: 32)));
    await tester.pump();
    final image = tester.widget<Image>(find.byType(Image));
    // 256px asset shown at 32 logical px on a 3x display.
    final resized = image.image as ResizeImage;
    expect(resized.width, 96);
    expect(resized.height, 96);
  });

  testWidgets('quick RPE chips save, clear, and survive completing the set', (
    tester,
  ) async {
    final db = _seeded();
    addTearDown(db.close);
    _phone(tester);
    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();

    // The complete button names its set instead of a bare state word.
    expect(find.byTooltip('Mark Set 1 complete'), findsOneWidget);
    expect(find.byTooltip('Mark Set 2 complete'), findsOneWidget);

    final rpe8 = find.bySemanticsLabel('RPE 8 — how hard this set felt');
    await tester.ensureVisible(rpe8);
    await tester.tap(rpe8);
    await tester.pump();
    expect(WorkoutRepository(db).sets('se_now').first.rpe, 8);

    // Tapping the selected value again clears it.
    await tester.tap(rpe8);
    await tester.pump();
    expect(WorkoutRepository(db).sets('se_now').first.rpe, isNull);

    final rpe9 = find.bySemanticsLabel('RPE 9 — how hard this set felt');
    await tester.tap(rpe9);
    await tester.pump();
    await tester.ensureVisible(find.byTooltip('Mark Set 1 complete'));
    await tester.tap(find.byTooltip('Mark Set 1 complete'));
    await tester.pump();

    final set = WorkoutRepository(db).sets('se_now').first;
    expect(set.completed, isTrue);
    expect(set.rpe, 9);
    expect(find.byTooltip('Set 1 completed — tap to undo'), findsOneWidget);
    // Recorded RPE stays visible on the completed row.
    expect(find.text('RPE 9'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('complete-set and RPE labels are localized (zh)', (tester) async {
    final db = _seeded();
    addTearDown(db.close);
    _phone(tester);
    await tester.pumpWidget(_harness(WorkoutPage(database: db), locale: _zh));
    await tester.pump();
    expect(find.byTooltip('標記第 1 組完成'), findsOneWidget);
    expect(find.bySemanticsLabel('RPE 8 — 這組的吃力程度'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('exercise with no sets explains the next action', (tester) async {
    final db = _seeded(withSets: false);
    addTearDown(db.close);
    _phone(tester);
    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();
    expect(
      find.text('No sets yet — add your first set below.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
