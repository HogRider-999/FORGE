import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(
  Widget home, {
  Brightness brightness = Brightness.dark,
  double textScale = 1.6,
  Locale locale = const Locale('en'),
}) => MaterialApp(
  locale: locale,
  theme: ThemeData(brightness: brightness),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: true,
    ),
    child: child!,
  ),
  home: Scaffold(body: home),
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets(
    'Nutrition fits 320px at 1.6x, swipe-delete undoes, targets ≥44dp',
    (tester) async {
      _phone(tester);
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final repo = WellnessRepository(db);
      final today = WellnessRepository.dateKey(DateTime.now());
      repo.saveTargets(const NutritionTargets(2400, 160, 260, 80));
      repo.saveFood(
        FoodEntry(
          id: 'a',
          day: today,
          meal: 'Breakfast',
          name: 'Very long convenience-store chicken rice ball · 180 g',
          kcal: 320,
          protein: 18,
          carbs: 45,
          fat: 7,
        ),
      );
      await tester.pumpWidget(_app(NutritionPage(database: db)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Log food'), findsOneWidget);

      final quickAdd = find.byTooltip('Quick add').first;
      await tester.ensureVisible(quickAdd);
      await tester.pumpAndSettle();
      final size = tester.getSize(quickAdd);
      expect(size.width, greaterThanOrEqualTo(44));
      expect(size.height, greaterThanOrEqualTo(44));

      // Expand breakfast, swipe the entry away, undo restores it.
      await tester.scrollUntilVisible(
        find.byTooltip('Add to Breakfast'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add to Breakfast'), findsOneWidget);
      await tester.tap(find.text('Breakfast').last);
      await tester.pumpAndSettle();
      final entry = find.textContaining('chicken rice ball').last;
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
      await tester.drag(entry, const Offset(-320, 0));
      await tester.pumpAndSettle();
      expect(repo.foods(today), isEmpty);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(repo.foods(today), hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('NutritionCard over target stays clean in light theme', (
    tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(
      _app(
        Padding(
          padding: const EdgeInsets.all(16),
          child: NutritionCard(
            total: const NutritionTargets(2600, 180, 300, 90),
            targets: const NutritionTargets(2400, 160, 260, 80),
            onWizard: () {},
            onManual: () {},
            onRecent: () {},
          ),
        ),
        brightness: Brightness.light,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('200 kcal over'), findsOneWidget);
    expect(find.bySemanticsLabel('2600 / 2400 kcal'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Recent search clears back to the full list', (tester) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    repo.saveFood(
      FoodEntry(
        id: 'a',
        day: today,
        meal: 'Lunch',
        name: 'Oats',
        kcal: 190,
        protein: 6,
        carbs: 33,
        fat: 3,
      ),
    );
    await tester.pumpWidget(_app(NutritionPage(database: db), textScale: 1));
    await tester.pumpAndSettle();
    final recent = find.text('Log food');
    await tester.scrollUntilVisible(
      recent,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(recent);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ate it before').last);
    await tester.pumpAndSettle();
    expect(find.text('Ate it before'), findsWidgets);

    await tester.enterText(find.byType(TextField).last, 'zzzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('No matches for'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Oats'),
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Copy multiplier chips write clean numbers', (tester) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    repo.saveFood(
      FoodEntry(
        id: 'a',
        day: today,
        meal: 'Breakfast',
        name: 'Oats',
        kcal: 200,
        protein: 8,
        carbs: 34,
        fat: 4,
      ),
    );
    await tester.pumpWidget(_app(NutritionPage(database: db), textScale: 1));
    await tester.pumpAndSettle();
    final card = find.text('Oats').first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tap(find.text('× 0.5'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextFormField),
    );
    // Name, kcal, protein, carbs, fat — halved, no trailing .00 noise.
    expect(tester.widget<TextFormField>(fields.at(1)).controller!.text, '100');
    expect(tester.widget<TextFormField>(fields.at(2)).controller!.text, '4');
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Save'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.foods(today).map((f) => f.kcal), containsAll([200, 100]));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
