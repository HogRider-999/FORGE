// FORGE — Label OCR 解析器（營養標示用，不是成分表）
// 搭配 FORGE_Nutrition_V2_混合式設計.md 第 6 節
//
// 用法：把 google_mlkit_text_recognition 掃到的文字（按行）丟進
// LabelOcrParser.parse(lines)，得到每 100g 的數值 + 需要人工確認的警告。
// 儲存前一定要顯示預覽讓使用者確認、修正後才存進 custom_foods。
//
// ML Kit 中文模型提醒（最常踩的坑）：
// - 預設只有拉丁文，中文要另外加 Chinese 模型，否則「蛋白質、碳水化合物」辨識很差
//   Android: 加 com.google.mlkit:text-recognition-chinese
//   iOS: 加 GoogleMLKit/TextRecognitionChinese Pod
// - 拍攝時用框線對準營養標示表格，避免反光、彎曲、字被切開。
//
// ML Kit 接法（已對好你上次用的做法）：
//   final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
//   final result = await recognizer.processImage(InputImage.fromFilePath(path));
//   final lines = <String>[
//     for (final block in result.blocks)
//       for (final line in block.lines) line.text,
//   ];
//   final parsed = LabelOcrParser.parse(lines);
//   await recognizer.close();
// 記得：lines 是 ML Kit 的 TextLine.text，不要自己把 block.text 整塊丟進來，
// 不然「每份 / 每 100g」兩欄會黏在同一行，數字容易對錯欄。

/// 解析結果：統一換算成每 100g，方便直接存進 custom_foods。
class ParsedLabel {
  ParsedLabel({
    required this.per100g,
    this.servingGrams,
    this.servingsPerPack,
    this.warnings = const [],
  });

  /// key: kcal / protein / fat / saturatedFat / transFat / carbs / sugar / sodium
  /// 單位：kcal 或 g（鈉為 mg），皆為每 100g。
  final Map<String, double> per100g;
  final double? servingGrams;
  final double? servingsPerPack;

  /// 需要在預覽畫面提醒使用者的事，例如「每份/每100g 欄位可能對錯」。
  final List<String> warnings;

  bool get hasCore =>
      per100g.containsKey('kcal') && per100g.containsKey('protein');
}

class LabelOcrParser {
  // 台灣營養標示關鍵字 -> 內部 key。順序重要：先比「飽和脂肪」再比「脂肪」，
  // 先比「反式脂肪」再比「脂肪」，避免被短關鍵字搶走。
  static const _keywords = <String, String>{
    '飽和脂肪': 'saturatedFat',
    '反式脂肪': 'transFat',
    '蛋白質': 'protein',
    '碳水化合物': 'carbs',
    '脂肪': 'fat',
    '熱量': 'kcal',
    '糖': 'sugar',
    '鈉': 'sodium',
  };

  static ParsedLabel parse(List<String> rawLines) {
    final lines = rawLines.map(_normalize).where((l) => l.isNotEmpty).toList();
    final warnings = <String>[];

    // 1) 每一份量幾公克、本包裝含幾份
    final servingGrams = _extractServingGrams(lines);
    final servingsPerPack = _extractServingsPerPack(lines);

    // 2) 判斷表格有沒有「每 100 公克」欄：沒有的話，數字預設是「每份」
    final hasPer100gColumn = lines.any(
      (l) => l.contains('100') && (l.contains('公克') || l.contains('克')),
    );
    if (!hasPer100gColumn) {
      warnings.add(
        '沒看到「每 100 公克」欄，數字先當作「每份」處理，'
        '請在預覽畫面確認後再換算。',
      );
    }

    // 3) 逐行用關鍵字 + 數字配對，不要只照 OCR 的行順序讀
    final perServing = <String, double>{};
    final per100gDirect = <String, double>{};
    for (final line in lines) {
      for (final entry in _keywords.entries) {
        if (!line.contains(entry.key)) continue;
        final numbers = _numbersIn(line);
        if (numbers.isEmpty) continue;
        // 一行通常有兩個數字：每份 | 每 100g。取法：
        // 有 100g 欄 -> 第 2 個數字是每 100g；只有 1 個數字 -> 當作每份。
        if (numbers.length >= 2 && hasPer100gColumn) {
          perServing[entry.value] = numbers[0];
          per100gDirect[entry.value] = numbers[1];
        } else {
          perServing.putIfAbsent(entry.value, () => numbers.first);
        }
        break; // 一行只認一個營養素，避免「脂肪」搶走「飽和脂肪」
      }
    }

    // 4) 統一換算成每 100g
    final per100g = <String, double>{};
    for (final entry in perServing.entries) {
      final key = entry.key;
      if (per100gDirect.containsKey(key)) {
        per100g[key] = per100gDirect[key]!;
      } else if (servingGrams != null && servingGrams > 0) {
        per100g[key] = entry.value / servingGrams * 100;
      } else {
        per100g[key] = entry.value;
        warnings.add('「$key」沒有份量可換算，已先當作每 100g，請確認。');
      }
    }

    if (per100g.isEmpty) {
      warnings.add(
        '沒解析到任何營養素：可能中文模型沒加、表格反光，'
        '或拍到的是成分表（只有原料名、沒有數字）。',
      );
    }
    // 合理性檢查：三大營養素熱量加總不應遠高於標示熱量
    final kcal = per100g['kcal'];
    if (kcal != null) {
      final fromMacros =
          (per100g['protein'] ?? 0) * 4 +
          (per100g['carbs'] ?? 0) * 4 +
          (per100g['fat'] ?? 0) * 9;
      if (fromMacros > 0 && (kcal - fromMacros).abs() > kcal * 0.35) {
        warnings.add(
          '熱量與三大營養素對不太上（標示 $kcal kcal，'
          '由蛋白質/碳水/脂肪推算約 ${fromMacros.toStringAsFixed(0)} kcal），'
          '可能是每份 / 每 100g 欄位對錯了，請人工確認。',
        );
      }
    }

    return ParsedLabel(
      per100g: per100g,
      servingGrams: servingGrams,
      servingsPerPack: servingsPerPack,
      warnings: warnings,
    );
  }

