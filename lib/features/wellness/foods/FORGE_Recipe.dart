// FORGE — 食譜 / 外食拆解加總（2026-12-18 每日推進）
//
// 為什麼做這支：台灣外食在食藥署資料裡大多查不到單筆
// （滷肉飯、牛肉麵、鹹酥雞都沒有），設計文件當初定的解法是拆解：
// 滷肉飯 = 白飯 + 滷肉 + 醬汁，各自查到每 100g 再按克數加總。
// 昨天那支 FORGE_Food_Search.dart 把三個來源收成 ForgeFood 之後，
// 這支接著把「多個食材 -> 一道菜」算完，之後存成自訂食物或餐點範本都用它。
//
// 接法（等 Andrew 的 code 到再接，不用改這支）：
// final recipe = ForgeRecipe(
//   name: '滷肉飯（自煮）',
//   cookedWeightGrams: 260, // 煮好後秤的總重，沒有就先不填
//   servings: 1,
//   ingredients: [
//     RecipeIngredient.fromFoodMap(
//       name: rice.name, grams: 200,
//       per100g: {'kcal': rice.kcal100g, 'protein': rice.protein100g,
//                 'carbs': rice.carbs100g, 'fat': rice.fat100g,
//                 'sodiumMg': rice.sodiumMg100g}),
//     // ...滷肉、醬汁同樣寫法
//   ],
// );
// final result = recipe.calculate();
// result.totals;      // 整道菜總量
// result.per100g;     // 換算回每 100g，可直接存成一筆自訂食物
// result.perServing;  // 每份
// result.incomplete;  // 哪些營養素因為某個食材缺資料而算不完整
//
// 營養素 key 跟 ForgeFood.nutrientsForGrams() 一致：
// kcal / protein / carbs / fat / fiber / sugar / saturatedFat / transFat / sodiumMg
// 純 Dart、不用新增套件、故意不 import 其他檔案（專案結構未定）。

class RecipeIngredient {
  const RecipeIngredient({
    required this.name,
    required this.grams,
    required this.per100g,
    this.foodId,
  });

  /// 顯示用名稱，存快照就好：之後原食物改名，舊食譜不用跟著變。
  final String name;

  /// 這個食材實際用了幾克（生重或熟重由使用者一致即可，見下方說明）。
  final double grams;

  /// 每 100g 營養素。缺的 key 或 null 都代表「沒資料」，不是 0。
  final Map<String, double?> per100g;

  /// 來源食物 id（食藥署編號 / 條碼 / 自訂 id），方便之後點回去看。
  final String? foodId;

  factory RecipeIngredient.fromFoodMap({
    required String name,
    required double grams,
    required Map<String, double?> per100g,
    String? foodId,
  }) =>
      RecipeIngredient(
        name: name,
        grams: grams,
        per100g: per100g,
        foodId: foodId,
      );
}

class RecipeNutrition {
  const RecipeNutrition({
    required this.totals,
    required this.per100g,
    required this.perServing,
    required this.incomplete,
    required this.warnings,
    required this.effectiveWeightGrams,
  });

  /// 整道菜的總量。某營養素只要有一個食材缺資料，這裡就是 null，
  /// 不要把缺資料當 0 加進去，那會悄悄低估（跟昨天那支同一個原則）。
  final Map<String, double?> totals;

  /// 每 100g：用成品總重換算，可直接存成自訂食物，之後秤幾克吃幾克。
  final Map<String, double?> per100g;

  /// 每份：totals / servings。
  final Map<String, double?> perServing;

  /// 營養素 -> 缺這項資料的食材名稱。UI 顯示「鈉：資料不完整（醬汁缺）」，
  /// 不要只顯示一個空白讓使用者以為是 0。
  final Map<String, List<String>> incomplete;

  final List<String> warnings;

  /// 實際拿來換算每 100g 的重量：有填煮後總重就用它，沒填用食材克數加總。
  final double effectiveWeightGrams;

  bool get hasCore =>
      totals['kcal'] != null &&
      totals['protein'] != null &&
      totals['carbs'] != null &&
      totals['fat'] != null;

