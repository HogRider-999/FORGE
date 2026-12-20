// FORGE — 條碼查詢（Nutrition V2 混合式設計第 2 節）
// 流程：本地快取 → Open Food Facts（掃到才抓）→ 找不到就交給 Label OCR / 手動建立
//
// 為什麼這樣寫：
// - 不用把市面上所有商品載下來。第一次掃到才上網抓，抓到存進 cached_products，
//   之後同一個條碼離線也能查。你的資料庫只累積你真的吃過的東西。
// - 不需要新增套件：用 dart:io 的 HttpClient，Android / iOS 都能跑，
//   不用為了查一個 API 先去改 pubspec。
// - Open Food Facts 免費、免 Key。注意：找不到時 HTTP 還是 200，
//   要看回傳 JSON 的 status（1 = 找到，0 = 沒找到），不能只看 statusCode。
//
// 接法（回家後）：
//   final lookup = BarcodeLookup(cache: MySqfliteCache(db));
//   final result = await lookup.lookup(scannedBarcode);
//   switch (result.status) {
//     case BarcodeStatus.found:      // result.food 直接顯示，已經存進快取
//     case BarcodeStatus.incomplete: // 有商品但缺營養素 → 顯示預覽讓使用者補，或轉 OCR
//     case BarcodeStatus.notFound:   // 台灣超商新品很常見 → 直接轉 Label OCR，不要顯示「失敗」
//     case BarcodeStatus.offline:    // 沒網路且快取也沒有 → 提示連網或手動建立
//   }
//
// 快取介面故意只定義兩個方法，你用現有 Schema 5 的 sqflite 實作即可，
// 表格欄位對照設計文件：cached_products(barcode 主鍵, name, brand, kcal_100g,
// protein, carbs, fat, serving_size, source, fetched_at)。CachedFood.toMap()
// 的 key 已對好這些欄位名。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

enum BarcodeStatus { found, incomplete, notFound, offline }

/// 統一成每 100g，跟 Label OCR 解析器的輸出同一個單位，存進資料庫不用再換算。
/// 鈉統一用 mg（台灣標示的單位），其餘營養素用 g。
class CachedFood {
  CachedFood({
    required this.barcode,
    required this.name,
    this.brand,
    this.kcal100g,
    this.protein100g,
    this.carbs100g,
    this.fat100g,
    this.sugar100g,
    this.fiber100g,
    this.saturatedFat100g,
    this.sodiumMg100g,
    this.servingGrams,
    this.source = 'openfoodfacts',
    this.fetchedAt,
  });

  final String barcode;
  final String name;
  final String? brand;
  final double? kcal100g;
  final double? protein100g;
  final double? carbs100g;
  final double? fat100g;
  final double? sugar100g;
  final double? fiber100g;
  final double? saturatedFat100g;
  final double? sodiumMg100g;
  final double? servingGrams;
  final String source;
  final DateTime? fetchedAt;

  /// 熱量 + 三大營養素齊全才算可以直接用；缺任何一個就走 incomplete，
  /// 讓使用者在預覽畫面補齊或改拍營養標示，不要存一筆半成品進去。
  bool get hasCore =>
      kcal100g != null &&
      protein100g != null &&
      carbs100g != null &&
      fat100g != null;

  Map<String, Object?> toMap() => {
        'barcode': barcode,
        'name': name,
        'brand': brand,
        'kcal_100g': kcal100g,
        'protein': protein100g,
        'carbs': carbs100g,
        'fat': fat100g,
        'sugar': sugar100g,
        'fiber': fiber100g,
        'saturated_fat': saturatedFat100g,
        'sodium_mg': sodiumMg100g,
        'serving_size': servingGrams,
        'source': source,
        'fetched_at': (fetchedAt ?? DateTime.now()).toIso8601String(),
      };

