import 'dart:convert';

import 'barcodes.dart';
import 'food_search.dart';

typedef FoodData = Map<String, dynamic>;

class FoodLibrary {
  static const key = 'nutrition_library_v2';
  final Map<String, FoodData> items;
  FoodLibrary(this.items);
  factory FoodLibrary.decode(String? raw) {
    if (raw == null) return FoodLibrary({});
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final entries = data.cast<String, FoodData>();
    final codes = <String>{};
    for (final entry in entries.entries) {
      final f = food(entry.value);
      if (f.id.isEmpty ||
          entry.key != f.dedupeKey ||
          (f.barcode != null &&
              (!validBarcode(f.barcode!) ||
                  !codes.add(barcodeKey(f.barcode!)))) ||
          f
              .nutrientsForGrams(100)
              .values
              .whereType<double>()
              .any((v) => !v.isFinite || v < 0) ||
          !['ml', 'g'].contains(f.unit) ||
          f.useCount < 0 ||
          (f.servingGrams != null &&
              (!f.servingGrams!.isFinite || f.servingGrams! < 0)) ||
          ((entry.value['portion'] as num?) ?? 1) <= 0) {
        throw const FormatException('Invalid local product');
      }
    }
    return FoodLibrary(Map.of(entries));
  }
  static ForgeFood food(FoodData m) {
    double? n(String k) => (m[k] as num?)?.toDouble();
    return ForgeFood(
      id: m['id'] as String,
      name: m['name'] as String,
      source: FoodSource.values.byName(m['source'] as String),
      barcode: m['barcode'] as String?,
      unit: m['unit'] as String? ?? 'g',
      servingGrams: n('serving'),
      packServings: n('pack'),
      brand: m['brand'] as String?,
      aliases: List<String>.from(m['aliases'] ?? []),
      kcal100g: n('kcal'),
      protein100g: n('protein'),
      carbs100g: n('carbs'),
      fat100g: n('fat'),
      fiber100g: n('fiber'),
      sugar100g: n('sugar'),
      saturatedFat100g: n('saturatedFat'),
      transFat100g: n('transFat'),
      sodiumMg100g: n('sodiumMg'),
      useCount: m['uses'] as int? ?? 0,
      lastUsedAt: DateTime.tryParse(m['used'] as String? ?? ''),
    );
  }

  void save(ForgeFood f, {bool? favorite, double? portion}) {
    final k = f.dedupeKey;
    if (f.barcode != null) {
      if (!validBarcode(f.barcode!)) {
        throw const FormatException('Invalid barcode');
      }
      final old = byCode(f.barcode!);
      if (old != null && old.dedupeKey != k) {
        throw StateError('Barcode already assigned');
      }
    }
    final prior = items[k];
    items[k] = {
      'id': f.id,
      'source': f.source.name,
      'name': f.name,
      'unit': f.unit,
      'brand': f.brand,
      'aliases': f.aliases,
      'barcode': f.barcode,
      'serving': f.servingGrams,
      'pack': f.packServings,
      ...f.nutrientsForGrams(100),
      'favorite': favorite ?? prior?['favorite'] ?? false,
      'portion':
          portion ?? (prior?['unit'] == f.unit ? (prior?['portion']) : null),
      'uses': ((prior?['uses'] as int?) ?? 0) + (portion == null ? 0 : 1),
      'used': portion == null
          ? (prior?['used'])
          : DateTime.now().toUtc().toIso8601String(),
    };
  }

  /// 手動當日紀錄（只有整份熱量/巨量營養、沒有克數）同步進食品庫，
  /// 之後在搜尋頁找得到、點了就能重用，不必只靠最近紀錄。
  ///
  /// 一份手動紀錄存成「100 g 一份」：預設份量就是 100，記錄時原樣
  /// 還原當初輸入的數值；改成 50/200 就是半份/兩份，比例縮放。
  /// 同名（正規化後相同）只更新既有的手動食品，不新增重複筆；
  /// [previousName] 是原地編輯改名時傳入，舊的手動食品會搬到新名，
  /// 收藏與使用次數保留。
  ///
  /// 不碰條碼綁定：手動食品永遠不帶 barcode，也永遠不覆寫帶條碼的
  /// 食品（同名條碼食品、或手動食品後來在核對頁綁了條碼，都另存
  /// 一筆無條碼的手動食品）。核對頁建立的自訂/OCR 食品是每 100 g
  /// 的真實數值，同名也不覆寫，避免整份數值污染它。
  ///
  /// 回傳存好的食品；名稱是「食品 · 150 g」這種食品庫記錄產生的
  /// 份量後綴（本來就在庫裡）或數值無效時回傳 null、不寫入。
  ForgeFood? saveManual({
    required String name,
    required double kcal,
    required double protein,
    required double carbs,
    required double fat,
    String? previousName,
  }) {
    final trimmed = name.trim();
    final key = _manualKey(trimmed);
    if (key.isEmpty ||
        [kcal, protein, carbs, fat].any((v) => !v.isFinite || v < 0) ||
        RegExp(r'^.+ · [0-9.]+ (g|ml)$').hasMatch(trimmed)) {
      return null;
    }
    final existing = _manualNamed(key);
    final previous = previousName == null
        ? null
        : _manualNamed(_manualKey(previousName));
    final moved = previous != null && previous.dedupeKey != existing?.dedupeKey;
    final favorite =
        (existing != null && starred(existing)) || (moved && starred(previous));
    final movedUses = moved ? previous.useCount : 0;
    if (moved) items.remove(previous.dedupeKey);
    final food = ForgeFood(
      id: existing?.id ?? _manualId(key),
      name: trimmed,
      aliases: _manualAliases(trimmed),
      source: FoodSource.custom,
      servingGrams: 100,
      kcal100g: kcal,
      protein100g: protein,
      carbs100g: carbs,
      fat100g: fat,
    );
    save(food, favorite: favorite, portion: 100);
    if (movedUses > 0) {
      final stored = items[food.dedupeKey]!;
      stored['uses'] = ((stored['uses'] as int?) ?? 0) + movedUses;
    }
    return food;
  }

