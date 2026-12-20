import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/foods/FORGE_Food_Search.dart';
import 'package:forge/features/wellness/foods/FORGE_Barcode_Lookup.dart';
import 'package:forge/features/wellness/foods/FORGE_Recipe.dart';
import 'package:forge/features/wellness/foods/FORGE_Label_OCR_Parser.dart';
import 'package:forge/features/wellness/foods/FORGE_Taiwan_FDA_Import.dart';

void main() {
  test('Search • alias, English and duplicate IDs', () {
    final food = ForgeFood.fromTaiwanMap({
      'id': '12',
      'name_zh': '大麥仁',
      'name_en': 'barley',
      'alias': '小薏仁,洋薏仁',
    });
    expect(FoodSearch.search([food, food], '小薏仁').length, 1);
    expect(FoodSearch.search([food], 'BARLEY').single.food.id, '12');
  });
  test('Barcode • kJ and sodium', () {
    final food = parseOffProduct('12345678', {
      'nutriments': {'energy_100g': 418.4, 'sodium_100g': 0.25},
    });
    expect(food.kcal100g, closeTo(100, 0.01));
    expect(food.sodiumMg100g, 250);
    expect(food.hasCore, isFalse);
  });
  test('Recipe • cooked weight and missing values', () {
    final result = const ForgeRecipe(
      name: 'test',
      servings: 2,
      cookedWeightGrams: 150,
      ingredients: [
        RecipeIngredient(
          name: 'x',
          grams: 200,
          per100g: {'kcal': 150, 'protein': 6},
        ),
      ],
    ).calculate();
    expect(result.perServing['kcal'], 150);
    expect(result.per100g['protein'], 8);
    expect(result.per100g['fat'], isNull);
  });
  test('OCR • double columns', () {
    final parsed = LabelOcrParser.parse(['每100公克', '熱量 120 240', '蛋白質 5 10']);
    expect(parsed.per100g['kcal'], 240);
    expect(parsed.per100g['protein'], 10);
  });
  test('FDA • reject empty import', () {
    expect(TaiwanFdaImport.parse('[]').foods, isEmpty);
  });
}
