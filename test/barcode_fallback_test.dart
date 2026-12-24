import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:forge/features/wellness/foods/barcode_lookup.dart';

class _Cache implements BarcodeCache {
  final stored = <String, CachedFood>{};
  @override
  Future<CachedFood?> get(String barcode) async => stored[barcode];
  @override
  Future<void> put(CachedFood food) async => stored[food.barcode] = food;
}

http.Response _json(Object body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test(
    'OFF miss falls through UPC name to OFF name-search candidate',
    () async {
      final cache = _Cache();
      final client = MockClient((req) async {
        final url = req.url.toString();
        if (url.contains('/api/v2/product/')) {
          return _json({'status': 0});
        }
        if (url.contains('search.openfoodfacts.org')) {
          if (req.url.queryParameters['q']!.startsWith('code:')) {
            return _json({'hits': []});
          }
          return _json({
            'hits': [
              {
                'code': '999',
                'product_name': 'Taiwan Pudding',
                'brands': ['Uni-President'],
                'nutriments': {
                  'energy-kcal_100g': 120,
                  'proteins_100g': 3,
                  'carbohydrates_100g': 20,
                  'fat_100g': 3.5,
                },
              },
            ],
          });
        }
        if (url.contains('upcitemdb')) {
          return _json({
            'items': [
              {'title': 'Taiwan Pudding', 'brand': 'Uni-President'},
            ],
          });
        }
        return http.Response('not found', 404);
      });
      final result = await BarcodeLookup(
        cache: cache,
        client: client,
      ).lookup('4710088412300');
      expect(result.status, BarcodeStatus.incomplete);
      expect(
        result.tried,
        containsAll(['off', 'offSearch', 'upc', 'nameSearch']),
      );
      expect(result.candidates.any((c) => c.food.hasCore), isTrue);
      // Candidates are never auto-saved.
      expect(cache.stored, isEmpty);
    },
  );

  test('web search titles parsed, barcode-only titles dropped', () {
    final titles = parseWebSearchTitles(
      '<h2><a href="x">4710088412300</a></h2>'
          '<h2><a href="y"><strong>統一布丁</strong> 100g - 蝦皮購物</a></h2>',
      '4710088412300',
    );
    expect(titles, ['統一布丁 100g']);
  });

  test(
    'all sources unreachable is offline, reachable miss is notFound',
    () async {
      final offline = await BarcodeLookup(
        cache: _Cache(),
        client: MockClient((_) async => http.Response('x', 503)),
      ).lookup('4710088412300');
      expect(offline.status, BarcodeStatus.offline);

      final miss = await BarcodeLookup(
        cache: _Cache(),
        client: MockClient((req) async {
          if (req.url.host == 'www.bing.com') {
            return http.Response('<html></html>', 200);
          }
          return _json({'status': 0, 'hits': [], 'items': []});
        }),
      ).lookup('4710088412300');
      expect(miss.status, BarcodeStatus.notFound);
    },
  );
}
