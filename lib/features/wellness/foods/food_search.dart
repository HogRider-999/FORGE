// FORGE — 統一食物模型 + 本地搜尋排序（2026-12-17 每日推進）
//
// 為什麼先做這支：現在三個來源各有自己的型別——
// TaiwanFood（食藥署匯入）、CachedFood（條碼 / Open Food Facts）、
// ParsedLabel（營養標示 OCR）
// UI 和記錄頁如果直接吃這三種型別，每加一個來源就要改一次畫面。
// 這支把它們收成同一個 ForgeFood（全部每 100g、鈉 mg），
// 搜尋也只寫一次：食藥署、條碼快取、自訂食物混在一起排。
//
// 接法（等 Andrew 的 code 到再接，不用改這支）：
// final foods = <ForgeFood>[
//...taiwanFoods.map((f) => ForgeFood.fromTaiwanMap(f.toMap())),
//...cached.map((f) => ForgeFood.fromBarcodeMap(f.toMap())),
// ForgeFood.fromOcrMap(id: 'ocr_<本地id>', name: '使用者輸入的品名',
//   per100g: parsed.per100g,
// servingGrams: parsed.servingGrams),
//];
// final hits = FoodSearch.search(foods, '小薏仁'); // 俗名也找得到大麥仁
// final eaten = hits.first.food.nutrientsForGrams(150);
//
// 故意用 Map 轉接、不 import 那三支檔案：它們之後在專案裡放哪個資料夾
// 還沒定，Map 的 key 已跟各自 toMap() 對好，搬家不用改這裡。
// 純 Dart、不用新增套件。

enum FoodSource { taiwanFda, barcode, labelOcr, custom }

class ForgeFood {
  const ForgeFood({
    required this.id,
    required this.name,
    this.aliases = const [],
    this.brand,
    required this.source,
    this.kcal100g,
    this.protein100g,
    this.carbs100g,
    this.fat100g,
    this.fiber100g,
    this.sugar100g,
    this.saturatedFat100g,
    this.transFat100g,
    this.sodiumMg100g,
    this.servingGrams,
    this.lastUsedAt,
    this.useCount = 0,
    this.unit = 'g',
    this.barcode,
    this.packServings,
  });

  /// 來源內唯一即可：食藥署用整合編號、條碼用 barcode、OCR/自訂用本地 id。
  /// 搜尋去重靠 source + id，不要只用 id，不同來源可能撞號。
  final String id;
  final String name;

  /// 俗名拆開存，例如大麥仁 -> [小薏仁, 洋薏仁, 珍珠薏仁]。
  final List<String> aliases;
  final String? brand;
  final FoodSource source;

  final double? kcal100g;
  final double? protein100g;
  final double? carbs100g;
  final double? fat100g;
  final double? fiber100g;
  final double? sugar100g;
  final double? saturatedFat100g;

  /// 台灣營養標示必填項，OCR 掃得到就不要在統一模型這層丟掉。
  final double? transFat100g;
  final double? sodiumMg100g;
  final double? servingGrams;

  /// 之後接記錄頁時填：常吃的食物搜尋時往前排，不用每次滑很久。
  final DateTime? lastUsedAt;
  final int useCount;
  final String unit;
  final String? barcode;
  final double? packServings;

  bool get hasCore =>
      kcal100g != null &&
      protein100g != null &&
      carbs100g != null &&
      fat100g != null;

  String get dedupeKey => '${source.name}:$id';

  /// 吃了 [grams] 克實際攝取多少。null 保持 null，不要變 0：
  /// 「沒資料」跟「0 大卡」在統計上是兩回事，變 0 會悄悄低估總量。
  Map<String, double?> nutrientsForGrams(double grams) {
    double? scale(double? per100g) =>
        per100g == null ? null : per100g * grams / 100;
    return {
      'kcal': scale(kcal100g),
      'protein': scale(protein100g),
      'carbs': scale(carbs100g),
      'fat': scale(fat100g),
      'fiber': scale(fiber100g),
      'sugar': scale(sugar100g),
      'saturatedFat': scale(saturatedFat100g),
      'transFat': scale(transFat100g),
      'sodiumMg': scale(sodiumMg100g),
    };
  }

  factory ForgeFood.fromTaiwanMap(Map<String, Object?> m) => ForgeFood(
    id: (m['id'] as String?) ?? '',
    name: (m['name_zh'] as String?) ?? '',
    aliases: [
      ..._splitAliases(m['alias'] as String?),
      ..._splitAliases(m['name_en'] as String?),
    ],
    source: FoodSource.taiwanFda,
    kcal100g: _d(m['kcal_100g']),
    protein100g: _d(m['protein_100g']),
    carbs100g: _d(m['carbs_100g']),
    fat100g: _d(m['fat_100g']),
    fiber100g: _d(m['fiber_100g']),
    sugar100g: _d(m['sugar_100g']),
    saturatedFat100g: _d(m['saturated_fat_100g']),
    sodiumMg100g: _d(m['sodium_mg_100g']),
  );

