import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/exercise_picker.dart';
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

Exercise _ex(String id, String name, {bool favorite = false}) => Exercise(
  id: id,
  name: name,
  measurement: ExerciseMeasurement.loadReps,
  equipment: 'Barbell',
  archived: false,
  muscle: 'Chest',
  favorite: favorite,
);

/// Active workout: bench 1 done + 2 pending, fly added with no sets.
ForgeDatabase _pendingDb() {
  final db = ForgeDatabase.open(':memory:');
  final exercises = ExerciseRepository(db);
  exercises.save(_ex('my-bench', 'Bench press'));
  exercises.save(_ex('my-fly', 'Cable fly'));
  final workouts = WorkoutRepository(db);
  workouts.start(
    'w_active',
    DateTime.now().toUtc().subtract(const Duration(minutes: 30)),
  );
  workouts.addExercise('w_active', 'se_bench', 'my-bench');
  workouts.addSet(
    'se_bench',
    const WorkoutSet(id: 's_done', loadKg: 60, repetitions: 8, completed: true),
  );
  workouts.addSet(
    'se_bench',
    const WorkoutSet(id: 's_left1', loadKg: 60, repetitions: 8),
  );
  workouts.addSet(
    'se_bench',
    const WorkoutSet(id: 's_left2', loadKg: 60, repetitions: 8),
  );
  workouts.addExercise('w_active', 'se_fly', 'my-fly');
  return db;
}

void main() {
  testWidgets('picker leads with recent exercises in recency order', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        ExercisePicker(
          exercises: [
            _ex('alpha', 'Alpha Press', favorite: true),
            _ex('beta', 'Beta Fly'),
            _ex('middle', 'Middle Squat'),
            _ex('zebra', 'Zebra Row'),
          ],
          // Newest first, as recentExerciseIds returns them.
          recent: const {'zebra', 'middle'},
        ),
      ),
    );
    await tester.pump();

    double top(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(top('Zebra Row'), lessThan(top('Middle Squat')));
    expect(top('Middle Squat'), lessThan(top('Alpha Press')));
    expect(top('Alpha Press'), lessThan(top('Beta Fly')));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('picker search prefix match still beats recent', (tester) async {
    await tester.pumpWidget(
      _harness(
        ExercisePicker(
          exercises: [
            _ex('row-alpha', 'Row Alpha'),
            _ex('alpha-row', 'Alpha Row'),
          ],
          recent: const {'row-alpha'},
        ),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pump();

    expect(
      tester.getTopLeft(find.text('Alpha Row')).dy,
      lessThan(tester.getTopLeft(find.text('Row Alpha')).dy),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('finish summary names unfinished sets before saving', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = _pendingDb();
    addTearDown(db.close);

    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();
    await tester.tap(find.text('Finish'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('2 sets not done yet: '), findsOneWidget);
    expect(find.text('Bench press (2) · Cable fly'), findsOneWidget);
    expect(find.text('Save & finish'), findsNothing);
    expect(find.text('Finish anyway'), findsOneWidget);

    // Backing out keeps the workout running.
    await tester.tap(find.text('Keep training'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Workout summary'), findsNothing);
    expect(find.text('Finish'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('finish summary is unchanged when every set is done', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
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
        id: 's_done',
        loadKg: 60,
        repetitions: 8,
        completed: true,
      ),
    );

    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();
    await tester.tap(find.text('Finish'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.textContaining('not done yet'), findsNothing);
    expect(find.text('Edit workout'), findsOneWidget);
    expect(find.text('Save & finish'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('finish summary names an exercise with no sets logged', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final exercises = ExerciseRepository(db);
    exercises.save(_ex('my-bench', 'Bench press'));
    exercises.save(_ex('my-fly', 'Cable fly'));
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
    workouts.addExercise('w_active', 'se_fly', 'my-fly');

    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();
    await tester.tap(find.text('Finish'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('No sets logged for: '), findsOneWidget);
    expect(find.text('Cable fly'), findsWidgets);
    expect(find.text('Finish anyway'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('finish warning is bilingual and fits 320 wide at 1.6 text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = _pendingDb();
    addTearDown(db.close);

    await tester.pumpWidget(
      _harness(WorkoutPage(database: db), locale: _zh, textScale: 1.6),
    );
    await tester.pump();
    await tester.tap(find.text('結束'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('還有 2 組未完成：'), findsOneWidget);
    expect(find.text('繼續訓練'), findsOneWidget);
    expect(find.text('仍要結束'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
