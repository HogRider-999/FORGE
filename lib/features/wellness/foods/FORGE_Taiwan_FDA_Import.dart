// FORGE — 台灣 FDA 食品營養成分匯入（Nutrition V2 混合式設計第 1 節）
// 原本的下一步是「回家下載 Excel 再轉 SQLite」，這支直接跳過那步：
// App 第一次啟動（或手動按更新）時抓食藥署開放資料 JSON，解析後存進本地
// foods 表，之後離線搜尋。免費、免 Key、不用打包 Excel、不用新增套件。
//
// 資料來源：食藥署食品藥物開放資料平臺，資料集 20「食品營養成分資料集」
//   https://data.fda.gov.tw/data/opendata/export/20/json
// 查詢頁（2026/4/30 更新，2,213 筆）：
//   https://consumer.fda.gov.tw/food/tfnd.aspx?nodeID=178
//
// 為什麼解析寫得這麼防禦：開放資料有兩種可能的形狀——
//   (a) 長格式：一列一個分析項（整合編號 + 分析項 + 每100克含量），
//       同一食物會有幾十列，要自己 pivot 成一列一食物。
//   (b) 寬格式：一列一食物，熱量/蛋白質等各自一欄。
// 這支兩種都吃，欄位名也用多個候選名比對。第一次跑請看 debug 輸出：
// 它會印出實際欄位名、總列數、解析出的食物筆數（預期約 2,213），
// 對不上就把印出的欄位名貼回來，我再對著修，不要自己猜。
//
// 接法（回家後）：
//   final result = await TaiwanFdaImport.fetch();
//   print(result.debugSummary); // 先確認筆數和欄位
//   // 再把 result.foods 逐筆 upsert 進 foods 表（toMap 的 key 已對好欄位名）
// 搜尋時 name_zh / alias / name_en 都要查，俗名很重要：
// 例如「大麥仁」的俗名是「小薏仁,洋薏仁,珍珠薏仁」，使用者多半打俗名。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

class TaiwanFood {
  TaiwanFood({
    required this.id,
    required this.nameZh,
    this.alias,
    this.nameEn,
    this.category,
    this.description,
    this.kcal100g,
    this.protein100g,
    this.carbs100g,
    this.fat100g,
    this.fiber100g,
    this.sugar100g,
    this.saturatedFat100g,
    this.sodiumMg100g,
  });

  /// 整合編號，例如 A0100101（大麥仁）。當 foods 表主鍵，重抓時 upsert 不重複。
  final String id;
  final String nameZh;
  final String? alias;
  final String? nameEn;
  final String? category;
  final String? description;

  /// 全部統一每 100g，鈉 mg、其餘 g，跟條碼快取和 Label OCR 同單位。
  double? kcal100g;
  double? protein100g;
  double? carbs100g;
  double? fat100g;
  double? fiber100g;
  double? sugar100g;
  double? saturatedFat100g;
  double? sodiumMg100g;

  bool get hasCore =>
      kcal100g != null &&
      protein100g != null &&
      carbs100g != null &&
      fat100g != null;

  Map<String, Object?> toMap() => {
        'id': id,
        'name_zh': nameZh,
        'alias': alias,
        'name_en': nameEn,
        'category': category,
        'description': description,
        'kcal_100g': kcal100g,
        'protein_100g': protein100g,
        'carbs_100g': carbs100g,
        'fat_100g': fat100g,
        'fiber_100g': fiber100g,
        'sugar_100g': sugar100g,
        'saturated_fat_100g': saturatedFat100g,
        'sodium_mg_100g': sodiumMg100g,
        'source': 'taiwan_fda',
      };
}

class TaiwanFdaResult {
  TaiwanFdaResult(this.foods, this.debugSummary);
  final List<TaiwanFood> foods;

  /// 第一次跑一定要看：實際欄位名、原始列數、食物筆數、有核心營養素的筆數。
  final String debugSummary;
}

class TaiwanFdaImport {
  static const _url = 'https://data.fda.gov.tw/data/opendata/export/20/json';

  // 分析項名稱 → 欄位。TFND 用「粗蛋白 / 粗脂肪 / 總碳水化合物」這類分析名，
  // 不是標示上的「蛋白質 / 脂肪」，所以候選名要包含分析名。
  static const _nutrientNames = <String, List<String>>{
    // TFND 同時列「熱量」和「修正熱量」兩個分析項（例：豆干絲 170 vs 165）。
    // 修正熱量優先，順序不能反，否則寬格式 _pick 會先抓到未修正值。
    'kcal': ['修正熱量', '熱量', '熱量(kcal)', '能量'],
    'protein': ['粗蛋白', '蛋白質'],
    'fat': ['粗脂肪', '總脂肪', '脂肪'],
    'carbs': ['總碳水化合物', '碳水化合物'],
    'fiber': ['膳食纖維', '粗纖維'],
    'sugar': ['糖質總量', '總糖', '糖'],
    'saturatedFat': ['飽和脂肪酸總量', '飽和脂肪', '飽和脂肪酸'],
    'sodium': ['鈉'],
  };