  /// 吃了 [grams] 克成品實際攝取多少（用 per100g 換算）。
  Map<String, double?> nutrientsForGrams(double grams) => {
        for (final e in per100g.entries)
          e.key: e.value == null ? null : e.value! * grams / 100,
      };
}

class ForgeRecipe {
  const ForgeRecipe({
    required this.name,
    required this.ingredients,
    this.cookedWeightGrams,
    this.servings = 1,
  });

  final String name;
  final List<RecipeIngredient> ingredients;

  /// 煮好後的成品總重（可選，但強烈建議秤一次）。
  /// 肉會縮水、飯會吸水，成品重跟生重加總常常差 10–30%；
  /// 不填的話每 100g 會用生重加總估，總量不受影響，只有濃度是估的。
  final double? cookedWeightGrams;

  /// 這道菜分幾份。煮一鍋分三餐就填 3，perServing 自動除好。
  final double servings;

  static const nutrientKeys = [
    'kcal',
    'protein',
    'carbs',
    'fat',
    'fiber',
    'sugar',
    'saturatedFat',
    'transFat',
    'sodiumMg',
  ];

  double get rawWeightGrams =>
      ingredients.fold(0.0, (sum, i) => sum + (i.grams > 0 ? i.grams : 0));

  /// 整批放大/縮小（備餐煮兩倍、只煮半份）。
  /// 成品總重跟著等比縮放，每 100g 不變，總量和每份跟著變。
  ForgeRecipe scaled(double factor) => ForgeRecipe(
        name: name,
        servings: servings * factor,
        cookedWeightGrams:
            cookedWeightGrams == null ? null : cookedWeightGrams! * factor,
        ingredients: [
          for (final i in ingredients)
            RecipeIngredient(
              name: i.name,
              grams: i.grams * factor,
              per100g: i.per100g,
              foodId: i.foodId,
            ),
        ],
      );

  RecipeNutrition calculate() {
    final warnings = <String>[];
    if (ingredients.isEmpty) warnings.add('還沒有食材，先加至少一樣。');
    for (final i in ingredients) {
      if (i.grams <= 0) warnings.add('「${i.name}」的克數是 ${i.grams}，應該大於 0。');
    }
    if (servings <= 0) warnings.add('份數應該大於 0，現在是 $servings。');

    final raw = rawWeightGrams;
    final cooked = cookedWeightGrams;
    var effective = raw;
    if (cooked != null && cooked > 0) {
      effective = cooked;
      // 成品重差生重太多通常是打錯字（少打一個 0 之類），提醒但不擋。
      if (raw > 0 && (cooked < raw * 0.3 || cooked > raw * 3)) {
        warnings.add('成品總重 ${cooked}g 跟食材加總 ${raw}g 差很多，'
            '確認一下是不是打錯。');
      }
    } else if (cooked != null) {
      warnings.add('成品總重應該大於 0，已先用食材克數加總估算。');
    }

    final totals = <String, double?>{};
    final incomplete = <String, List<String>>{};
    for (final key in nutrientKeys) {
      var sum = 0.0;
      final missing = <String>[];
      for (final i in ingredients) {
        final per100 = i.per100g[key];
        if (per100 == null) {
          if (i.grams > 0) missing.add(i.name);
        } else if (i.grams > 0) {
          sum += per100 * i.grams / 100;
        }
      }
      if (missing.isEmpty && ingredients.isNotEmpty) {
        totals[key] = sum;
      } else {
        totals[key] = null;
        if (missing.isNotEmpty) incomplete[key] = missing;
      }
    }

    Map<String, double?> divideBy(double divisor) => {
          for (final e in totals.entries)
            e.key: (e.value == null || divisor <= 0)
                ? null
                : e.value! / divisor,
        };

    return RecipeNutrition(
      totals: totals,
      per100g: {
        for (final e in totals.entries)
          e.key: (e.value == null || effective <= 0)
              ? null
              : e.value! / effective * 100,
      },
      perServing: divideBy(servings),
      incomplete: incomplete,
      warnings: warnings,
      effectiveWeightGrams: effective,
    );
  }
}
