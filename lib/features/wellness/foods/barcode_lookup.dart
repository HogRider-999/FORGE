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

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show kIsWeb;

import 'barcodes.dart';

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
    this.unit = 'g',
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
  final String unit;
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
    'unit': unit,
    'fetched_at': (fetchedAt ?? DateTime.now()).toIso8601String(),
  };

  factory CachedFood.fromMap(Map<String, Object?> m) => CachedFood(
    unit: m['unit'] == 'ml' ? 'ml' : 'g',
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

/// 線上搜尋找到的候選商品。exactBarcode=false 代表品名搜尋的相似商品，
/// 營養素不保證跟手上這包一樣，UI 必須讓使用者確認/編輯後才能存。
class BarcodeCandidate {
  BarcodeCandidate(
    this.food, {
    required this.source,
    this.exactBarcode = false,
  });
  final CachedFood food;
  final String source;
  final bool exactBarcode;
}

class BarcodeResult {
  BarcodeResult(
    this.status, {
    this.food,
    this.fromCache = false,
    this.candidates = const [],
    this.tried = const [],
  });
  final BarcodeStatus status;
  final CachedFood? food;
  final bool fromCache;
  final List<BarcodeCandidate> candidates;

  /// 實際嘗試過的來源 key（cache/off/offSearch/upc/web/nameSearch），UI 顯示用。
  final List<String> tried;
}

class BarcodeLookup {
  BarcodeLookup({
    required this.cache,
    this.client,
    this.userAgent = 'FORGE/1.0',
  });

  final BarcodeCache cache;
  final http.Client? client;

  /// Open Food Facts 要求帶 User-Agent 表明身分，格式建議 "App名稱/版本 (聯絡方式)"。
  /// 上架前把聯絡方式補上，例如 'FORGE/1.0 (you@example.com)'。
  final String userAgent;

  Future<BarcodeResult> lookup(
    String rawBarcode, {
    void Function(String source)? onProgress,
  }) async {
    final barcode = rawBarcode.trim();
    if (!validBarcode(barcode)) {
      return BarcodeResult(BarcodeStatus.notFound);
    }
    final tried = <String>[];
    void progress(String source) {
      tried.add(source);
      onProgress?.call(source);
    }

    progress('cache');
    final cached = await cache.get(barcode);
    if (cached != null && cached.hasCore) {
      return BarcodeResult(
        BarcodeStatus.found,
        food: cached,
        fromCache: true,
        tried: tried,
      );
    }

    final transport = client ?? http.Client();
    var sawNetwork = false;
    CachedFood? partial = cached;
    final candidates = <BarcodeCandidate>[];
    final names = <String>[];
    try {
      // 2. Open Food Facts 商品端點（精確條碼）。
      progress('off');
      final product = await _getJson(
        transport,
        Uri.https('world.openfoodfacts.org', '/api/v2/product/$barcode.json', {
          'fields': 'product_name,product_name_zh,brands,serving_quantity,serving_quantity_unit,nutriments',
        }),
      );
      if (product != null) {
        sawNetwork = true;
        if (product['status'] == 1 && product['product'] is Map) {
          final food = parseOffProduct(
            barcode,
            (product['product'] as Map).cast<String, dynamic>(),
          );
          await cache.put(food);
          if (food.hasCore) {
            return BarcodeResult(BarcodeStatus.found, food: food, tried: tried);
          }
          partial = food;
          if (food.name.isNotEmpty) names.add(food.name);
        }
      }

      // 3. OFF 搜尋端點以條碼再查一次（商品端點偶爾漏掉已索引商品）。
      progress('offSearch');
      final hits = await _offSearch(transport, 'code:$barcode');
      if (hits != null) {
        sawNetwork = true;
        for (final hit in hits) {
          final food = parseOffProduct(barcode, hit);
          if (hit['code']?.toString() == barcode && food.hasCore) {
            await cache.put(food);
            return BarcodeResult(BarcodeStatus.found, food: food, tried: tried);
          }
          if (food.name.isNotEmpty) names.add(food.name);
        }
      }

      // 4. UPCitemdb trial（免 key、限流嚴，失敗就跳過）：多半只有品名。
      progress('upc');
      final upc = await _getJson(
        transport,
        Uri.https('api.upcitemdb.com', '/prod/trial/lookup', {'upc': barcode}),
      );
      if (upc != null) {
        sawNetwork = true;
        final items = upc['items'];
        if (items is List && items.isNotEmpty && items.first is Map) {
          final item = (items.first as Map).cast<String, dynamic>();
          final title = (item['title'] as String?)?.trim() ?? '';
          if (title.isNotEmpty) {
            names.add(title);
            candidates.add(
              BarcodeCandidate(
                CachedFood(
                  barcode: barcode,
                  name: title,
                  brand: (item['brand'] as String?)?.trim(),
                  source: 'upcitemdb',
                ),
                source: 'UPCitemdb',
                exactBarcode: true,
              ),
            );
          }
        }
      }

      // 5. 網頁搜尋條碼數字找品名（Bing HTML；DDG 會擋 bot，實測 202）。
      // Web 版受 CORS 限制會失敗，自動跳過。
      if (names.isEmpty) {
        progress('web');
        final titles = await _webSearchTitles(transport, barcode);
        if (titles != null) {
          sawNetwork = true;
          names.addAll(titles);
        }
      }

      // 6. 用找到的品名搜 OFF 營養素，當候選給使用者確認（不自動存）。
      if (names.isNotEmpty) {
        progress('nameSearch');
        for (final name in names.toSet().take(2)) {
          final found = await _offSearch(transport, name);
          if (found == null) continue;
          sawNetwork = true;
          for (final hit in found.take(3)) {
            final food = parseOffProduct(barcode, hit);
            if (food.name.isEmpty || !food.hasCore) continue;
            candidates.removeWhere(
              (c) => c.food.name == food.name && !c.food.hasCore,
            );
            if (candidates.any((c) => c.food.name == food.name)) continue;
            candidates.add(BarcodeCandidate(food, source: 'Open Food Facts'));
          }
        }
        // 只有品名、沒有營養素候選時，也把品名給 UI 預填。
        if (candidates.isEmpty) {
          candidates.add(
            BarcodeCandidate(
              CachedFood(barcode: barcode, name: names.first, source: 'web'),
              source: 'Web',
            ),
          );
        }
      }
    } finally {
      if (client == null) transport.close();
    }

    if (partial != null) {
      return BarcodeResult(
        BarcodeStatus.incomplete,
        food: partial,
        candidates: candidates,
        tried: tried,
      );
    }
    if (candidates.isNotEmpty) {
      return BarcodeResult(
        BarcodeStatus.incomplete,
        candidates: candidates,
        tried: tried,
      );
    }
    return BarcodeResult(
      sawNetwork ? BarcodeStatus.notFound : BarcodeStatus.offline,
      tried: tried,
    );
  }

  Future<Map<String, dynamic>?> _getJson(http.Client transport, Uri uri) async {
    try {
      final response = await transport
          .get(
            uri,
            headers: {
              if (!kIsWeb) 'User-Agent': userAgent,
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 404) return {}; // 連得到、只是沒有
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      return decoded is Map ? decoded.cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>?> _offSearch(
    http.Client transport,
    String query,
  ) async {
    final json = await _getJson(
      transport,
      Uri.https('search.openfoodfacts.org', '/search', {
        'q': query,
        'page_size': '5',
        'fields': 'code,product_name,product_name_zh,brands,serving_quantity,serving_quantity_unit,nutriments',
      }),
    );
    final hits = json?['hits'];
    if (hits is! List) return null;
    return [
      for (final h in hits)
        if (h is Map) h.cast<String, dynamic>(),
    ];
  }

  Future<List<String>?> _webSearchTitles(
    http.Client transport,
    String barcode,
  ) async {
    try {
      final response = await transport
          .get(
            Uri.https('www.bing.com', '/search', {'q': '"$barcode"'}),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36',
            },
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      return parseWebSearchTitles(
        utf8.decode(response.bodyBytes, allowMalformed: true),
        barcode,
      );
    } catch (_) {
      return null;
    }
  }
}

/// 把 Open Food Facts 的 product 解析成每 100g。獨立成函式是為了能單獨測試，
/// 不用真的連網就能驗證解析對不對（見檔案最下面的測試案例）。
CachedFood parseOffProduct(String barcode, Map<String, dynamic> product) {
  final nutriments =
      (product['nutriments'] as Map?)?.cast<String, dynamic>() ?? {};

  double? num_(String key) {
    final v = nutriments[key];
    final n = _asDouble(v);
    return n != null && n.isFinite && n >= 0 ? n : null;
  }

  final serving = _asDouble(product['serving_quantity']);
  final servingGrams = serving != null && serving.isFinite && serving > 0
      ? serving
      : null;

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
    brand: product['brands'] is List
        ? (product['brands'] as List).join(', ')
        : (product['brands'] as String?)?.trim(),
    kcal100g: kcal,
    protein100g: per100('proteins'),
    carbs100g: per100('carbohydrates'),
    fat100g: per100('fat'),
    sugar100g: per100('sugars'),
    fiber100g: per100('fiber'),
    saturatedFat100g: per100('saturated-fat'),
    sodiumMg100g: sodiumG == null ? null : sodiumG * 1000,
    servingGrams: servingGrams,
    unit: product['serving_quantity_unit']?.toString().toLowerCase() == 'ml'
        ? 'ml'
        : 'g',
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

/// 從 Bing 搜尋結果 HTML 抽標題當品名候選。純函式方便測試。
List<String> parseWebSearchTitles(String html, String barcode) {
  final titles = <String>[];
  for (final m in RegExp(
    r'<h2[^>]*><a[^>]*>(.*?)</a>',
    dotAll: true,
  ).allMatches(html)) {
    var title = m.group(1) ?? '';
    title = title.replaceAll(RegExp(r'<[^>]+>'), '');
    title = title
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .trim();
    // 去掉站名後綴與只剩條碼數字的標題。
    title = title.split(RegExp(r'\s[-|–]\s')).first.trim();
    final digitsOnly = title.replaceAll(RegExp(r'[^0-9]'), '');
    if (title.length < 3 || digitsOnly == barcode) continue;
    if (!titles.contains(title)) titles.add(title);
    if (titles.length >= 5) break;
  }
  return titles;
}
