import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/foods/barcode_lookup.dart';
import 'package:forge/features/wellness/foods/barcodes.dart';
import 'package:forge/features/wellness/foods/catalog.dart';
import 'package:forge/features/wellness/foods/food_search.dart';
import 'package:forge/features/wellness/foods/label_ocr_parser.dart';
import 'package:forge/features/wellness/foods/smart_input.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('EAN and UPC validate including leading zeroes', () {
    for (final code in [
      '96385074',
      '036000291452',
      '0036000291452',
      '04252614',
      '3017620422003',
    ]) {
      expect(validBarcode(code), true, reason: code);
    }
    for (final code in [
      '00000000',
      '036000291453',
      '3017620422002',
      '123456789',
      'x1234567',
    ]) {
      expect(validBarcode(code), false);
    }
  });
  test('OCR handles units, missing values, columns and box order', () {
    final a = LabelOcrParser.parse([
      'Serving size 250 ml',
      '2 servings per container',
      'Energy 418.4 kJ',
      'Protein 10g',
      'Dietary Fiber 1g',
      'Sodium 0.1g',
    ]);
    expect(a.unit, 'ml');
    expect(a.servingsPerPack, 2);
    expect(a.per100g['kcal'], closeTo(40, 0.01));
    expect(a.per100g['sodiumMg'], 40);
    expect(a.per100g['fiber'], .4);
    expect(a.per100g.containsKey('fat'), false);
    final b = LabelOcrParser.parse([
      '每100毫升 每份',
      '糖 4g 10g',
      '飽和脂肪 1g 2g',
      '脂肪 2g 4g',
      '鈉 100毫克 200毫克',
    ]);
    expect(b.per100g, {
      'sugar': 4,
      'saturatedFat': 1,
      'fat': 2,
      'sodiumMg': 100,
    });
    expect(
      LabelOcrParser.parse(['Per 100g', 'Total carbohydrate 100g'])
          .per100g['carbs'],
      100,
    );
    expect(
      labelRows([
        (x: 100.0, y: 10.0, h: 12.0, text: '10g'),
        (x: 1.0, y: 11.0, h: 10.0, text: 'Protein'),
      ]),
      ['Protein 10g'],
    );
  });
  test('Smart input splits languages and never guesses bottle weights', () {
    final parts = FoodPhrase.parse(
      '豆漿 2 瓶 + 飯糰 1 個, Rice 200g, chicken breast 150g and Oats 50g and milk 250ml',
    );
    expect(parts.map((e) => e.quantity), [2, 1, 200, 150, 50, 250]);
    const milk = ForgeFood(
      id: 'm',
      name: 'Milk',
      source: FoodSource.custom,
      unit: 'ml',
      servingGrams: 125,
    );
    expect(parts.first.amount(milk), isNull);
    expect(parts.last.amount(milk), 250);
    expect(parts.last.candidates([milk]).single, milk);
  });
  test(
    'Legacy sidecar, OFF cache, manual binding, JSON restore and deletion',
    () async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final side = sqlite3.openInMemory();
      addTearDown(side.close);
      side.execute(
        'CREATE TABLE catalog (key TEXT PRIMARY KEY,payload TEXT NOT NULL)',
      );
      side.execute('INSERT INTO catalog VALUES (?,?)', [
        'local:m',
        jsonEncode({
          'id': 'm',
          'source': 'custom',
          'name': 'Milk',
          'kcal': 50,
          'protein': 3,
          'fat': 2,
          'carbs': 5,
        }),
      ]);
      final catalog = FoodCatalog.attach(db, side);
      expect(catalog.all().single.name, 'Milk');
      var requests = 0;
      final lookup = BarcodeLookup(
        cache: catalog,
        client: MockClient((request) async {
          requests++;
          if (request.url.toString().contains('96385074')) {
            return http.Response('{}', 404);
          }
          if (request.url.toString().contains('3017620422003')) {
            return http.Response('{}', 503);
          }
          return http.Response(
            jsonEncode({
              'status': 1,
              'product': {
                'product_name': 'Test',
                'nutriments': {
                  'energy-kcal_100g': 100,
                  'proteins_100g': 4,
                  'carbohydrates_100g': 6,
                  'fat_100g': 5,
                },
              },
            }),
            200,
          );
        }),
      );
      expect((await lookup.lookup('036000291452')).status, BarcodeStatus.found);
      expect((await lookup.lookup('0036000291452')).fromCache, true);
      expect(
        (await lookup.lookup('3017620422003')).status,
        BarcodeStatus.offline,
      );
      expect((await lookup.lookup('96385074')).status, BarcodeStatus.notFound);
      const item = ForgeFood(
        id: 'manual',
        name: 'Oats',
        source: FoodSource.labelOcr,
        barcode: '96385074',
        kcal100g: 400,
        protein100g: 14,
        fat100g: 5,
        carbs100g: 60,
      );
      catalog.save(item, favorite: true, portion: 35);
      expect((await lookup.lookup('96385074')).fromCache, true);
      expect(requests, greaterThan(3)); // fallback chain tries more sources
      final now = DateTime.now();
      final zip = PortableJson.toArchive(
        PortableJson.encode(BackupExporter(db).export(createdAt: now)),
      );
      final restore = ForgeDatabase.open(':memory:');
      addTearDown(restore.close);
      final dir = await Directory.systemTemp.createTemp('forge_library');
      addTearDown(() => dir.delete(recursive: true));
      await BackupRestorer(restore)
          .replace(zip, confirmed: true, safetyDirectory: dir, now: now);
      final restored = FoodCatalog.attach(restore, side);
      expect(restored.library.byCode('96385074')?.name, 'Oats');
      expect(restored.library.amount(item), 35);
      expect(restored.library.starred(item), true);
      restored.remove(item);
      expect(restored.library.byCode('96385074'), isNull);
    },
  );
}
