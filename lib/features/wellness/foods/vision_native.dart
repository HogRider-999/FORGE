import 'dart:typed_data';
import 'dart:io';

import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'label_ocr_parser.dart';

void cancelVision() {}
Future<T> _photo<T>(
  Uint8List bytes,
  Future<T> Function(String path) task,
) async {
  final dir = await Directory.systemTemp.createTemp('forge_ocr');
  try {
    final file = await File('${dir.path}/label.jpg').writeAsBytes(bytes);
    return await task(file.path);
  } finally {
    await dir.delete(recursive: true);
  }
}

Future<String?> decodePhoto(Uint8List bytes) => _photo(bytes, (path) async {
  final controller = MobileScannerController(autoStart: false);
  try {
    return (await controller.analyzeImage(path))
        ?.barcodes
        .firstOrNull
        ?.rawValue;
  } finally {
    await controller.dispose();
  }
});
Future<List<String>> recognize(
  Uint8List bytes,
  void Function(double) progress,
) => _photo(bytes, (path) async {
  final input = InputImage.fromFilePath(path);
  final best = <String>[];
  for (final script in [
    TextRecognitionScript.chinese,
    TextRecognitionScript.latin,
  ]) {
    final engine = TextRecognizer(script: script);
    try {
      final result = await engine.processImage(input);
      final lines = labelRows([
        for (final b in result.blocks)
          for (final l in b.lines)
            (
              text: l.text,
              x: l.boundingBox.left,
              y: l.boundingBox.center.dy,
              h: l.boundingBox.height,
            ),
      ]);
      if (best.isEmpty ||
          LabelOcrParser.parse(lines).values.length >
              LabelOcrParser.parse(best).values.length) {
        best
          ..clear()
          ..addAll(lines);
      }
      if (LabelOcrParser.parse(best).hasCore) break;
    } catch (_) {
      if (script == TextRecognitionScript.latin && best.isEmpty) rethrow;
    } finally {
      await engine.close();
    }
    progress(.55);
  }
  return best;
});
