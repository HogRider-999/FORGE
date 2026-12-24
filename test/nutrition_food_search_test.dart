import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/foods/food_search.dart';

ForgeFood food(
  String id,
  String name, {
  List<String> aliases = const [],
  DateTime? lastUsedAt,
  int useCount = 0,
}) => ForgeFood(
  id: id,
  name: name,
  aliases: aliases,
  source: FoodSource.taiwanFda,
  kcal100g: 100,
  protein100g: 10,
  carbs100g: 10,
  fat100g: 5,
  lastUsedAt: lastUsedAt,
  useCount: useCount,
);

void main() {
  final foods = [
    food('1', '雞胸肉'),
    food('2', '雞蛋'),
    food('3', '白飯'),
    food('4', '牛肉'),
    food('5', '豬排'),
    food('6', '鮮乳'),
    food('7', '麵包'),
    food('8', '豆腐'),
    food('9', '大麥仁', aliases: ['小薏仁']),
  ];

  test('English query matches Chinese FDA names', () {
    expect(FoodSearch.search(foods, 'chicken').first.food.id, '1');
    expect(FoodSearch.search(foods, 'egg').first.food.id, '2');
    expect(FoodSearch.search(foods, 'rice').first.food.id, '3');
    expect(FoodSearch.search(foods, 'beef').first.food.id, '4');
    expect(FoodSearch.search(foods, 'milk').first.food.id, '6');
    expect(FoodSearch.search(foods, 'bread').first.food.id, '7');
    expect(FoodSearch.search(foods, 'tofu').first.food.id, '8');
  });

  test('Phrases, plurals and prefixes expand to Chinese keywords', () {
    expect(FoodSearch.expandQuery('chicken breast'), contains('雞胸肉'));
    expect(FoodSearch.expandQuery('pork chop'), contains('豬排'));
    expect(FoodSearch.expandQuery('eggs'), contains('雞蛋'));
    expect(FoodSearch.expandQuery('noodles'), contains('麵'));
    expect(FoodSearch.expandQuery('vegetables'), contains('蔬菜'));
    expect(FoodSearch.expandQuery('chick'), contains('雞'));
    expect(FoodSearch.search(foods, 'chicken breast').first.food.id, '1');
    expect(FoodSearch.search(foods, 'pork chop').first.food.id, '5');
  });

  test('Chinese name and alias search still work', () {
    expect(FoodSearch.search(foods, '雞胸').first.food.id, '1');
    expect(FoodSearch.search(foods, '小薏仁').first.food.id, '9');
    expect(FoodSearch.search(foods, ''), isEmpty);
  });

  test('Recent foods come first when browsing with an empty query', () {
    final now = DateTime(2026, 12, 24, 8);
    final browsed = FoodSearch.recentFirst([
      food('a', '白飯'),
      food(
        'b',
        '雞胸肉',
        lastUsedAt: now.subtract(const Duration(days: 3)),
        useCount: 9,
      ),
      food(
        'c',
        '豆漿',
        lastUsedAt: now.subtract(const Duration(hours: 2)),
        useCount: 1,
      ),
      food('a', '白飯'), // duplicate dedupeKey appears once
      food('d', '雞蛋', useCount: 4),
    ]);
    // Newest use first, then older use, then never-used by use count.
    expect(browsed.map((f) => f.id), ['c', 'b', 'd', 'a']);
  });

  test('Search ties prefer the recently logged food', () {
    final now = DateTime(2026, 12, 24, 8);
    final hits = FoodSearch.search(
      [
        food('old', '雞胸肉'),
        food(
          'new',
          '雞胸肉',
          lastUsedAt: now.subtract(const Duration(hours: 1)),
          useCount: 1,
        ),
      ],
      '雞胸肉',
      now: now,
    );
    expect(hits.first.food.id, 'new');
  });
}
