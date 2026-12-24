import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Quick log, undo and edit a duplicate without changing history', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    final food = FoodEntry(
      id: 'test',
      day: today,
      meal: 'Breakfast',
      name: 'Oats',
      kcal: 125,
      protein: 6,
      carbs: 22,
      fat: 3,
    );
    repo.saveFood(food);
    repo.saveMealTemplate(
      MealTemplate(id: 'saved', name: 'Oat bowl', foods: [food]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NutritionPage(database: db)),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target.last);
      await tester.pumpAndSettle();
      await tester.tap(target.last);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('Quick add'));
    expect(repo.foods(today), hasLength(2));
    await tap(find.text('Undo'));
    expect(repo.foods(today), hasLength(1));
    await tester.drag(find.byType(ListView).first, const Offset(0, 700));
    await tester.pumpAndSettle();
    await tap(find.text('Meal templates'));
    await tap(find.text('Duplicate meal'));
    await tap(
      find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text('Oat bowl'),
      ),
    );
    await tester.enterText(find.byType(TextField).last, 'Double');
    await tap(find.text('Oats'));
    await tester.enterText(find.byType(TextField).last, '2');
    await tap(find.text('Apply'));
    await tap(find.text('Save'));
    expect(repo.mealTemplates.last.foods.single.kcal, 250);
    expect(repo.foods(today).single.kcal, 125);
    expect(repo.mealTemplates.first.foods.single.kcal, 125);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Copy yesterday confirms count and copies meals to today', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final now = DateTime.now();
    final today = WellnessRepository.dateKey(now);
    final yesterday = WellnessRepository.dateKey(
      DateTime(now.year, now.month, now.day - 1),
    );
    repo.saveFood(
      FoodEntry(
        id: 'y1',
        day: yesterday,
        meal: 'Breakfast',
        name: 'Oats · 50 g',
        kcal: 190,
        protein: 6,
        carbs: 33,
        fat: 3,
      ),
    );
    repo.saveFood(
      FoodEntry(
        id: 'y2',
        day: yesterday,
        meal: 'Lunch',
        name: 'Chicken · 150 g',
        kcal: 248,
        protein: 46,
        carbs: 0,
        fat: 5,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NutritionPage(database: db)),
      ),
    );
    await tester.pumpAndSettle();

    // Empty today + non-empty yesterday: prominent button with the count.
    final button = find.text('Copy yesterday (2 entries)');
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.text('Copy yesterday?'), findsOneWidget);
    expect(find.textContaining('Copy 2 entries'), findsOneWidget);
    expect(repo.foods(today), isEmpty);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();

    final copied = repo.foods(today);
    expect(copied, hasLength(2));
    expect(copied.map((f) => f.meal), ['Breakfast', 'Lunch']);
    expect(copied.map((f) => f.name), ['Oats · 50 g', 'Chicken · 150 g']);
    expect(copied.map((f) => f.kcal), [190, 248]);
    expect(copied.map((f) => f.id), isNot(contains(anyOf('y1', 'y2'))));
    expect(
      find.textContaining('Copied 2 entries from yesterday'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Copy yesterday with an empty yesterday only shows a message', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NutritionPage(database: db)),
      ),
    );
    await tester.pumpAndSettle();

    final chip = find.text('Copy yesterday');
    expect(chip, findsOneWidget);
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();

    expect(find.text('No foods logged yesterday.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(repo.foods(today), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
