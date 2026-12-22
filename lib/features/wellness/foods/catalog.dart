import 'dart:convert';
import 'dart:isolate';

import 'package:sqlite3/common.dart';
import 'package:uuid/uuid.dart';

import '../../../infrastructure/forge_database.dart';
import 'barcode_lookup.dart';
import 'library.dart';
import 'barcodes.dart';
import 'food_search.dart';
import 'taiwan_fda_import.dart';

class FoodCatalog implements BarcodeCache {
  static Future<CommonDatabase>? _catalog;
  static Future<FoodCatalog> open(ForgeDatabase owner) async {
    try {
      final db = await (_catalog ??= ForgeDatabase.openCatalog());
      return FoodCatalog.attach(owner, db);
    } catch (_) {
      _catalog = null;
      rethrow;
    }
  }

  FoodCatalog.attach(this.owner, this.db) {
    db.execute(
      'CREATE TABLE IF NOT EXISTS catalog (key TEXT PRIMARY KEY, payload TEXT NOT NULL)',
    );
    if (owner.preference(FoodLibrary.key) == null) {
      final data = FoodLibrary({});
      for (final r in db.select(
        "SELECT * FROM catalog WHERE key LIKE 'local:%' OR key LIKE 'off:%' ORDER BY rowid DESC",
      )) {
        final m = jsonDecode(r['payload'] as String) as FoodData;
        final food = (r['key'] as String).startsWith('off:')
            ? ForgeFood.fromBarcodeMap(m)
            : FoodLibrary.food(m);
        if (food.barcode != null &&
            (!validBarcode(food.barcode!) ||
                data.byCode(food.barcode!) != null)) {
          continue;
        }
        data.save(food);
      }
      _commit(data);
    }
  }
  final CommonDatabase db;
  final ForgeDatabase owner;
  FoodLibrary get library =>
      FoodLibrary.decode(owner.preference(FoodLibrary.key));
  void _commit(FoodLibrary data) {
    final raw = jsonEncode(data.items);
    FoodLibrary.decode(raw);
    owner.setPreference(FoodLibrary.key, raw);
  }

  void _put(String key, Map<String, Object?> data) => db.execute(
    'INSERT OR REPLACE INTO catalog(key,payload) VALUES (?,?)',
    [key, jsonEncode(data)],
  );
  void save(ForgeFood f, {bool? favorite, double? portion}) =>
      _commit(library..save(f, favorite: favorite, portion: portion));
  void remove(ForgeFood f) {
    final l = library;
    l.items.remove(f.dedupeKey);
    _commit(l);
  }

  @override
  Future<CachedFood?> get(String barcode) async {
    final f = library.byCode(barcode);
    if (f == null) return null;
    return CachedFood(
      barcode: barcode,
      name: f.name,
      brand: f.brand,
      kcal100g: f.kcal100g,
      carbs100g: f.carbs100g,
      protein100g: f.protein100g,
      fat100g: f.fat100g,
      sugar100g: f.sugar100g,
      sodiumMg100g: f.sodiumMg100g,
      fiber100g: f.fiber100g,
      saturatedFat100g: f.saturatedFat100g,
      servingGrams: f.servingGrams,
      unit: f.unit,
    );
  }

  @override
  Future<void> put(CachedFood food) async {
    if (library.byCode(food.barcode) == null) {
      final data = food.toMap();
      final next = library;
      final key = 'barcode:${food.barcode}';
      final moved = next.items.remove(key);
      if (moved != null) {
        final id = const Uuid().v4();
        moved['id'] = id;
        next.items['barcode:$id'] = moved;
      }
      next.save(ForgeFood.fromBarcodeMap(data));
      _commit(next);
    }
  }

  List<ForgeFood> all() {
    final data = library;
    final foods = data.items.values.map(FoodLibrary.food).toList();
    for (final row in db.select(
      "SELECT payload FROM catalog WHERE key LIKE 'tw:%'",
    )) {
      final f = ForgeFood.fromTaiwanMap(
        jsonDecode(row['payload'] as String) as FoodData,
      );
      if (!data.items.containsKey(f.dedupeKey)) foods.add(f);
    }
    return foods;
  }

  Future<int> refresh() async {
    final foods = await Isolate.run<TaiwanFdaResult>(TaiwanFdaImport.fetch)
        .timeout(const Duration(seconds: 60));
    if (!foods.foods.any((f) => f.hasCore)) {
      throw const FormatException('No usable records');
    }
    db.execute('BEGIN IMMEDIATE');
    try {
      for (final f in foods.foods) {
        _put('tw:${f.id}', f.toMap());
      }
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    return foods.foods.length;
  }
}