  /// OCR 常見誤認：O -> 0、l / I -> 1、全形數字 -> 半形。
  /// 只修「緊貼數字或小數點」的字母，例如 "12O" -> "120"、"1O.0" -> "10.0"、
  /// "l00" -> "100"；品名裡的字母不動（"Oreo" 不會變成 "0reo"）。
  /// 2026-12-11 修正：舊版只修「數字-O-數字」，"12O"（結尾的 O）和
  /// "1O.0"（O 後面是小數點）都修不到，熱量會從 120 被讀成 12。
  static String _normalize(String line) {
    var s = line
        .replaceAll('０', '0')
        .replaceAll('１', '1')
        .replaceAll('２', '2')
        .replaceAll('３', '3')
        .replaceAll('４', '4')
        .replaceAll('５', '5')
        .replaceAll('６', '6')
        .replaceAll('７', '7')
        .replaceAll('８', '8')
        .replaceAll('９', '9')
        .replaceAll('．', '.')
        .replaceAll('。', '.')
        .replaceAll('，', ',')
        .trim();
    final chars = s.split('');
    bool isNumChar(String c) =>
        c.isNotEmpty &&
        ((c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57) || c == '.');
    for (var i = 0; i < chars.length; i++) {
      final c = chars[i];
      if (c != 'O' && c != 'o' && c != 'l' && c != 'I' && c != '|') continue;
      final left = i > 0 ? chars[i - 1] : '';
      final right = i + 1 < chars.length ? chars[i + 1] : '';
      if (isNumChar(left) || isNumChar(right)) {
        chars[i] = (c == 'O' || c == 'o') ? '0' : '1';
      }
    }
    return chars.join();
  }

  static List<double> _numbersIn(String line) =>
      RegExp(r'\d+(?:\.\d+)?')
          .allMatches(line)
          .map((m) => double.tryParse(m.group(0)!))
          .whereType<double>()
          .toList();

  static double? _extractServingGrams(List<String> lines) {
    for (final line in lines) {
      if (!line.contains('每一份量') && !line.contains('每份')) continue;
      final numbers = _numbersIn(line);
      if (numbers.isNotEmpty) return numbers.first;
    }
    return null;
  }

  static double? _extractServingsPerPack(List<String> lines) {
    for (final line in lines) {
      if (!line.contains('本包裝含')) continue;
      final numbers = _numbersIn(line);
      if (numbers.isNotEmpty) return numbers.first;
    }
    return null;
  }
}

// 測試（2026-12-11 已用等價邏輯驗證，回家可直接對照）：
// 雙欄標示：每一份量 30g，熱量 150 / 500、蛋白質 5.0 / 16.7、脂肪 7.0 / 23.3、
//   飽和脂肪 2.0 / 6.7、反式脂肪 0 / 0、碳水 17.0 / 56.7、糖 8.0 / 26.7、鈉 100 / 333
//   → 每 100g：500 / 16.7 / 23.3 / 6.7 / 0 / 56.7 / 26.7 / 333，正確。
// 單欄 + OCR 誤認：每一份量 25g，熱量 "12O"、碳水 "1O.0"
//   → 修正後每 100g：熱量 480、蛋白質 12、脂肪 4、碳水 40、糖 0、鈉 200，正確。
//   （舊版 _normalize 只修數字-O-數字，會把 120 讀成 12、10.0 讀成 1.0。）
// 成分表：只有「成分：小麥粉、砂糖…」沒有數字 → per100g 為空 + warning，
//   代表拍到成分表、不是營養標示，要重拍營養標示那張。
