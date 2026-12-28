import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/training/presentation/progress_page.dart';
import 'package:forge/features/wellness/presentation/nutrition_week_summary.dart';
import 'package:forge/features/wellness/presentation/phase_graph.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _harness(
  Widget child, {
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.dark,
}) => MaterialApp(
  theme: ForgeTheme.make(Brightness.light),
  darkTheme: ForgeTheme.make(Brightness.dark),
  themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
  locale: locale,
  supportedLocales: const [Locale('en'), _zh],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: Scaffold(body: child),
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

ForgeDatabase _workoutDb() {
  final db = ForgeDatabase.open(':memory:');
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
  final now = DateTime.now();
  void session(String id, DateTime start, double kg) {
    workouts.start(id, start);
    workouts.addExercise(id, 'se_$id', 'bench');
    workouts.addSet(
      'se_$id',
      WorkoutSet(id: 's_$id', loadKg: kg, repetitions: 5, completed: true),
    );
    workouts.finish(id, start.add(const Duration(minutes: 45)));
  }

  session('old', now.subtract(const Duration(days: 40)), 100);
  session('recent', now.subtract(const Duration(days: 2)), 85);
  return db;
}

void main() {
  group('progressInRange', () {
    final now = DateTime(2026, 12, 25, 9);
    test('7 days is today plus the previous 6 calendar days', () {
      expect(progressInRange(DateTime(2026, 12, 25, 0, 1), 7, now), isTrue);
      expect(progressInRange(DateTime(2026, 12, 19, 0, 1), 7, now), isTrue);
      // 7 calendar days ago is out even late in the evening; the old
      // rolling-168h cutoff would have included part of that day.
      expect(progressInRange(DateTime(2026, 12, 18, 23, 59), 7, now), isFalse);
    });
    test('30/90 boundaries and all-time', () {
      expect(progressInRange(DateTime(2026, 11, 26), 30, now), isTrue);
      expect(progressInRange(DateTime(2026, 11, 25), 30, now), isFalse);
      expect(progressInRange(DateTime(2026, 9, 27), 90, now), isTrue);
      expect(progressInRange(DateTime(2026, 9, 26), 90, now), isFalse);
      expect(progressInRange(DateTime(2020), 0, now), isTrue);
    });
    test('weight graph window covers the same range in whole weeks', () {
      expect(phaseGraphWeeksForRangeDays(7), 1);
      expect(phaseGraphWeeksForRangeDays(30), 5);
      expect(phaseGraphWeeksForRangeDays(90), 13);
      expect(phaseGraphWeeksForRangeDays(0), 0);
    });
  });

  group('computeNutritionWeek', () {
    NutritionWeekDay day(
      int offset,
      NutritionTargets? total, [
      NutritionTargets? target,
    ]) => (day: DateTime(2026, 12, 19 + offset), total: total, target: target);
    test('empty days are excluded, never averaged as 0', () {
      final data = computeNutritionWeek([
        day(
          0,
          const NutritionTargets(2000, 150, 200, 60),
          const NutritionTargets(2400, 160, 260, 80),
        ),
        day(1, null, const NutritionTargets(2400, 160, 260, 80)),
        day(2, null),
        day(
          3,
          const NutritionTargets(2400, 170, 240, 80),
          const NutritionTargets(2600, 180, 280, 90),
        ),
        day(4, null),
        day(5, null),
        day(6, null),
      ]);
      expect(data.recordedDays, 2);
      expect(data.average!.kcal, 2200); // not 4400 / 7
      expect(data.average!.protein, 160);
      // Target mean covers the same recorded days, so a mid-week
      // target change compares like-for-like.
      expect(data.targetAverage!.kcal, 2500);
      // Protein goal: 150<160 misses, 170<180 misses; only recorded
      // days with a target are eligible.
      expect(data.proteinGoalDays, 0);
      expect(data.proteinGoalEligibleDays, 2);
    });
    test('protein goal days count recorded days at or over target', () {
      final data = computeNutritionWeek([
        day(
          0,
          const NutritionTargets(2000, 160, 200, 60),
          const NutritionTargets(2400, 160, 260, 80),
        ),
        day(
          1,
          const NutritionTargets(2600, 200, 300, 90),
          const NutritionTargets(2400, 160, 260, 80),
        ),
        // Recorded but no target: neither met nor eligible.
        day(2, const NutritionTargets(2000, 300, 200, 60)),
        // Target but no record: not eligible, never a miss.
        day(3, null, const NutritionTargets(2400, 160, 260, 80)),
        day(4, null),
        day(5, null),
        day(6, null),
      ]);
      expect(data.proteinGoalDays, 2);
      expect(data.proteinGoalEligibleDays, 2);
    });
    test('nothing logged: no average, 0 of 7', () {
      final data = computeNutritionWeek([
        for (var i = 0; i < 7; i++)
          day(i, null, const NutritionTargets(2400, 160, 260, 80)),
      ]);
      expect(data.recordedDays, 0);
      expect(data.average, isNull);
      expect(data.targetAverage, isNull);
      expect(data.proteinGoalDays, 0);
      expect(data.proteinGoalEligibleDays, 0);
    });
    test('recorded day without a target still counts in the average', () {
      final data = computeNutritionWeek([
        day(0, const NutritionTargets(1800, 120, 180, 50)),
        for (var i = 1; i < 7; i++) day(i, null),
      ]);
      expect(data.recordedDays, 1);
      expect(data.average!.kcal, 1800);
      expect(data.targetAverage, isNull);
    });
  });

  testWidgets('Progress: one range drives stats and is remembered', (
    tester,
  ) async {
    _phone(tester);
    final db = _workoutDb();
    addTearDown(db.close);
    await tester.pumpWidget(_harness(ProgressPage(database: db)));
    await tester.pump();
    expect(tester.takeException(), isNull);
    // Default 1M: only the session from 2 days ago counts.
    expect(find.text('1W'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Workouts'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('1'), findsWidgets);
    expect(find.text('100 kg'), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, 900));
    await tester.pump();
    await tester.tap(find.text('All'));
    await tester.pump();
    expect(db.preference(progressRangePreferenceKey), '0');
    await tester.scrollUntilVisible(
      find.text('Strength progress'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // Strength best now reaches back to the 100 kg session.
    expect(find.text('100 kg'), findsWidgets);

    // Reopening Progress restores the saved range.
    await tester.pumpWidget(_harness(ProgressPage(database: db)));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Workouts'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('2'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Progress history follows the same range', (tester) async {
    _phone(tester);
    final db = _workoutDb();
    addTearDown(db.close);
    db.setPreference(progressRangePreferenceKey, '7');
    await tester.pumpWidget(_harness(ProgressPage(database: db)));
    await tester.pump();
    await tester.tap(find.text('History'));
    await tester.pump();
    expect(find.byType(ListTile), findsOneWidget);
    await tester.tap(find.text('All'));
    await tester.pump();
    expect(find.byType(ListTile), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nutrition week summary: n/7 and logged-days average (zh, '
      'light)', (tester) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    repo.saveTargets(const NutritionTargets(2400, 160, 260, 80));
    final today = DateTime.now();
    void food(String id, int daysAgo, double kcal, double protein) {
      final d = DateTime(today.year, today.month, today.day - daysAgo);
      repo.saveFood(
        FoodEntry(
          id: id,
          day: WellnessRepository.dateKey(d),
          meal: 'Lunch',
          name: 'Meal $id',
          kcal: kcal,
          protein: protein,
          carbs: 200,
          fat: 60,
        ),
      );
    }

    food('a', 0, 2000, 150);
    food('b', 3, 2400, 170);
    food('outside', 9, 9999, 999); // outside the 7-day window
    await tester.pumpWidget(
      _harness(
        ListView(
          children: [NutritionWeekSummary(repo: repo, endDay: today)],
        ),
        locale: _zh,
        brightness: Brightness.light,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('2/7 天有紀錄'), findsOneWidget);
    expect(find.text('2200 kcal'), findsOneWidget);
    expect(find.text('/ 2400 kcal'), findsOneWidget);
    expect(find.text('160 g'), findsOneWidget); // protein average
    expect(find.textContaining('不以 0 計算'), findsOneWidget);
    // Signed gap to target next to the percent: kcal under, protein on.
    expect(find.text('92% (−200)'), findsOneWidget);
    expect(find.text('100% (0)'), findsOneWidget);
    // 150 g misses the 160 g goal, 170 g meets it.
    expect(find.textContaining('蛋白質達標 1/2 天'), findsOneWidget);
  });

  testWidgets('Nutrition week summary: empty week shows 0/7, no fake 0 '
      'average', (tester) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(
        ListView(
          children: [
            NutritionWeekSummary(
              repo: WellnessRepository(db),
              endDay: DateTime.now(),
            ),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('0/7 days logged'), findsOneWidget);
    expect(find.textContaining('No food logged'), findsOneWidget);
    expect(find.textContaining('Log a meal'), findsOneWidget);
    expect(find.text('0 kcal'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nutrition week summary: 320px, 1.6x, light and dark, '
      'over-target day', (tester) async {
    for (final brightness in Brightness.values) {
      tester.view.physicalSize = const Size(320, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = ForgeDatabase.open(':memory:');
      final repo = WellnessRepository(db);
      repo.saveTargets(const NutritionTargets(2400, 160, 260, 80));
      final today = DateTime.now();
      repo.saveFood(
        FoodEntry(
          id: 'over',
          day: WellnessRepository.dateKey(today),
          meal: 'Dinner',
          name: 'Big meal',
          kcal: 3000,
          protein: 200,
          carbs: 320,
          fat: 110,
        ),
      );
      await tester.pumpWidget(
        _harness(
          ListView(
            children: [
              MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
                child: NutritionWeekSummary(repo: repo, endDay: today),
              ),
            ],
          ),
          locale: _zh,
          brightness: brightness,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('125% (+600)'), findsOneWidget);
      expect(find.textContaining('蛋白質達標 1/1 天'), findsOneWidget);
      db.close();
    }
  });
}
