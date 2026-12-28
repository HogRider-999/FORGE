import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/application/workout_controller.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _harness(
  Widget child, {
  Locale locale = const Locale('en'),
  double textScale = 1,
  Size size = const Size(400, 900),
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
        .copyWith(textScaler: TextScaler.linear(textScale), size: size),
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

/// Two finished workouts: bench (+ an exercise archived afterwards)
/// yesterday with note "push day", squat two days ago, "leg day".
ForgeDatabase _historyDb() {
  final db = ForgeDatabase.open(':memory:');
  final exercises = ExerciseRepository(db);
  exercises.save(_ex('my-bench', 'Bench press'));
  exercises.save(_ex('my-squat', 'Squat'));
  exercises.save(_ex('my-old', 'Old lift'));
  final workouts = WorkoutRepository(db);
  final now = DateTime.now().toUtc();
  workouts.start('w_bench', now.subtract(const Duration(days: 1, hours: 1)));
  workouts.addExercise('w_bench', 'se_bench', 'my-bench');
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
  workouts.addExercise('w_bench', 'se_old', 'my-old');
  workouts.addSet(
    'se_old',
    const WorkoutSet(id: 's_old', loadKg: 10, repetitions: 5, completed: true),
  );
  workouts.finish(
    'w_bench',
    now.subtract(const Duration(days: 1)),
    note: 'push day',
  );
  exercises.save(_ex('my-old', 'Old lift', archived: true));
  workouts.start('w_squat', now.subtract(const Duration(days: 2, hours: 1)));
  workouts.addExercise('w_squat', 'se_squat', 'my-squat');
  workouts.addSet(
    'se_squat',
    const WorkoutSet(
      id: 's_squat',
      loadKg: 80,
      repetitions: 5,
      completed: true,
    ),
  );
  workouts.finish(
    'w_squat',
    now.subtract(const Duration(days: 2)),
    note: 'leg day',
  );
  return db;
}

void main() {
  test('repeat copies sets unchecked, clears effort, skips archived', () {
    final db = _historyDb();
    addTearDown(db.close);
    final controller = WorkoutController(db);
    addTearDown(controller.dispose);

    expect(controller.repeatFinished('missing'), isNull);
    final result = controller.repeatFinished('w_bench');
    expect(result, (exercises: 1, skipped: 1));

    final active = controller.active!;
    final copied = controller.exercises(active.id);
    expect(copied.single.exerciseId, 'my-bench');
    final sets = controller.sets(copied.single.id);
    expect(sets, hasLength(2));
    expect(sets.every((s) => !s.completed), isTrue);
    expect(sets.first.type, TrainingSetType.warmup);
    expect(sets.last.loadKg, 60);
    expect(sets.last.repetitions, 8);
    expect(sets.last.rpe, isNull);
    expect(sets.last.failure, isFalse);
    expect(sets.last.note, isEmpty);

    // A workout is already running: no second copy on top of it.
    expect(controller.repeatFinished('w_squat'), isNull);
  });

  testWidgets('history search finds a workout by exercise name', (
    tester,
  ) async {
    final db = _historyDb();
    addTearDown(db.close);
    await tester.pumpWidget(_harness(WorkoutHistoryPage(database: db)));
    await tester.pump();
    expect(find.textContaining('push day'), findsOneWidget);
    expect(find.textContaining('leg day'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('history_search')),
      'squat',
    );
    await tester.pump();
    expect(find.textContaining('leg day'), findsOneWidget);
    expect(find.textContaining('push day'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('history_search')),
      'zzzz',
    );
    await tester.pump();
    expect(find.textContaining('No workout matches'), findsOneWidget);

    await tester.tap(find.text('Clear search').last);
    await tester.pump();
    expect(find.textContaining('push day'), findsOneWidget);
    expect(find.textContaining('leg day'), findsOneWidget);
  });

  testWidgets('record page repeats the workout into a new active one', (
    tester,
  ) async {
    final db = _historyDb();
    addTearDown(db.close);
    final workouts = WorkoutRepository(db);
    final session = workouts.history().firstWhere((s) => s.id == 'w_squat');
    await tester.pumpWidget(
      _harness(WorkoutRecordPage(workouts: workouts, session: session)),
    );
    await tester.pump();
    // Clean numbers in the summary: 80 kg, never 80.0 kg.
    expect(find.textContaining('80 kg'), findsWidgets);
    expect(find.textContaining('80.0'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('repeat_workout')));
    await tester.pumpAndSettle();
    final active = workouts.active();
    expect(active, isNotNull);
    expect(workouts.exercises(active!.id).single.exerciseId, 'my-squat');
    expect(
      workouts.sets(workouts.exercises(active.id).single.id).single.completed,
      isFalse,
    );
  });

  testWidgets('history search fits 320 wide at 1.6 text scale', (tester) async {
    final db = _historyDb();
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(
        WorkoutHistoryPage(database: db),
        locale: _zh,
        textScale: 1.6,
        size: const Size(320, 700),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('history_search')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