  factory CachedFood.fromMap(Map<String, Object?> m) => CachedFood(
        barcode: m['barcode'] as String,
        name: (m['name'] as String?) ?? '',
        brand: m['brand'] as String?,
        kcal100g: (m['kcal_100g'] as num?)?.toDouble(),
        protein100g: (m['protein'] as num?)?.toDouble(),
        carbs100g: (m['carbs'] as num?)?.toDouble(),
        fat100g: (m['fat'] as num?)?.toDouble(),
        sugar100g: (m['sugar'] as num?)?.toDouble(),
        fiber100g: (m['fiber'] as num?)?.toDouble(),
        saturatedFat100g: (m['saturated_fat'] as num?)?.toDouble(),
        sodiumMg100g: (m['sodium_mg'] as num?)?.toDouble(),
        servingGrams: (m['serving_size'] as num?)?.toDouble(),
        source: (m['source'] as String?) ?? 'openfoodfacts',
        fetchedAt: DateTime.tryParse((m['fetched_at'] as String?) ?? ''),
      );
}

/// 用你現有的 sqflite 實作這兩個方法就好，這支檔案不碰你的 DB 結構。
abstract class BarcodeCache {
  Future<CachedFood?> get(String barcode);
  Future<void> put(CachedFood food);
}

class BarcodeResult {
  BarcodeResult(this.status, {this.food, this.fromCache = false});
  final BarcodeStatus status;
  final CachedFood? food;
  final bool fromCache;
}

class BarcodeLookup {
  BarcodeLookup({required this.cache, this.userAgent = 'FORGE/1.0'});

  final BarcodeCache cache;

  /// Open Food Facts 要求帶 User-Agent 表明身分，格式建議 "App名稱/版本 (聯絡方式)"。
  /// 上架前把聯絡方式補上，例如 'FORGE/1.0 (you@example.com)'。
  final String userAgent;

  Future<BarcodeResult> lookup(String rawBarcode) async {
    final barcode = rawBarcode.trim();
    if (barcode.isEmpty) {
      return BarcodeResult(BarcodeStatus.notFound);
    }

    // 1. 先查本地快取：有就直接用，離線也行，不浪費一次網路請求。
    final cached = await cache.get(barcode);
    if (cached != null) {
      return BarcodeResult(
        cached.hasCore ? BarcodeStatus.found : BarcodeStatus.incomplete,
        food: cached,
        fromCache: true,
      );
    }

    // 2. 快取沒有才上網抓。只要求需要的欄位，回傳比較小、也比較快。
    final uri = Uri.https(
      'world.openfoodfacts.org',
      '/api/v2/product/$barcode.json',
      {
        'fields':
            'product_name,product_name_zh,brands,serving_quantity,nutriments',
      },
    );

    Map<String, dynamic> json;
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 8);
      try {
        final request = await client.getUrl(uri);
        request.headers.set(HttpHeaders.userAgentHeader, userAgent);
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        final response =
            await request.close().timeout(const Duration(seconds: 10));
        final body = await response.transform(utf8.decoder).join();
        if (response.statusCode == 404) {
          return BarcodeResult(BarcodeStatus.notFound);
        }
        if (response.statusCode != 200) {
          return BarcodeResult(BarcodeStatus.offline);
        }
        json = jsonDecode(body) as Map<String, dynamic>;
      } finally {
        client.close();
      }
    } on SocketException {
      return BarcodeResult(BarcodeStatus.offline);
    } on TimeoutException {
      return BarcodeResult(BarcodeStatus.offline);
    } on FormatException {
      return BarcodeResult(BarcodeStatus.offline);
    }

    // 3. 重點：HTTP 200 不代表找到，要看 status。0 = 這個條碼沒人上傳過，
    //    台灣商品很常見，這時轉 Label OCR，不要當錯誤顯示給使用者。
    if (json['status'] != 1 || json['product'] is! Map) {
      return BarcodeResult(BarcodeStatus.notFound);
    }

    final food = parseOffProduct(
      barcode,
      (json['product'] as Map).cast<String, dynamic>(),
    );

    // 4. 抓到就存進快取（就算營養素不全也存品名，下次不用再抓一次）。
    await cache.put(food);
    return BarcodeResult(
      food.hasCore ? BarcodeStatus.found : BarcodeStatus.incomplete,
      food: food,
    );
  }
}

