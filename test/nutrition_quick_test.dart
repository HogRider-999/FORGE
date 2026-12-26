import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/foods/food_search.dart';
import 'package:forge/features/wellness/foods/library.dart';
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
    await tap(find.text('Log food'));
    await tap(find.text('More ways…'));
    await tap(find.text('Saved meals'));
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

    await tester.tap(find.text('Log food'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More ways…'));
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

  testWidgets('Manual entry is reusable from the quick-log card', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NutritionPage(database: db, initialAction: 'manual'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    final fields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextFormField),
    );
    // Name, kcal, protein, carbs, fat (meal dropdown sits between).
    const values = ['Handmade protein bowl', '500', '40', '50', '10'];
    for (var i = 0; i < values.length; i++) {
      await tester.enterText(fields.at(i), values[i]);
    }
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Log it'),
      ),
    );
    await tester.pumpAndSettle();

    final manual = repo.foods(today).single;
    expect(manual.name, 'Handmade protein bowl');
    expect(manual.kcal, 500);
    // The manual food is now a recent food, listed once for reuse.
    expect(
      repo.recentFoods().where((f) => f.name == manual.name),
      hasLength(1),
    );

    // Quick-add from its card duplicates it under a new id.
    final quickAdd = find.byTooltip('Quick add');
    await tester.ensureVisible(quickAdd.first);
    await tester.pumpAndSettle();
    await tester.tap(quickAdd.first);
    await tester.pumpAndSettle();
    var entries = repo.foods(today);
    expect(entries, hasLength(2));
    expect(entries.map((e) => e.id).toSet(), hasLength(2));
    expect(entries.map((e) => e.kcal), everyElement(500));

    // Tapping the card reopens it as a copy; ×2 scales the copy only.
    final card = find.text('Handmade protein bowl').first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('× 2.0'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Save'),
      ),
    );
    await tester.pumpAndSettle();
    entries = repo.foods(today);
    expect(entries, hasLength(3));
    expect(entries.map((e) => e.kcal), containsAll([500, 500, 1000]));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('Custom food saved to the library survives reload for reuse', () {
    // This is the store behind Create food / barcode-manual / OCR-manual
    // review: saving there must make the food findable again later.
    final library = FoodLibrary({});
    const custom = ForgeFood(
      id: 'custom-1',
      name: '阿嬤滷肉飯',
      source: FoodSource.custom,
      kcal100g: 180,
      protein100g: 6,
      carbs100g: 24,
      fat100g: 6,
      servingGrams: 350,
    );
    library.save(custom, favorite: true, portion: 350);

    final reloaded = FoodLibrary.decode(jsonEncode(library.items));
    final found = reloaded.items.values.map(FoodLibrary.food).single;
    expect(found.name, '阿嬤滷肉飯');
    expect(found.source, FoodSource.custom);
    expect(found.hasCore, isTrue);
    expect(found.kcal100g, 180);
    expect(reloaded.starred(found), isTrue);
    expect(reloaded.amount(found), 350);
    expect(reloaded.ranked(DateTime.now()).map((f) => f.id), ['custom-1']);
  });
}
