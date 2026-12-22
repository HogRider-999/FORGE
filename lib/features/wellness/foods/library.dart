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