/// 把 Open Food Facts 的 product 解析成每 100g。獨立成函式是為了能單獨測試，
/// 不用真的連網就能驗證解析對不對（見檔案最下面的測試案例）。
CachedFood parseOffProduct(String barcode, Map<String, dynamic> product) {
  final nutriments =
      (product['nutriments'] as Map?)?.cast<String, dynamic>() ?? {};

  double? num_(String key) {
    final v = nutriments[key];
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  final servingGrams = _asDouble(product['serving_quantity']);

  // 優先用每 100g；沒有的話用每份數值除以份量換算回來。
  double? per100(String base) {
    final direct = num_('${base}_100g');
    if (direct != null) return direct;
    final perServing = num_('${base}_serving');
    if (perServing != null && servingGrams != null && servingGrams > 0) {
      return perServing * 100 / servingGrams;
    }
    return null;
  }

  // 熱量有兩個來源：energy-kcal 是大卡，energy 是 kJ。只拿到 kJ 時要除以 4.184，
  // 不然熱量會放大四倍多——這是接 OFF 時最容易踩的坑。
  var kcal = per100('energy-kcal');
  if (kcal == null) {
    final kj = per100('energy');
    if (kj != null) kcal = kj / 4.184;
  }

  // OFF 的鈉是 g，台灣標示和 FORGE 內部用 mg，要乘 1000。
  final sodiumG = per100('sodium');

  final nameZh = (product['product_name_zh'] as String?)?.trim();
  final name = (product['product_name'] as String?)?.trim();

  return CachedFood(
    barcode: barcode,
    name: (nameZh != null && nameZh.isNotEmpty) ? nameZh : (name ?? ''),
    brand: (product['brands'] as String?)?.trim(),
    kcal100g: kcal,
    protein100g: per100('proteins'),
    carbs100g: per100('carbohydrates'),
    fat100g: per100('fat'),
    sugar100g: per100('sugars'),
    fiber100g: per100('fiber'),
    saturatedFat100g: per100('saturated-fat'),
    sodiumMg100g: sodiumG == null ? null : sodiumG * 1000,
    servingGrams: servingGrams,
    fetchedAt: DateTime.now(),
  );
}

double? _asDouble(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

// ---------------------------------------------------------------------------
// 驗證方式（回家 5 分鐘）：
// 1. 先用任何一個歐美商品條碼掃一次（例如 Nutella 3017620422003），
//    應該回 found，熱量約 539 kcal/100g、蛋白質約 6.3、碳水約 57.5、脂肪約 30.9。
//    這一步確認網路和解析都通。
// 2. 再掃一個台灣超商商品。如果回 notFound，那不是 bug，是 OFF 還沒人上傳，
//    正好驗證轉 Label OCR 的流程接得上。
// 3. 把手機開飛航模式再掃第 1 步的條碼，應該 fromCache = true 直接顯示，
//    確認快取有存進去。
// 4. 掃一個亂編的條碼，應該回 notFound 而不是丟例外。
//
// 解析器單元測試（不用連網，貼進 test/ 就能跑）：
//   final food = parseOffProduct('3017620422003', {
//     'product_name': 'Nutella',
//     'brands': 'Ferrero',
//     'serving_quantity': 15,
//     'nutriments': {
//       'energy-kcal_100g': 539,
//       'proteins_100g': 6.3,
//       'carbohydrates_100g': 57.5,
//       'fat_100g': 30.9,
//       'sodium_100g': 0.042,
//     },
//   });
//   assert(food.hasCore);
//   assert((food.sodiumMg100g! - 42).abs() < 0.001); // 0.042 g = 42 mg
// ---------------------------------------------------------------------------
