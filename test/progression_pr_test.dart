import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/application/progression.dart';
import 'package:forge/features/training/presentation/progress_page.dart';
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

WorkoutSet _done(
  double? kg,
  int reps, {
  bool failure = false,
  TrainingSetType type = TrainingSetType.working,
}) => WorkoutSet(
  id: 's$kg-$reps-${type.name}-$failure',
  loadKg: kg,
  repetitions: reps,
  completed: true,
  failure: failure,
  type: type,
);

void main() {
  group('suggestNext', () {
    test('all sets at top of range adds one load step, reps reset', () {
      final s = suggestNext(
        lastSets: [_done(60, 8), _done(60, 8), _done(60, 9)],
        targetRepsMin: 6,
        targetRepsMax: 8,
      )!;
      expect(s.kind, ProgressionKind.addLoad);
      expect(s.loadKg, 62.5);
      expect(s.repetitions, 6);
      expect(s.basisLoadKg, 60);
      expect(s.basisRepetitions, [8, 8, 9]);
    });

    test('inside the range keeps load and adds a rep', () {
      final s = suggestNext(
        lastSets: [_done(60, 8), _done(60, 7)],
        targetRepsMin: 6,
        targetRepsMax: 8,
      )!;
      expect(s.kind, ProgressionKind.addRep);
      expect(s.loadKg, 60);
      expect(s.repetitions, 8);
    });

    test('below the range holds the load', () {
      final s = suggestNext(
        lastSets: [_done(60, 8), _done(60, 5)],
        targetRepsMin: 6,
        targetRepsMax: 8,
      )!;
      expect(s.kind, ProgressionKind.hold);
      expect(s.loadKg, 60);
      expect(s.repetitions, 6);
    });

    test('failure at the top still holds instead of adding load', () {
      final s = suggestNext(
        lastSets: [_done(60, 8, failure: true)],
        targetRepsMin: 6,
        targetRepsMax: 8,
      )!;
      expect(s.kind, ProgressionKind.hold);
      expect(s.loadKg, 60);
    });

    test('lighter back-off sets do not drive the top load up', () {
      final s = suggestNext(
        lastSets: [_done(80, 6), _done(60, 12)],
        targetRepsMin: 6,
        targetRepsMax: 8,
      )!;
      expect(s.kind, ProgressionKind.addRep);
      expect(s.loadKg, 80);
      expect(s.repetitions, 7);
    });

    test('no target suggests one more rep; bodyweight adds reps', () {
      final loaded = suggestNext(lastSets: [_done(60, 8), _done(60, 8)])!;
      expect(loaded.kind, ProgressionKind.addRep);
      expect(loaded.repetitions, 9);

      final body = suggestNext(
        lastSets: [_done(null, 10), _done(null, 10)],
        targetRepsMin: 8,
        targetRepsMax: 10,
      )!;
      expect(body.kind, ProgressionKind.addRep);
      expect(body.loadKg, isNull);
      expect(body.repetitions, 11);
    });

    test('nothing usable means no suggestion', () {
      expect(suggestNext(lastSets: const []), isNull);
      expect(
        suggestNext(lastSets: [_done(40, 10, type: TrainingSetType.warmup)]),
        isNull,
      );
      expect(
        suggestNext(
          lastSets: const [WorkoutSet(id: 'x', loadKg: 60, completed: true)],
        ),
        isNull,
      );
    });
  });

  group('PR maths', () {
    final record = PrEvent(DateTime.utc(2026, 12, 1), 60, 8);

    test('proximity: near, matched, above, far, no record', () {
      PrProximity at(double kg, int reps) =>
          prProximity(loadKg: kg, repetitions: reps, record: record);
      expect(at(57.5, 8), PrProximity.near);
      expect(at(60, 6), PrProximity.near);
      expect(at(60, 8), PrProximity.matched);
      expect(at(60, 9), PrProximity.newRecord);
      expect(at(62.5, 1), PrProximity.newRecord);
      expect(at(55, 12), PrProximity.none);
      expect(
        prProximity(loadKg: 100, repetitions: 1, record: null),
        PrProximity.none,
      );
    });

    test('history keeps only record-breaking sets, oldest first', () {
      final breaks = prHistory([
        PrEvent(DateTime.utc(2026, 12, 3), 55, 5),
        PrEvent(DateTime.utc(2026, 12, 1), 50, 5),
        PrEvent(DateTime.utc(2026, 12, 2), 52.5, 5),
        PrEvent(DateTime.utc(2026, 12, 4), 52.5, 9),
        PrEvent(DateTime.utc(2026, 12, 5), 55, 6),
      ]);
      expect(breaks.map((b) => (b.loadKg, b.repetitions)), [
        (50.0, 5),
        (52.5, 5),
        (55.0, 5),
        (55.0, 6),
      ]);
    });
  });

  /// Bench 60 kg × 8, 8 last time; template targets 6–8 reps.
  ForgeDatabase seeded({bool startTemplate = true, double? pendingKg}) {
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
    final old = DateTime.now().toUtc().subtract(const Duration(days: 2));
    workouts.start('old', old);
    workouts.addExercise('old', 'se_old', 'bench');
    workouts.addSet(
      'se_old',
      const WorkoutSet(id: 'o1', loadKg: 60, repetitions: 8, completed: true),
    );
    workouts.addSet(
      'se_old',
      const WorkoutSet(id: 'o2', loadKg: 60, repetitions: 8, completed: true),
    );
    workouts.finish('old', old.add(const Duration(hours: 1)));
    if (startTemplate) {
      final programs = ProgramRepository(db);
      programs.createProgram('p', 'Push', ProgramSchedule.weekly);
      programs.createTemplate('t', 'p', 'Push A');
      programs.addExercise('te', 't', 'bench', 2, minReps: 6, maxReps: 8);
      programs.startTemplate('now', 't', DateTime.now().toUtc());
    } else {
      workouts.start('now', DateTime.now().toUtc());
      workouts.addExercise('now', 'se_now', 'bench');
      workouts.addSet(
        'se_now',
        WorkoutSet(id: 'n1', loadKg: pendingKg, repetitions: 8),
      );
    }
    return db;
  }

  testWidgets('suggestion shows last time, applies in one tap, then PR', (
    tester,
  ) async {
    final db = seeded();
    addTearDown(db.close);
    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();

    expect(find.textContaining('Suggested 62.5 kg × 6'), findsOneWidget);
    expect(find.textContaining('all sets hit target'), findsOneWidget);

    await tester.tap(find.text('Apply'));
    await tester.pump();
    final exercise = WorkoutRepository(db).exercises('now').single;
    final sets = WorkoutRepository(db).sets(exercise.id);
    expect(sets.map((s) => (s.loadKg, s.repetitions, s.completed)), [
      (62.5, 6, false),
      (62.5, 6, false),
    ]);
    expect(find.text('Applied'), findsOneWidget);
    // Pending above the record is hinted, quietly.
    expect(find.textContaining('Above PR'), findsWidgets);

    await tester.tap(find.byTooltip('Mark Set 1 complete').first);
    await tester.pump();
    expect(find.textContaining('New PR'), findsOneWidget);
    expect(find.text('PR'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('pending set near the record is marked Near PR (zh)', (
    tester,
  ) async {
    final db = seeded(startTemplate: false, pendingKg: 57.5);
    addTearDown(db.close);
    await tester.pumpWidget(_harness(WorkoutPage(database: db), locale: _zh));
    await tester.pump();
    expect(find.text('接近 PR'), findsOneWidget);
    expect(find.textContaining('建議'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('PR tab expands per-exercise record history', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final library = ExerciseRepository(db);
    library.save(
      const Exercise(
        id: 'bench',
        name: 'Bench press',
        measurement: ExerciseMeasurement.loadReps,
        equipment: 'Barbell',
        archived: false,
        muscle: 'Chest',
      ),
    );
    library.save(
      const Exercise(
        id: 'squat',
        name: 'Squat',
        measurement: ExerciseMeasurement.loadReps,
        equipment: 'Barbell',
        archived: false,
        muscle: 'Legs',
      ),
    );
    final workouts = WorkoutRepository(db);
    void session(String id, int daysAgo, String exercise, double kg) {
      final start = DateTime.now().subtract(Duration(days: daysAgo));
      workouts.start(id, start);
      workouts.addExercise(id, 'se_$id', exercise);
      workouts.addSet(
        'se_$id',
        WorkoutSet(id: 's_$id', loadKg: kg, repetitions: 5, completed: true),
      );
      workouts.finish(id, start.add(const Duration(hours: 1)));
    }

    session('a', 3, 'bench', 50);
    session('b', 2, 'bench', 55);
    session('c', 1, 'bench', 52.5);
    session('d', 1, 'squat', 80);

    await tester.pumpWidget(_harness(ProgressPage(database: db)));
    await tester.pump();
    await tester.tap(find.text('PRs'));
    await tester.pump();

    expect(find.text('Top PR'), findsOneWidget);
    expect(find.text('80 kg × 5'), findsOneWidget);
    expect(find.text('55 kg × 5'), findsOneWidget);
    // History stays folded until the row is tapped.
    expect(find.text('First record'), findsNothing);

    await tester.tap(find.text('Bench press'));
    await tester.pump();
    expect(find.text('First record'), findsOneWidget);
    expect(find.text('50 kg × 5'), findsOneWidget);
    // 52.5 never broke the record, so it is not in the history.
    expect(find.text('52.5 kg × 5'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
