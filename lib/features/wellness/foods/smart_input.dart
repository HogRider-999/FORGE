import 'food_search.dart';

class FoodPhrase {
  FoodPhrase(this.name, this.quantity, this.unit);
  final String name, unit;
  final double? quantity;
  static List<FoodPhrase> parse(String text) => text
      .split(RegExp(r'\s*(?:[,，、+\n]|\band\b|以及)\s*', caseSensitive: false))
      .where((s) => s.trim().isNotEmpty)
      .map((s) {
        final m = RegExp(
          r'^(.+?)\s*(\d+(?:\.\d+)?)\s*(kg|ml|g|l|公克|克|毫升|瓶|個|份|servings?|bottles?|pieces?)$',
          caseSensitive: false,
        ).firstMatch(s.trim());
        if (m == null) return FoodPhrase(s.trim(), null, '');
        final u = m[3]!.toLowerCase();
        return FoodPhrase(
          m[1]!.trim(),
          double.parse(m[2]!) * (['kg', 'l'].contains(u) ? 1000 : 1),
          switch (u) {
            'kg' || '克' || '公克' => 'g',
            'l' || '毫升' => 'ml',
            _ => u,
          },
        );
      })
      .toList();
  double? amount(ForgeFood f) => unit == f.unit
      ? quantity
      : unit == '份' || unit.startsWith('serving')
      ? f.servingGrams == null
            ? null
            : quantity! * f.servingGrams!
      : null;
  List<ForgeFood> candidates(List<ForgeFood> all) {
    final exact = FoodSearch.search(
      all,
      name,
      limit: 6,
    ).map((h) => h.food).toList();
    if (exact.isNotEmpty) return exact;
    final q = name.toLowerCase();
    if (q.length < 3) return [];
    Set<String> pairs(String s) => {
      for (int i = 1; i < s.length; i++) s.substring(i - 1, i + 1),
    };
    final a = pairs(q);
    double score(ForgeFood f) {
      final b = pairs(f.name.toLowerCase());
      return 2 * a.intersection(b).length / (a.length + b.length);
    }

    return (all.where((f) => score(f) >= .45).toList()
          ..sort((a, b) => score(b).compareTo(score(a))))
        .take(5)
        .toList();
  }
}
