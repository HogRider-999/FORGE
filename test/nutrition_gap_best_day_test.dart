import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/features/wellness/presentation/nutrition_week_summary.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

FoodEntry _food(String name, double protein, {double kcal = 200}) => FoodEntry(
  id: name,
  day: '2026-12-29',
  meal: 'Lunch',
  name: name,
  kcal: kcal,
  protein: protein,
  carbs: 10,
  fat: 5,
);

Widget _app(Widget home) => MaterialApp(
  locale: const Locale('en'),
  theme: ThemeData(brightness: Brightness.dark),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: const TextScaler.linear(1.6),
      disableAnimations: true,
    ),
    child: child!,
  ),
  home: Scaffold(body: home),
);

void main() {
  group('proteinGapSuggestions', () {
    test('own foods only: >=8 g, biggest protein first, max three', () {
      final picks = proteinGapSuggestions([
        _food('Rice', 4),
        _food('Egg', 12),
        _food('Chicken breast', 46),
        _food('Soy milk', 9),
        _food('Greek yogurt', 20),
        _food('Whey shake', 25),
      ], 50);
      expect(picks.map((f) => f.name), [
        'Chicken breast',
        'Whey shake',
        'Greek yogurt',
      ]);
    });

    test('duplicates by name collapse, no gap means no picks', () {
      final pool = [_food('Egg', 12), _food(' egg ', 12)];
      expect(proteinGapSuggestions(pool, 30), hasLength(1));
      expect(proteinGapSuggestions(pool, 0), isEmpty);
      expect(proteinGapSuggestions(pool, -5), isEmpty);
    });
  });

  group('computeNutritionWeek bestDay', () {
    NutritionWeekDay day(
      int offset,
      NutritionTargets? total, [
      NutritionTargets? target,
    ]) => (day: DateTime(2026, 12, 23 + offset), total: total, target: target);
    const target = NutritionTargets(2400, 160, 260, 80);

    test('closest day wins; protein over target is not penalised', () {
      final data = computeNutritionWeek([
        // kcal spot on but protein 60 g short.
        day(0, const NutritionTargets(2400, 100, 260, 80), target),
        // kcal 100 over, protein over too: still the closest day.
        day(1, const NutritionTargets(2500, 190, 260, 80), target),
        day(2, null, target),
      ]);
      expect(data.bestDay!.day, DateTime(2026, 12, 24));
    });

    test('needs two eligible days; ties go to the most recent', () {
      final one = computeNutritionWeek([
        day(0, const NutritionTargets(2400, 160, 260, 80), target),
        day(1, const NutritionTargets(2400, 160, 260, 80)),
        day(2, null, target),
      ]);
      expect(one.bestDay, isNull);

      final tied = computeNutritionWeek([
        day(0, const NutritionTargets(2300, 150, 260, 80), target),
        day(1, const NutritionTargets(2500, 150, 260, 80), target),
      ]);
      expect(tied.bestDay!.day, DateTime(2026, 12, 24));
    });
  });

  testWidgets(
    'protein gap offers own food, tap + logs it with undo (320/1.6)',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final repo = WellnessRepository(db);
      final now = DateTime.now();
      final today = WellnessRepository.dateKey(now);
      final yesterday = WellnessRepository.dateKey(
        DateTime(now.year, now.month, now.day - 1),
      );
      repo.saveTargets(const NutritionTargets(2400, 160, 260, 80));
      repo.saveFood(
        FoodEntry(
          id: 'y1',
          day: yesterday,
          meal: 'Lunch',
          name: 'Chicken breast',
          kcal: 250,
          protein: 46,
          carbs: 0,
          fat: 5,
        ),
      );
      repo.saveFood(
        FoodEntry(
          id: 't1',
          day: today,
          meal: 'Breakfast',
          name: 'Big breakfast',
          kcal: 900,
          protein: 110,
          carbs: 80,
          fat: 30,
        ),
      );
      await tester.pumpWidget(_app(NutritionPage(database: db)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final header = find.text('50 g protein to go');
      await tester.scrollUntilVisible(
        header,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(header, findsOneWidget);
      expect(find.textContaining('P 46 g'), findsWidgets);

      // Tap the + on the chicken pick (today's big breakfast is also
      // a pick, ranked above it, so target the tile by name).
      final add = find.descendant(
        of: find.ancestor(
          of: find.text('Chicken breast').first,
          matching: find.byType(ListTile),
        ),
        matching: find.byTooltip('Quick add'),
      );
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(repo.totals(today).protein, 156);
      expect(find.text('Undo'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('no protein nag before anything is logged today', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final now = DateTime.now();
    repo.saveTargets(const NutritionTargets(2400, 160, 260, 80));
    repo.saveFood(
      FoodEntry(
        id: 'y1',
        day: WellnessRepository.dateKey(
          DateTime(now.year, now.month, now.day - 1),
        ),
        meal: 'Lunch',
        name: 'Chicken breast',
        kcal: 250,
        protein: 46,
        carbs: 0,
        fat: 5,
      ),
    );
    await tester.pumpWidget(_app(NutritionPage(database: db)));
    await tester.pumpAndSettle();
    expect(find.textContaining('protein to go'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('week summary names the closest day and taps through', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    repo.saveTargets(const NutritionTargets(2400, 160, 260, 80));
    repo.saveFood(
      FoodEntry(
        id: 'a',
        day: WellnessRepository.dateKey(today),
        meal: 'Lunch',
        name: 'On target day',
        kcal: 2380,
        protein: 165,
        carbs: 250,
        fat: 78,
      ),
    );
    repo.saveFood(
      FoodEntry(
        id: 'b',
        day: WellnessRepository.dateKey(
          DateTime(today.year, today.month, today.day - 1),
        ),
        meal: 'Lunch',
        name: 'Light day',
        kcal: 1500,
        protein: 90,
        carbs: 150,
        fat: 50,
      ),
    );
    DateTime? selected;
    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: NutritionWeekSummary(
            repo: repo,
            endDay: today,
            onSelectDay: (d) => selected = d,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final row = find.textContaining('Closest to target:');
    expect(row, findsOneWidget);
    expect(find.textContaining('2380 kcal'), findsOneWidget);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(selected, today);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
