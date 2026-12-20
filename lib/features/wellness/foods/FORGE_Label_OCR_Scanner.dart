// FORGE — Label OCR 改進用法：為什麼上次都掃不到，這次怎麼用
// 搭配 FORGE_Label_OCR_Parser.dart 使用
//
// 上次失敗的兩個原因，通常不是 Parser 錯，而是前面這三步錯了：
// 1. 沒加 Chinese 模型 → 中文直接被忽略，ML Kit 回傳空的
// 2. 用即時相機串流掃 → 畫面糊、反光、字太小，ML Kit 什麼都認不到
// 3. 沒先看 Raw 文字就直接進 Parser → 不知道是 OCR 沒掃到，還是 Parser 配對錯
//
// 這次改進的核心：先拍一張清楚的靜態照 → 用 Chinese 模型掃 →
// 先顯示 Raw 文字給自己看（Debug）→ 有字才進 Parser → 預覽確認再存。

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'FORGE_Label_OCR_Parser.dart';

/// 掃描結果：同時回傳 Raw 文字（除錯用）和解析結果（顯示用）。
/// 上線後可以把 rawLines 藏起來，只在 Debug 畫面顯示。
class LabelScanResult {
  LabelScanResult({required this.rawLines, required this.parsed});

  final List<String> rawLines;
  final ParsedLabel parsed;

  bool get sawAnything => rawLines.isNotEmpty;
  bool get sawNutrition =>
      rawLines.any((l) => l.contains('熱量') || l.contains('蛋白質'));
}

class LabelOcrScanner {
  LabelOcrScanner({this.debug = true});

  final bool debug;

  /// 改進用法 1：不要用即時串流，改用「拍一張靜態照」
  /// - 讓使用者把營養標示放進畫面上的框線內，填滿框線再拍
  /// - 拍照時開自動對焦、開閃光燈（反光包裝要避開角度，不要直打）
  /// - 距離：標示表格佔滿畫面 70% 以上，字太小一定掃不到
  /// - 不要手抖連拍，拍一張、等 ML Kit 跑完再拍下一張
  Future<LabelScanResult?> scanFromCamera() async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(
      source: ImageSource.camera,
      // 改進用法 2：限制最大邊 1600px，太大 ML Kit 會變慢、太小字會糊
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 90,
    );
    if (photo == null) return null;
    return scanFile(photo.path);
  }

  /// 從相簿選一張已經拍好的標示照來測，最適合回家先驗證用。
  Future<LabelScanResult?> scanFromGallery() async {
    final picker = ImagePicker();
    final photo = await picker.pickImage(source: ImageSource.gallery);
    if (photo == null) return null;
    return scanFile(photo.path);
  }

  Future<LabelScanResult> scanFile(String path) async {
    final input = InputImage.fromFilePath(path);

    // 改進用法 3：一定要用 Chinese 模型，不是預設的 Latin
    // Android: build.gradle 加 com.google.mlkit:text-recognition-chinese
    // iOS: Podfile / SPM 加 GoogleMLKit/TextRecognitionChinese
    // 沒加會直接拋錯或回傳空的，這就是上次「都掃不到」最可能的原因。
    // 第一次用 Chinese 模型時，手機需要連網下載模型一次，之後離線也能用。
    final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
    try {
      final result = await recognizer.processImage(input);

      // 改進用法 4：從 block.lines 一行一行拿，不要拿 block.text 整塊
      final lines = <String>[
        for (final block in result.blocks)
          for (final line in block.lines) line.text,
      ];

      // 改進用法 5：先看 Raw 文字，不要直接相信 Parser
      // 如果 lines 是空的 → 問題在拍照或模型，不是 Parser
      // 如果 lines 有字但沒「熱量/蛋白質」→ 可能拍到成分表，或中文模型沒生效
      // 如果 lines 有字、Parser 還是空的 → 再看 warnings，可能是每份/每100g 欄位問題
      if (debug) {
        // ignore: avoid_print
        print('--- ML Kit raw lines (${lines.length}) ---');
        for (final l in lines) {
          // ignore: avoid_print
          print(l);
        }
      }

      // 如果 Chinese 掃不到任何東西，Fallback 試一次 Latin（數字和英文還是認得到）
      List<String> effectiveLines = lines;
      if (lines.isEmpty) {
        final latinRecognizer = TextRecognizer(
          script: TextRecognitionScript.latin,
        );
        try {
          final latinResult = await latinRecognizer.processImage(input);
          effectiveLines = [
            for (final block in latinResult.blocks)
              for (final line in block.lines) line.text,
          ];
        } finally {
          await latinRecognizer.close();
        }
      }

      final parsed = LabelOcrParser.parse(effectiveLines);
      return LabelScanResult(rawLines: effectiveLines, parsed: parsed);
    } finally {
      await recognizer.close();
    }
  }
}

// 回家驗證步驟（照順序做，5 分鐘就能定位問題）：
// 1. 先拿一張印清楚的台灣營養標示，從相簿掃一次，看 Raw 有沒有「熱量、蛋白質」
//    → 沒有：檢查 Chinese 模型有沒有加、第一次有沒有連網下載模型
//    → 有：代表 OCR 沒問題，問題在拍照或 Parser
// 2. 再拿同一張標示，用相機框線對準拍一次，看 Raw 是否一樣完整
//    → 相簿有、相機沒有：問題在拍照距離、對焦、反光
// 3. Raw 有字、Parser 還是空的：看 parsed.warnings，
//    通常是「每份 / 每 100g」兩欄被黏成一行，或數字被誤認成字母
// 4. 都通過後，再把這個 Scanner 接到 FORGE 的預覽畫面：
//    顯示 parsed.per100g + warnings，讓使用者改完確認才存進 custom_foods