  /// 這筆是不是手動當日紀錄同步進來的食品（id 前綴標記，
  /// 經過收藏/記錄等一般 save 也會保留）。
  static bool isManual(ForgeFood f) =>
      f.source == FoodSource.custom && f.id.startsWith('manual:');

  /// 同名、無條碼的手動食品；帶條碼或核對頁建立的同名食品不算，
  /// 手動同步不能覆寫它們。
  ForgeFood? _manualNamed(String key) {
    final matches = [
      for (final m in items.values)
        if (food(m) case final f
            when isManual(f) && f.barcode == null && _manualKey(f.name) == key)
          f,
    ]..sort((a, b) => a.id.length.compareTo(b.id.length));
    return matches.firstOrNull;
  }

  /// 新手動食品的 id。`manual:<正規化名稱>` 讓同名自然落到同一筆；
  /// 若該 id 已被帶條碼的食品占用（手動食品後來綁了條碼），
  /// 換一個序號 id，絕不覆寫條碼綁定。
  String _manualId(String key) {
    var id = 'manual:$key';
    for (var n = 2; items.containsKey('custom:$id'); n++) {
      id = 'manual:$key:$n';
    }
    return id;
  }

  /// 雙語 alias：中文名含已知關鍵字就補英文（雞胸便當 -> chicken），
  /// 英文名含已知食物詞就補中文（Chicken bowl -> 雞肉），
  /// 這樣中英文介面搜尋都找得到手動食品。每次存檔重新產生，
  /// 改名後不會留下舊名的 alias。
  static List<String> _manualAliases(String name) {
    final words = name
        .toLowerCase()
        .split(RegExp(r'[^a-z]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    bool wordMatches(String word, String keyword) =>
        word == keyword ||
        word == '${keyword}s' ||
        word == '${keyword}es' ||
        (keyword.endsWith('y') &&
            word == '${keyword.substring(0, keyword.length - 1)}ies');
    final aliases = <String>{};
    for (final entry in FoodSearch.englishKeywords.entries) {
      if (entry.value.any(name.contains)) aliases.add(entry.key);
      final keyWords = entry.key.split(' ');
      for (var i = 0; i + keyWords.length <= words.length; i++) {
        if ([
          for (var j = 0; j < keyWords.length; j++)
            wordMatches(words[i + j], keyWords[j]),
        ].every((m) => m)) {
          aliases.addAll(entry.value);
          break;
        }
      }
    }
    aliases.removeWhere((a) => _manualKey(a) == _manualKey(name));
    return (aliases.toList()..sort((a, b) => b.length.compareTo(a.length)))
        .take(12)
        .toList();
  }

  /// 與 FoodSearch 搜尋相同的正規化（全形轉半形、去空白標點、
  /// 英文小寫），同名判定才會跟搜尋看到的一致。
  static String _manualKey(String raw) {
    final buf = StringBuffer();
    for (final rune in raw.trim().runes) {
      var r = rune;
      if (r >= 0xFF01 && r <= 0xFF5E) r -= 0xFEE0;
      if (r == 0x3000) continue;
      final ch = String.fromCharCode(r).toLowerCase();
      if (ch.trim().isEmpty) continue;
      if ('-_/()（）[]・·.,，。、:：;；'.contains(ch)) continue;
      buf.write(ch);
    }
    return buf.toString();
  }

  ForgeFood? byCode(String code) {
    for (final m in items.values) {
      final b = m['barcode'] as String?;
      if (b != null && barcodeKey(b) == barcodeKey(code)) return food(m);
    }
    return null;
  }

  bool starred(ForgeFood f) => items[f.dedupeKey]?['favorite'] == true;
  double amount(ForgeFood f) =>
      (items[f.dedupeKey]?['portion'] as num?)?.toDouble() ??
      f.servingGrams ??
      100;
  List<ForgeFood> ranked(DateTime now) {
    double score(ForgeFood f) =>
        f.useCount * 7 / (7 + now.difference(f.lastUsedAt ?? now).inDays.abs());
    return items.values
        .map(food)
        .where((f) => f.hasCore && (starred(f) || f.useCount > 0))
        .toList()
      ..sort((a, b) => score(b).compareTo(score(a)));
  }
}