  static Future<TaiwanFdaResult> fetch() async {
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(_url));
      request.headers.set(HttpHeaders.userAgentHeader, 'FORGE/1.0');
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('FDA open data HTTP ${response.statusCode}');
      }
      final body = await response.transform(utf8.decoder).join();
      return parse(body);
    } finally {
      client.close();
    }
  }

  /// 純解析，跟網路分開，之後要寫 unit test 或改吃本地檔都方便。
  static TaiwanFdaResult parse(String body) {
    final decoded = jsonDecode(body);
    final rows = _extractRows(decoded);
    if (rows.isEmpty) {
      return TaiwanFdaResult(
          [], '解析出 0 列。回傳型別: ${decoded.runtimeType}，先看原始內容前 500 字。');
    }
    final keys = rows.first.keys.toList();
    final foods = _isLongFormat(keys) ? _parseLong(rows) : _parseWide(rows);
    final core = foods.where((f) => f.hasCore).length;
    final summary = '欄位: ${keys.join(', ')}\n'
        '原始列數: ${rows.length}，食物筆數: ${foods.length}（預期約 2,213），'
        '核心營養素齊全: $core';
    return TaiwanFdaResult(foods, summary);
  }

  static List<Map<String, dynamic>> _extractRows(Object? decoded) {
    if (decoded is List) {
      return decoded
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    }
    if (decoded is Map) {
      // 有些開放資料會包一層 {data: [...]} 或 {result: [...]}。
      for (final v in decoded.values) {
        if (v is List && v.isNotEmpty && v.first is Map) {
          return v
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList();
        }
      }
    }
    return [];
  }

  static bool _isLongFormat(List<String> keys) =>
      keys.any((k) => k.contains('分析項')) &&
      keys.any((k) => k.contains('含量'));

  static String? _pick(Map<String, dynamic> row, List<String> candidates) {
    for (final c in candidates) {
      final v = row[c];
      if (v != null && v.toString().trim().isNotEmpty) return v.toString().trim();
    }
    // 候選名全 miss 時退一步：欄位名包含候選字串也算。
    for (final entry in row.entries) {
      if (candidates.any((c) => entry.key.contains(c)) &&
          entry.value != null &&
          entry.value.toString().trim().isNotEmpty) {
        return entry.value.toString().trim();
      }
    }
    return null;
  }

  static double? _num(String? raw) {
    if (raw == null) return null;
    // TFND 會用「微量」「未檢出」「-」這類非數字值，不要讓它們變成 0 誤導計算。
    final cleaned = raw.replaceAll(',', '').trim();
    return double.tryParse(cleaned);
  }

  static TaiwanFood _baseFood(Map<String, dynamic> row) => TaiwanFood(
        id: _pick(row, ['整合編號', '編號']) ?? '',
        nameZh: _pick(row, ['樣品名稱', '食品名稱', '名稱']) ?? '',
        alias: _pick(row, ['俗名', '樣品中文俗名', '中文俗名']),
        nameEn: _pick(row, ['樣品英文名稱', '英文名稱']),
        category: _pick(row, ['食品分類', '分類']),
        description: _pick(row, ['內容物描述', '樣品內容物描述']),
      );

  static void _setNutrient(TaiwanFood food, String field, double? value) {
    if (value == null) return;
    switch (field) {
      case 'kcal':
        food.kcal100g = value;
      case 'protein':
        food.protein100g = value;
      case 'fat':
        food.fat100g = value;
      case 'carbs':
        food.carbs100g = value;
      case 'fiber':
        food.fiber100g = value;
      case 'sugar':
        food.sugar100g = value;
      case 'saturatedFat':
        food.saturatedFat100g = value;
      case 'sodium':
        food.sodiumMg100g = value;
    }
  }

  static String? _fieldForNutrientName(String name) {
    final n = name.trim();
    // 「修正熱量」要在精確比對之前攔截：它也在 kcal 候選名單裡（給寬格式用），
    // 若先精確比對會回傳 'kcal'，長格式就分不出誰該覆蓋誰（見 _parseLong）。
    if (n.contains('修正熱量')) return 'kcalCorrected';
    for (final entry in _nutrientNames.entries) {
      if (entry.value.contains(n)) return entry.key;
    }
    // 飽和脂肪要先於脂肪比對，避免「飽和脂肪酸總量」被「脂肪」吃掉。
    if (n.contains('飽和')) return 'saturatedFat';
    if (n.contains('熱量')) return 'kcal';
    if (n.contains('蛋白')) return 'protein';
    if (n.contains('碳水')) return 'carbs';
    if (n.contains('膳食纖維')) return 'fiber';
    if (n.contains('脂肪')) return 'fat';
    if (n == '鈉' || n.startsWith('鈉(') || n.startsWith('鈉（')) return 'sodium';
    return null;
  }

  static List<TaiwanFood> _parseLong(List<Map<String, dynamic>> rows) {
    final byId = <String, TaiwanFood>{};
    // 已寫入修正熱量的食物，之後遇到未修正的「熱量」列不要覆蓋回去。
    // 沒有這道防線，結果取決於資料列順序，同一食物可能 170 也可能 165。
    final correctedKcal = <String>{};
    for (final row in rows) {
      final base = _baseFood(row);
      if (base.id.isEmpty || base.nameZh.isEmpty) continue;
      final food = byId.putIfAbsent(base.id, () => base);
      final analysis = _pick(row, ['分析項', '分析項目']);
      final value = _num(_pick(
          row, ['每100克含量', '每100公克含量', '每100克', '含量']));
      if (analysis == null || value == null) continue;
      final field = _fieldForNutrientName(analysis);
      if (field == 'kcalCorrected') {
        food.kcal100g = value;
        correctedKcal.add(food.id);
      } else if (field == 'kcal' && correctedKcal.contains(food.id)) {
        continue;
      } else if (field != null) {
        _setNutrient(food, field, value);
      }
    }
    return byId.values.toList();
  }

  static List<TaiwanFood> _parseWide(List<Map<String, dynamic>> rows) {
    final foods = <TaiwanFood>[];
    for (final row in rows) {
      final food = _baseFood(row);
      if (food.id.isEmpty || food.nameZh.isEmpty) continue;
      for (final entry in _nutrientNames.entries) {
        _setNutrient(food, entry.key, _num(_pick(row, entry.value)));
      }
      foods.add(food);
    }
    return foods;
  }
}
