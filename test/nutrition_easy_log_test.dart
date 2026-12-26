import 'dart:convert';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/foods/catalog.dart';
import 'package:forge/features/wellness/foods/food_search.dart';
import 'package:forge/features/wellness/foods/library.dart';
import 'package:forge/features/wellness/foods/meal_time.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';

const _food = ForgeFood(
  id: 'easy-1',
  name: 'Chicken breast',
  source: FoodSource.custom,
  barcode: '4711234567899',
  servingGrams: 100,
  packServings: 3,
  kcal100g: 165,
  protein100g: 31,
  carbs100g: 0,
  fat100g: 4,
);

/// Seeds the local library with [_food] and a remembered 150 g portion.
ForgeDatabase _seeded() {
  final db = ForgeDatabase.open(':memory:');
  final library = FoodLibrary({})..save(_food, portion: 150);
  db.setPreference(FoodLibrary.key, jsonEncode(library.items));
  return db;
}

Future<void> _pump(WidgetTester tester, ForgeDatabase db) async {
  final catalogDb = sqlite3.openInMemory();
  addTearDown(catalogDb.close);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: NutritionPage(
          database: db,
          catalogLoader: (owner) async => FoodCatalog.attach(owner, catalogDb),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target.last);
  await tester.pumpAndSettle();
  await tester.tap(target.last);
  await tester.pumpAndSettle();
}

void main() {
  test('mealForTime picks the slot for the time of day', () {
    String at(int h, [int m = 0]) => mealForTime(DateTime(2026, 12, 26, h, m));
    expect(at(3, 59), 'Snack');
    expect(at(4), 'Breakfast');
    expect(at(10, 29), 'Breakfast');
    expect(at(10, 30), 'Lunch');
    expect(at(14, 29), 'Lunch');
    expect(at(14, 30), 'Snack');
    expect(at(16, 59), 'Snack');
    expect(at(17), 'Dinner');
    expect(at(20, 59), 'Dinner');
    expect(at(21), 'Snack');
    expect(at(0), 'Snack');
  });

  testWidgets('Search result + logs remembered portion in one tap', (
    tester,
  ) async {
    final db = _seeded();
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    await _pump(tester, db);

    await _tap(tester, find.text('Log food'));
    await _tap(tester, find.text('Search by name'));
    // The row says exactly what + will log before tapping it.
    expect(find.textContaining('150 g · 247.5 kcal'), findsOneWidget);
    await _tap(tester, find.byTooltip('Quick add'));

    final entry = repo.foods(today).single;
    expect(entry.name, 'Chicken breast · 150 g');
    expect(entry.kcal, closeTo(247.5, 0.01));
    expect(entry.meal, mealForTime(DateTime.now()));
    expect(find.text('Undo'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Recent dialog + re-logs into the current meal slot', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    repo.saveFood(
      FoodEntry(
        id: 'old',
        day: today,
        meal: 'Breakfast',
        name: 'Oats',
        kcal: 190,
        protein: 6,
        carbs: 33,
        fat: 3,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NutritionPage(database: db, initialAction: 'recent'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Ate it before'), findsWidgets);

    await _tap(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byTooltip('Quick add'),
      ),
    );
    final foods = repo.foods(today);
    expect(foods, hasLength(2));
    expect(foods.last.meal, mealForTime(DateTime.now()));
    expect(foods.last.kcal, 190);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Manual entry preselects the meal by time of day', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NutritionPage(database: db, initialAction: 'manual'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(mealForTime(DateTime.now())),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Barcode portion sheet: whole pack, add & scan next loops', (
    tester,
  ) async {
    final db = _seeded();
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    await _pump(tester, db);

    // Force the no-camera platform so the digits panel is the entry
    // (the camera route itself is device-only).
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _tap(tester, find.text('Log food'));
    await _tap(tester, find.text('Scan the barcode'));
    Future<void> lookup() async {
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Barcode number'),
        '4711234567899',
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Look up'));
    }

    await lookup();
    // Remembered portion prefilled, whole-pack chip offered.
    expect(find.text('Whole pack · 300 g'), findsOneWidget);
    await _tap(tester, find.text('Whole pack · 300 g'));
    await _tap(tester, find.text('Scan next'));
    var foods = repo.foods(today);
    expect(foods.single.name, 'Chicken breast · 300 g');
    expect(foods.single.meal, mealForTime(DateTime.now()));

    // The flow looped back to barcode entry for the next item.
    expect(find.text('Barcode number'), findsOneWidget);
    await lookup();
    // Portion memory now holds the whole pack.
    await _tap(tester, find.textContaining('Log it ·'));
    foods = repo.foods(today);
    expect(foods, hasLength(2));
    expect(foods.last.name, 'Chicken breast · 300 g');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