  factory ForgeFood.fromBarcodeMap(Map<String, Object?> m) => ForgeFood(
    id: (m['barcode'] as String?) ?? '',
    name: (m['name'] as String?) ?? '',
    brand: m['brand'] as String?,
    source: FoodSource.barcode,
    barcode: m['barcode'] as String?,
    unit: m['unit'] == 'ml' ? 'ml' : 'g',
    kcal100g: _d(m['kcal_100g']),
    protein100g: _d(m['protein']),
    carbs100g: _d(m['carbs']),
    fat100g: _d(m['fat']),
    fiber100g: _d(m['fiber']),
    sugar100g: _d(m['sugar']),
    saturatedFat100g: _d(m['saturated_fat']),
    sodiumMg100g: _d(m['sodium_mg']),
    servingGrams: _d(m['serving_size']),
  );

  /// OCR 沒有品名（標示表上通常沒有），品名要由預覽畫面讓使用者填/確認。
  factory ForgeFood.fromOcrMap({
    required String id,
    required String name,
    required Map<String, double> per100g,
    double? servingGrams,
  }) => ForgeFood(
    id: id,
    name: name,
    source: FoodSource.labelOcr,
    kcal100g: per100g['kcal'],
    protein100g: per100g['protein'],
    carbs100g: per100g['carbs'],
    fat100g: per100g['fat'],
    sugar100g: per100g['sugar'],
    saturatedFat100g: per100g['saturatedFat'],
    transFat100g: per100g['transFat'],
    sodiumMg100g: per100g['sodiumMg'] ?? per100g['sodium'],
    fiber100g: per100g['fiber'],
    servingGrams: servingGrams,
  );

  static double? _d(Object? v) => (v as num?)?.toDouble();

  static List<String> _splitAliases(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    return raw
        .split(RegExp(r'[,，、/／;；]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }
}

class FoodHit {
  const FoodHit(this.food, this.score);
  final ForgeFood food;
  final double score;
}

class FoodSearch {
  /// 本地搜尋：名稱/俗名/品牌一起比，完全相同 > 開頭相同 > 包含。
  /// 常吃、最近吃過的再往前一點，但不能蓋過名稱完全相同的結果，
  /// 所以加權上限壓在 8 分以內（完全相同 100、俗名完全相同 95）。
  static List<FoodHit> search(
    List<ForgeFood> foods,
    String query, {
    int limit = 30,
    DateTime? now,
  }) {
    final q = _normalize(query);
    if (q.isEmpty) return const [];
    final at = now ?? DateTime.now();

    final seen = <String>{};
    final hits = <FoodHit>[];
    for (final food in foods) {
      if (!seen.add(food.dedupeKey)) continue;
      var score = _matchScore(_normalize(food.name), q, exact: 100);
      for (final alias in food.aliases) {
        final s = _matchScore(_normalize(alias), q, exact: 95);
        if (s > score) score = s;
      }
      final brand = food.brand;
      if (brand != null) {
        final s = _matchScore(_normalize(brand), q, exact: 70);
        if (s > score) score = s;
      }
      if (score <= 0) continue;

      // 資料不齊的排後面一點，但不要藏起來：台灣超商新品常常先缺營養素，
      // 藏起來使用者會以為沒這筆、又重建一筆。
      if (!food.hasCore) score -= 5;
      score += _familiarityBonus(food, at);
      hits.add(FoodHit(food, score));
    }

    hits.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      // 同分時短名稱優先：「豆干」搜尋時豆干應該排在豆干絲前面。
      return a.food.name.length.compareTo(b.food.name.length);
    });
    return hits.take(limit).toList();
  }

  static double _matchScore(
    String candidate,
    String q, {
    required double exact,
  }) {
    if (candidate.isEmpty) return 0;
    if (candidate == q) return exact;
    if (candidate.startsWith(q)) return exact - 20;
    if (candidate.contains(q)) return exact - 40;
    // 中文常跳字打，例如打「豆絲」想找豆干絲：子序列也算，但分數最低。
    if (q.length >= 2 && _isSubsequence(q, candidate)) return exact - 60;
    return 0;
  }

  static bool _isSubsequence(String q, String candidate) {
    var i = 0;
    for (var j = 0; j < candidate.length && i < q.length; j++) {
      if (candidate[j] == q[i]) i++;
    }
    return i == q.length;
  }

  static double _familiarityBonus(ForgeFood food, DateTime now) {
    var bonus = 0.0;
    if (food.useCount > 0) {
      // 次數越多加越多，但封頂，避免常吃的蓋掉名稱完全相同的。
      bonus += food.useCount >= 10 ? 4 : food.useCount * 0.4;
    }
    final last = food.lastUsedAt;
    if (last != null) {
      final days = now.difference(last).inDays;
      if (days <= 7) {
        bonus += 4;
      } else if (days <= 30) {
        bonus += 2;
      }
    }
    return bonus > 8 ? 8 : bonus;
  }

  /// 全形轉半形、去空白與標點、英文轉小寫。
  /// 使用者打「豆干 絲」「Ｄｏｕ」或複製貼上帶標點，都應該找得到。
  static String _normalize(String raw) {
    final buf = StringBuffer();
    for (final rune in raw.trim().runes) {
      var r = rune;
      if (r >= 0xFF01 && r <= 0xFF5E) r -= 0xFEE0; // 全形 ASCII -> 半形
      if (r == 0x3000) continue; // 全形空白
      final ch = String.fromCharCode(r).toLowerCase();
      if (ch.trim().isEmpty) continue;
      if ('-_/()（）[]・·.,，。、:：;；'.contains(ch)) continue;
      buf.write(ch);
    }
    return buf.toString();
  }
}
