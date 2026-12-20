import 'dart:convert';
import 'dart:isolate';

import 'package:sqlite3/common.dart';

import '../../../infrastructure/forge_database.dart';
import 'FORGE_Barcode_Lookup.dart';
import 'FORGE_Food_Search.dart';
import 'FORGE_Taiwan_FDA_Import.dart';

class FoodCatalog implements BarcodeCache {
  static Future<FoodCatalog>? _instance;
  static Future<FoodCatalog> open() => _instance ??= _load();
  static Future<FoodCatalog> _load() async {
    final db = await ForgeDatabase.openCatalog();
    db.execute(
      'CREATE TABLE IF NOT EXISTS catalog (key TEXT PRIMARY KEY, payload TEXT NOT NULL)',
    );
    return FoodCatalog._(db);
  }

  FoodCatalog._(this.db);
  final CommonDatabase db;
  void _put(String key, Map<String, Object?> data) {
    db.execute('INSERT OR REPLACE INTO catalog(key,payload) VALUES (?,?)', [
      key,
      jsonEncode(data),
    ]);
  }

  @override
  Future<CachedFood?> get(String barcode) async {
    final row = db.select('SELECT payload FROM catalog WHERE key=?', [
      'off:$barcode',
    ]).firstOrNull;
    return row == null
        ? null
        : CachedFood.fromMap(
            jsonDecode(row['payload'] as String) as Map<String, dynamic>,
          );
  }

  @override
  Future<void> put(CachedFood food) async =>
      _put('off:${food.barcode}', food.toMap());
  void save(ForgeFood f) => _put('local:${f.id}', {
    'id': f.id,
    'name': f.name,
    'source': f.source.name,
    'serving': f.servingGrams,
    ...f.nutrientsForGrams(100),
  });
  List<ForgeFood> all() {
    return db.select('SELECT * FROM catalog ORDER BY rowid DESC').map((r) {
      final key = r['key'] as String;
      final m = jsonDecode(r['payload'] as String) as Map<String, dynamic>;
      if (key.startsWith('off:')) return ForgeFood.fromBarcodeMap(m);
      if (key.startsWith('tw:')) return ForgeFood.fromTaiwanMap(m);
      double? n(String k) => (m[k] as num?)?.toDouble();
      return ForgeFood(
        id: m['id'] as String,
        name: m['name'] as String,
        source: FoodSource.values.byName(m['source'] as String),
        servingGrams: n('serving'),
        kcal100g: n('kcal'),
        protein100g: n('protein'),
        carbs100g: n('carbs'),
        fat100g: n('fat'),
        sugar100g: n('sugar'),
        fiber100g: n('fiber'),
        sodiumMg100g: n('sodiumMg'),
        transFat100g: n('transFat'),
        saturatedFat100g: n('saturatedFat'),
      );
    }).toList();
  }

  Future<int> refresh() async {
    final foods = await Isolate.run<TaiwanFdaResult>(TaiwanFdaImport.fetch)
        .timeout(const Duration(seconds: 60));
    if (!foods.foods.any((f) => f.hasCore))
      throw const FormatException('No usable records');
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
