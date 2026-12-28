import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/application/warmup_plan.dart';
import 'package:forge/features/training/presentation/exercise_page.dart';
import 'package:forge/features/training/presentation/exercise_picker.dart';
import 'package:forge/features/training/presentation/program_page.dart';
import 'package:forge/features/training/presentation/warmup_sheet.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _harness(
  Widget child, {
  Locale locale = const Locale('en'),
  double textScale = 1,
}) => MaterialApp(
  locale: locale,
  supportedLocales: const [Locale('en'), _zh],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  builder: (context, inner) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: inner!,
  ),
  home: Scaffold(body: child),
);

/// Bench press with a finished 60 kg × 8 set in history, plus an active
/// workout whose first set is still empty.
ForgeDatabase _seeded({bool activeSet = true}) {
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
  workouts.start('old', DateTime.utc(2026, 12, 20, 10));
  workouts.addExercise('old', 'se_old', 'bench');
  workouts.addSet(
    'se_old',
    const WorkoutSet(id: 's_old', loadKg: 60, repetitions: 8, completed: true),
  );
  workouts.finish('old', DateTime.utc(2026, 12, 20, 11));
  workouts.start('now', DateTime.now().toUtc());
  workouts.addExercise('now', 'se_now', 'bench');
  if (activeSet) {
    workouts.addSet('se_now', const WorkoutSet(id: 's1'));
    workouts.addSet(
      'se_now',
      const WorkoutSet(id: 's2', loadKg: 65, repetitions: 6),
    );
  }
  return db;
}

