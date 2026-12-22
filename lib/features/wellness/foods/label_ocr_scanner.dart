import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'label_ocr_parser.dart';
export 'vision_native.dart' if (dart.library.js_interop) 'vision_web.dart';

class LabelScanResult {
  LabelScanResult(this.original, this.rawLines)
    : parsed = LabelOcrParser.parse(rawLines);
  final Uint8List original;
  final List<String> rawLines;
  final ParsedLabel parsed;
}

typedef CropInput = ({
  Uint8List bytes,
  int turns,
  double top,
  double bottom,
  double left,
  double right,
  bool enhance,
});
Uint8List prepareLabel(CropInput options) {
  var image = img.bakeOrientation(img.decodeImage(options.bytes)!);
  if (options.turns % 4 != 0) {
    image = img.copyRotate(image, angle: 90 * (options.turns % 4));
  }
  image = img.copyCrop(
    image,
    x: (image.width * options.left).floor(),
    y: (image.height * options.top).floor(),
    width: (image.width * (options.right - options.left)).ceil(),
    height: (image.height * (options.bottom - options.top)).ceil(),
  );
  if (options.enhance) img.adjustColor(image, contrast: 1.24, brightness: 1.05);
  return img.encodeJpg(image, quality: 95);
}

// Estimate the printed area from local contrast, ignoring sparse edge noise.
// Fall back to the full frame for low contrast or tiny regions.
typedef CropBounds = ({double left, double top, double right, double bottom});
CropBounds findPrint(Uint8List bytes) {
  const full = (left: 0.0, top: 0.0, right: 1.0, bottom: 1.0);
  final source = img.decodeImage(bytes);
  if (source == null) return full;
  final thumb = img.copyResize(
    img.bakeOrientation(source),
    width: 320,
    height: 320,
  );
  final xs = List<int>.filled(320, 0), ys = List<int>.filled(320, 0);
  for (int j = 1; j < 320; j++) {
    for (int i = 1; i < 320; i++) {
      final l = thumb.getPixel(i, j).luminance;
      if ((thumb.getPixel(i - 1, j).luminance - l).abs() > 48 ||
          (thumb.getPixel(i, j - 1).luminance - l).abs() > 48) {
        xs[i]++;
        ys[j]++;
      }
    }
  }
  int first(List<int> v) => v.indexWhere((n) => n > 4);
  int last(List<int> v) => v.lastIndexWhere((n) => n > 4);
  if (last(xs) - first(xs) < 52 || last(ys) - first(ys) < 42) return full;
  double edge(int v) => (v / 320).clamp(0.0, 1.0);
  return (
    left: edge(first(xs) - 10),
    right: edge(last(xs) + 11),
    top: edge(first(ys) - 10),
    bottom: edge(last(ys) + 11),
  );
}
