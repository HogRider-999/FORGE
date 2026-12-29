import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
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
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: Scaffold(body: child),
);

Exercise _ex(String id, String name, {bool archived = false}) => Exercise(
  id: id,
  name: name,
  measurement: ExerciseMeasurement.loadReps,
  equipment: 'Barbell',
  archived: archived,
  muscle: 'Chest',
  favorite: false,
);

/// Finished workout: bench (warm-up + 3 working sets 8/8/7), an exercise
/// archived afterwards, and one exercise with no sets at all.
ForgeDatabase _finishedDb({bool withProgram = true}) {
  final db = ForgeDatabase.open(':memory:');
  final exercises = ExerciseRepository(db);
  exercises.save(_ex('my-bench', 'Bench press'));
  exercises.save(_ex('my-old', 'Old lift'));
  exercises.save(_ex('my-fly', 'Cable fly'));
  if (withProgram) {
    ProgramRepository(db)
        .createProgram('p_main', 'Main plan', ProgramSchedule.flexible);
  }
  final workouts = WorkoutRepository(db);
  final now = DateTime.now().toUtc();
  workouts.start('w_done', now.subtract(const Duration(hours: 2)));
  workouts.addExercise('w_done', 'se_bench', 'my-bench');
  workouts.addSet(
    'se_bench',
    const WorkoutSet(
      id: 's_warm',
      loadKg: 20,
      repetitions: 10,
      completed: true,
      type: TrainingSetType.warmup,
    ),
  );
  for (final (i, reps) in [8, 8, 7].indexed) {
    workouts.addSet(
      'se_bench',
      WorkoutSet(
        id: 's_work$i',
        loadKg: 60,
        repetitions: reps,
        completed: true,
      ),
    );
  }
  workouts.addExercise('w_done', 'se_old', 'my-old');
  workouts.addSet(
    'se_old',
    const WorkoutSet(id: 's_old', loadKg: 10, repetitions: 5, completed: true),
  );
  workouts.addExercise('w_done', 'se_fly', 'my-fly');
  workouts.finish('w_done', now.subtract(const Duration(hours: 1)));
  exercises.save(_ex('my-old', 'Old lift', archived: true));
  return db;
}

void main() {
  testWidgets(
    'history detail saves workout as template, skipping archived (zh 320/1.6)',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = _finishedDb();
      addTearDown(db.close);
      final session = WorkoutRepository(db).history().single;

      await tester.pumpWidget(
        _harness(
          WorkoutRecordPage(workouts: WorkoutRepository(db), session: session),
          locale: _zh,
          textScale: 1.6,
        ),
      );
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const ValueKey('save_as_template')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('save_as_template')));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('存為範本'), findsWidgets);
      expect(find.textContaining('會略過 1 個已封存的動作'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('save_template_name')),
        '推日',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('save_template_confirm')),
      );
      await tester.tap(find.byKey(const ValueKey('save_template_confirm')));
      await tester.pump(const Duration(milliseconds: 500));

      final programs = ProgramRepository(db);
      final templates = programs.templates('p_main');
      expect(templates, hasLength(1));
      expect(templates.single.name, '推日');
      final items = programs.templateExercises(templates.single.id);
      expect(items, hasLength(1));
      expect(items.single.exerciseId, 'my-bench');
      // Warm-up does not count; rep target comes from the working sets.
      expect(items.single.targetSets, 3);
      expect(items.single.targetRepsMin, 7);
      expect(items.single.targetRepsMax, 8);
      expect(find.text('範本已儲存'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('save as template without a program explains what to do first', (
    tester,
  ) async {
    final db = _finishedDb(withProgram: false);
    addTearDown(db.close);
    final session = WorkoutRepository(db).history().single;

    await tester.pumpWidget(
      _harness(
        WorkoutRecordPage(workouts: WorkoutRepository(db), session: session),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save_as_template')));
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text('Create a program first, then save this as its template.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('finish summary offers save as template before finishing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    ExerciseRepository(db).save(_ex('my-bench', 'Bench press'));
    ProgramRepository(db)
        .createProgram('p_main', 'Main plan', ProgramSchedule.flexible);
    final workouts = WorkoutRepository(db);
    workouts.start(
      'w_active',
      DateTime.now().toUtc().subtract(const Duration(minutes: 30)),
    );
    workouts.addExercise('w_active', 'se_bench', 'my-bench');
    workouts.addSet(
      'se_bench',
      const WorkoutSet(
        id: 's_done',
        loadKg: 60,
        repetitions: 8,
        completed: true,
      ),
    );

    await tester.pumpWidget(
      _harness(WorkoutPage(database: db), locale: _zh, textScale: 1.6),
    );
    await tester.pump();
    await tester.tap(find.text('結束'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.byKey(const ValueKey('save_as_template')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('save_as_template')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const ValueKey('save_template_confirm')));
    await tester.pump(const Duration(milliseconds: 500));

    final templates = ProgramRepository(db).templates('p_main');
    expect(templates, hasLength(1));
    expect(find.text('範本已儲存'), findsOneWidget);
    // Still in the summary: saving a template does not finish the workout.
    expect(find.text('儲存並結束'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('duplicate this set copies it below as a pending set, undoable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    ExerciseRepository(db).save(_ex('my-bench', 'Bench press'));
    final workouts = WorkoutRepository(db);
    workouts.start(
      'w_active',
      DateTime.now().toUtc().subtract(const Duration(minutes: 30)),
    );
    workouts.addExercise('w_active', 'se_bench', 'my-bench');
    workouts.addSet(
      'se_bench',
      const WorkoutSet(
        id: 's_top',
        loadKg: 60,
        repetitions: 8,
        completed: true,
        rpe: 8,
        failure: true,
        note: 'grindy',
      ),
    );
    workouts.addSet(
      'se_bench',
      const WorkoutSet(id: 's_back', loadKg: 50, repetitions: 10),
    );

    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();
    // Menus: tools, exercise card, then one per set.
    final menu = find.byTooltip('More actions').at(2);
    await tester.ensureVisible(menu);
    await tester.pump();
    await tester.tap(menu);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(find.text('Duplicate this set'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Duplicate this set'));
    await tester.pump(const Duration(milliseconds: 500));

    var sets = workouts.sets('se_bench');
    expect(sets, hasLength(3));
    expect(sets[0].id, 's_top');
    expect(sets[1].loadKg, 60);
    expect(sets[1].repetitions, 8);
    expect(sets[1].completed, isFalse);
    expect(sets[1].rpe, isNull);
    expect(sets[1].failure, isFalse);
    expect(sets[1].note, isEmpty);
    expect(sets[2].id, 's_back');
    expect(find.text('Set copied below'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 800));
    await tester.ensureVisible(find.text('Undo'));
    await tester.pump();
    await tester.tap(find.text('Undo'));
    await tester.pump(const Duration(milliseconds: 500));
    sets = workouts.sets('se_bench');
    expect(sets.map((s) => s.id), ['s_top', 's_back']);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