/// WorkoutPage rebuilds every second; settle with fixed pumps instead.
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('checking an empty set copies last time and completes it', (
    tester,
  ) async {
    final db = _seeded();
    addTearDown(db.close);
    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();

    final check = find.byTooltip('Mark Set 1 complete').first;
    expect(tester.getSize(check).width, greaterThanOrEqualTo(44));
    expect(tester.getSize(check).height, greaterThanOrEqualTo(44));
    await tester.tap(check);
    await tester.pump();

    expect(find.byType(AlertDialog), findsNothing);
    final set = WorkoutRepository(db).sets('se_now').first;
    expect(set.completed, isTrue);
    expect(set.loadKg, 60);
    expect(set.repetitions, 8);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('tapping the previous result fills without completing', (
    tester,
  ) async {
    final db = _seeded();
    addTearDown(db.close);
    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();

    await tester.tap(find.bySemanticsLabel(RegExp('Use previous values')));
    await tester.pump();

    final set = WorkoutRepository(db).sets('se_now').first;
    expect(set.completed, isFalse);
    expect(set.loadKg, 60);
    expect(set.repetitions, 8);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('swiping a set deletes it and Undo restores it in place', (
    tester,
  ) async {
    final db = _seeded();
    addTearDown(db.close);
    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();

    final row = find.byKey(const ValueKey('set-row-s1'));
    await tester.dragFrom(
      tester.getTopLeft(row) + const Offset(12, 24),
      const Offset(-500, 0),
    );
    await _frames(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(WorkoutRepository(db).sets('se_now').map((s) => s.id), ['s2']);

    await tester.tap(find.text('Undo'));
    await _frames(tester);
    expect(WorkoutRepository(db).sets('se_now').map((s) => s.id), ['s1', 's2']);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('adding an exercise starts with a prefilled first set', (
    tester,
  ) async {
    final db = _seeded(activeSet: false);
    // Remove the seeded exercise so the picker path adds it fresh.
    WorkoutRepository(db).removeExercise('now', 'se_now');
    addTearDown(db.close);
    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();

    await tester.tap(find.text('Add exercise'));
    await _frames(tester);
    await tester.tap(find.text('Bench press'));
    await _frames(tester);

    final exercise = WorkoutRepository(db).exercises('now').single;
    final sets = WorkoutRepository(db).sets(exercise.id);
    expect(sets, hasLength(1));
    expect(sets.single.loadKg, 60);
    expect(sets.single.repetitions, 8);
    expect(sets.single.completed, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('rest presets start the timer in one tap', (tester) async {
    final db = _seeded();
    addTearDown(db.close);
    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();

    await tester.tap(find.byIcon(Icons.timer_outlined).first);
    await _frames(tester);
    await tester.tap(find.widgetWithText(ActionChip, '90s'));
    await _frames(tester);
    expect(find.text('RESTING'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('picker search clears instantly and chips are 44dp', (
    tester,
  ) async {
    Exercise ex(String id, String name, String muscle) => Exercise(
      id: id,
      name: name,
      measurement: ExerciseMeasurement.loadReps,
      equipment: 'Barbell',
      archived: false,
      muscle: muscle,
    );
    await tester.pumpWidget(
      _harness(
        ExercisePicker(
          exercises: [
            ex('bench', 'Bench Press', 'Chest'),
            ex('squat', 'Squat', 'Legs'),
          ],
        ),
      ),
    );
    await tester.pump();
    final chip = find.widgetWithText(ChoiceChip, 'All muscles');
    expect(tester.getSize(chip).height, greaterThanOrEqualTo(44));

    await tester.enterText(find.byType(TextField), 'bench');
    await tester.pump();
    expect(find.text('Squat'), findsNothing);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(find.text('Squat'), findsOneWidget);

    await tester.tap(find.text('Bench Press'));
    await tester.pump();
    expect(find.text('Add 1 exercise'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('swiping a library exercise archives it with Undo', (
    tester,
  ) async {
    final db = _seeded();
    addTearDown(db.close);
    await tester.pumpWidget(_harness(ExercisePage(database: db)));
    await tester.pump();
    expect(find.text('Bench press'), findsOneWidget);

    final row = find.byKey(const ValueKey('exercise-bench'));
    await tester.dragFrom(tester.getCenter(row), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(ExerciseRepository(db).list(), isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(ExerciseRepository(db).list().single.id, 'bench');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('day editor swipe deletes without a dialog, Undo restores', (
    tester,
  ) async {
    final db = _seeded();
    addTearDown(db.close);
    final programs = ProgramRepository(db);
    programs.createProgram('p', 'Weekly', ProgramSchedule.weekly);
    programs.createTemplate('d', 'p', 'Push');
    programs.addExercise('item1', 'd', 'bench', 3);

    await tester.pumpWidget(
      _harness(ForgeDayEditor(database: db, programId: 'p', templateId: 'd')),
    );
    await tester.pump();
    final row = find.byType(Dismissible).first;
    await tester.dragFrom(
      tester.getCenter(row) + const Offset(160, 0),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(programs.templateExercises('d'), isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(programs.templateExercises('d').single.id, 'item1');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('target reps range chip fills both ends', (tester) async {
    (String, int, int?, int?)? result;
    await tester.pumpWidget(
      _harness(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<(String, int, int?, int?)>(
                context: context,
                builder: (_) => const TrainingTargetsDialog(
                  existing: TemplateExercise(
                    id: 'te1',
                    exerciseId: 'bench',
                    name: 'Bench Press',
                    targetSets: 3,
                    archived: false,
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '8–12'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result?.$3, 8);
    expect(result?.$4, 12);
  });

  testWidgets('warm-up sheet is localized and inserts in one tap', (
    tester,
  ) async {
    List<WarmupLoad>? rows;
    await tester.pumpWidget(
      _harness(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              rows = await showWarmupPlanner(
                context,
                exerciseName: 'Bench press',
                workingKg: 60,
                minimumKg: 20,
                incrementKg: 2.5,
              );
            },
            child: const Text('open'),
          ),
        ),
        locale: _zh,
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, '標準'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Standard'), findsNothing);
    await tester.tap(find.textContaining('插入'));
    await tester.pumpAndSettle();
    expect(rows, hasLength(3));
  });

  testWidgets('workout and picker fit 320px at 1.6x text', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = _seeded();
    addTearDown(db.close);

    await tester.pumpWidget(
      _harness(WorkoutPage(database: db), textScale: 1.6),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());

    await tester.pumpWidget(
      _harness(
        ExercisePicker(exercises: ExerciseRepository(db).list()),
        textScale: 1.6,
        locale: _zh,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
