import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/foods/food_search.dart';
import 'package:forge/features/wellness/foods/library.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

List<ForgeFood> foodsOf(FoodLibrary library) =>
    library.items.values.map(FoodLibrary.food).toList();

List<ForgeFood> search(FoodLibrary library, String query) =>
    FoodSearch.search(foodsOf(library), query).map((h) => h.food).toList();

void main() {
  test('Manual food syncs to the library and is searchable in zh and en', () {
    final library = FoodLibrary({});
    final saved = library.saveManual(
      name: '阿嬤雞胸便當',
      kcal: 650,
      protein: 45,
      carbs: 70,
      fat: 18,
    );
    expect(saved, isNotNull);
    expect(saved!.source, FoodSource.custom);
    expect(saved.barcode, isNull);
    expect(FoodLibrary.isManual(saved), isTrue);

    // Survives the stored JSON round-trip, like reopening the app.
    final reloaded = FoodLibrary.decode(jsonEncode(library.items));
    expect(search(reloaded, '雞胸').single.name, '阿嬤雞胸便當');
    expect(search(reloaded, '便當').single.name, '阿嬤雞胸便當');
    // English query reaches the Chinese manual food too.
    expect(search(reloaded, 'chicken').single.name, '阿嬤雞胸便當');
    expect(search(reloaded, 'chicken breast').single.name, '阿嬤雞胸便當');

    // One manual portion is a 100 g serving: logging the default amount
    // reproduces exactly what was typed for the day entry.
    final found = search(reloaded, '雞胸').single;
    expect(reloaded.amount(found), 100);
    final logged = found.nutrientsForGrams(reloaded.amount(found));
    expect(logged['kcal'], 650);
    expect(logged['protein'], 45);
    expect(logged['carbs'], 70);
    expect(logged['fat'], 18);
  });

  test('English manual food is searchable in en and zh', () {
    final library = FoodLibrary({});
    library.saveManual(
      name: 'Chicken bowl',
      kcal: 500,
      protein: 40,
      carbs: 50,
      fat: 10,
    );
    expect(search(library, 'chicken').single.name, 'Chicken bowl');
    expect(search(library, 'CHICKEN').single.name, 'Chicken bowl');
    expect(search(library, 'bowl').single.name, 'Chicken bowl');
    // Chinese query reaches the English manual food via its aliases.
    expect(search(library, '雞肉').single.name, 'Chicken bowl');
    expect(search(library, '雞').single.name, 'Chicken bowl');
  });

  test('Re-creating the same manual food updates instead of duplicating', () {
    final library = FoodLibrary({});
    final first = library.saveManual(
      name: 'Chicken bowl',
      kcal: 500,
      protein: 40,
      carbs: 50,
      fat: 10,
    )!;
    library.save(first, favorite: true);

    // Same name modulo case/spacing, corrected nutrition.
    final second = library.saveManual(
      name: '  chicken   bowl ',
      kcal: 520,
      protein: 42,
      carbs: 50,
      fat: 11,
    )!;
    expect(library.items, hasLength(1));
    expect(second.id, first.id);
    final found = search(library, 'chicken').single;
    expect(found.kcal100g, 520);
    expect(found.protein100g, 42);
    expect(found.useCount, 2);
    // Favorite survives the update.
    expect(library.starred(found), isTrue);
  });

  test('Manual sync never touches an existing barcode binding', () {
    final library = FoodLibrary({});
    const barcode = '4710088412300';
    library.save(
      const ForgeFood(
        id: barcode,
        name: '雞胸便當',
        source: FoodSource.barcode,
        barcode: barcode,
        kcal100g: 180,
        protein100g: 12,
        carbs100g: 20,
        fat100g: 5,
        servingGrams: 350,
      ),
      portion: 350,
    );

    // Same name as the barcode food, saved twice by hand.
    for (final kcal in [650.0, 660.0]) {
      library.saveManual(
        name: '雞胸便當',
        kcal: kcal,
        protein: 45,
        carbs: 70,
        fat: 18,
      );
    }

    // Barcode still resolves to the original product, unchanged.
    final bound = library.byCode(barcode)!;
    expect(bound.source, FoodSource.barcode);
    expect(bound.kcal100g, 180);
    expect(bound.servingGrams, 350);
    // The manual food is a separate, barcode-free entry, updated in place.
    expect(library.items, hasLength(2));
    final manual = foodsOf(library).singleWhere(FoodLibrary.isManual);
    expect(manual.barcode, isNull);
    expect(manual.kcal100g, 660);
    expect(search(library, '雞胸便當'), hasLength(2));
  });

  test('Manual food that later gained a barcode is not overwritten', () {
    final library = FoodLibrary({});
    const barcode = '4710088412300';
    // As if the manual food was edited in the review sheet and bound
    // to a barcode there: same manual id, now carrying the code.
    library.save(
      const ForgeFood(
        id: 'manual:雞胸便當',
        name: '雞胸便當',
        source: FoodSource.custom,
        barcode: barcode,
        kcal100g: 180,
        protein100g: 12,
        carbs100g: 20,
        fat100g: 5,
      ),
    );

    library.saveManual(
      name: '雞胸便當',
      kcal: 650,
      protein: 45,
      carbs: 70,
      fat: 18,
    );

    final bound = library.byCode(barcode)!;
    expect(bound.id, 'manual:雞胸便當');
    expect(bound.kcal100g, 180);
    expect(library.items, hasLength(2));
    final manual = foodsOf(library)
        .singleWhere((f) => FoodLibrary.isManual(f) && f.barcode == null);
    expect(manual.kcal100g, 650);
  });

  test('Renaming a manual entry moves its library food', () {
    final library = FoodLibrary({});
    final first = library.saveManual(
      name: '雞胸便當',
      kcal: 650,
      protein: 45,
      carbs: 70,
      fat: 18,
    )!;
    library.save(first, favorite: true);

    library.saveManual(
      name: '自製便當',
      kcal: 640,
      protein: 44,
      carbs: 70,
      fat: 18,
      previousName: '雞胸便當',
    );

    expect(library.items, hasLength(1));
    final found = search(library, '自製').single;
    expect(found.kcal100g, 640);
    expect(found.useCount, 2);
    expect(library.starred(found), isTrue);
    // Old name and its generated aliases are gone.
    expect(search(library, '雞胸'), isEmpty);
    expect(search(library, 'chicken'), isEmpty);
  });

  test('Library portion entries and invalid values are not synced', () {
    final library = FoodLibrary({});
    // Names produced by logging a library food already live in the library.
    expect(
      library.saveManual(
        name: '雞胸肉 · 150 g',
        kcal: 248,
        protein: 46,
        carbs: 0,
        fat: 5,
      ),
      isNull,
    );
    expect(
      library.saveManual(name: '  ', kcal: 1, protein: 1, carbs: 1, fat: 1),
      isNull,
    );
    expect(
      library.saveManual(name: '壞資料', kcal: -1, protein: 1, carbs: 1, fat: 1),
      isNull,
    );
    expect(library.items, isEmpty);
  });

  testWidgets('Manual day entry is saved into the searchable library', (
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
    const values = ['阿嬤雞胸便當', '650', '45', '70', '18'];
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

    expect(repo.foods(today).single.name, '阿嬤雞胸便當');
    final library = FoodLibrary.decode(db.preference(FoodLibrary.key));
    expect(search(library, '雞胸').single.kcal100g, 650);
    expect(search(library, 'chicken').single.name, '阿嬤雞胸便當');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
