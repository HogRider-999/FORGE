typedef LabelBox = ({double x, double y, double h, String text});
List<String> labelRows(List<LabelBox> boxes) {
  final rows = <List<LabelBox>>[];
  for (final b in [...boxes]..sort((a, b) => a.y.compareTo(b.y))) {
    if (rows.isEmpty ||
        (rows.last.first.y - b.y).abs() > rows.last.first.h * .6) {
      rows.add([]);
    }
    rows.last.add(b);
  }
  return [
    for (final row in rows)
      (row..sort((a, b) => a.x.compareTo(b.x))).map((b) => b.text).join(' '),
  ];
}

class ParsedLabel {
  ParsedLabel(
    this.values,
    this.unit,
    this.perServing,
    this.servingGrams,
    this.servingsPerPack,
    this.uncertain,
  );
  final Map<String, double> values;
  final String unit;
  final bool perServing, uncertain;
  final double? servingGrams, servingsPerPack;
  Map<String, double> get per100g => perServing
      ? (servingGrams == null || servingGrams! <= 0
            ? {}
            : values.map((k, v) => MapEntry(k, v * 100 / servingGrams!)))
      : values;
  bool get hasCore =>
      ['kcal', 'protein', 'fat', 'carbs'].every(values.containsKey);
}

class LabelOcrParser {
  static const keys = {
    'saturatedFat': '飽和脂肪|saturatedfat|saturates',
    'transFat': '反式脂肪|transfat',
    'fiber': '膳食纖維|纖維|fib[er]+',
    'sugar': '糖|sugars?',
    'protein': '蛋白質|protein',
    'carbs': '碳水化合物|carb',
    'fat': '脂肪|fat',
    'sodiumMg': '鈉|sodium',
    'kcal': '熱量|能量|calories|energy',
  };
  static ParsedLabel parse(List<String> lines) {
    final rows = lines
        .map(
          (s) => s
              .toLowerCase()
              .replaceAllMapped(
                RegExp('[０-９]'),
                (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 65248),
              )
              .replaceAll('．', '.')
              .replaceAllMapped(RegExp(r'(\d)\s+(?=\d)'), (m) => '${m[1]}|')
              .replaceAll(RegExp(r'\s+'), '')
              .replaceAll('毫克', 'mg')
              .replaceAll('毫升', 'ml')
              .replaceAll('公克', 'g')
              .replaceAll('克', 'g'),
        )
        .toList();
    final text = rows.join('\n');
    double? find(String pattern) =>
        double.tryParse(RegExp(pattern).firstMatch(text)?[1] ?? '');
    final size = find(
      r'(?:每一?份量|servingsize)[:：]?(?:[^\d\n]*)(\d+(?:\.\d+)?)(?:g|ml)',
    );
    final count =
        find(r'(?:本包裝含|servingspercontainer)[:：]?(\d+(?:\.\d+)?)') ??
        find(r'(\d+(?:\.\d+)?)servingspercontainer');
    final header = rows
        .where(
          (s) =>
              !s.contains('servingsize') &&
              !s.contains('份量') &&
              !keys.values.any((key) => RegExp(key).hasMatch(s)),
        )
        .join('\n');
    final hundred = RegExp('100(?:g|ml)').firstMatch(header);
    final first = header.indexOf(RegExp('每份|perserving'));
    final serving = hundred == null;
    final unit = hundred == null
        ? (text.contains('ml') ? 'ml' : 'g')
        : (hundred[0]!.endsWith('ml') ? 'ml' : 'g');
    final values = <String, double>{};
    bool unsure = serving && size == null;
    for (final row in rows) {
      if (row.contains('unsaturated') ||
          row.contains('不飽和') ||
          row.contains('added') ||
          row.contains('caloriesfromfat')) {
        continue;
      }
      final key = keys.entries
          .where((k) => RegExp(k.value).hasMatch(row))
          .firstOrNull
          ?.key;
      if (key == null) continue;
      final numbers = RegExp(r'(\d+(?:\.\d+)?)(kcal|kj|mg|g|%|大卡)?')
          .allMatches(row.replaceAll(RegExp('(?:每|per)100(g|ml)'), ''))
          .where((m) => m[2] != '%')
          .toList();
      if (numbers.isEmpty) continue;
      if (key == 'kcal' && numbers.any((m) => m[2] == 'kcal')) {
        numbers.removeWhere((m) => m[2] == 'kj');
      }
      if (numbers.length > 1 || row.contains('<')) unsure = true;
      final m = hundred != null && (first < 0 || first < hundred.start)
          ? numbers.last
          : numbers.first;
      var value = double.parse(m[1]!);
      if (key == 'kcal' && m[2] == 'kj') value /= 4.184;
      if (key == 'sodiumMg' && m[2] == 'g') value *= 1000;
      if (key != 'sodiumMg' && m[2] == 'mg') value /= 1000;
      values.putIfAbsent(key, () => value);
    }
    return ParsedLabel(values, unit, serving, size, count, unsure);
  }
}
