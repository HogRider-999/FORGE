import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'label_ocr_parser.dart';

@JS('forgeRead')
external JSPromise<JSString> readImage(JSUint8Array image, JSFunction progress);
@JS('forgeCancel')
external void cancelVision();
@JS('forgeDecode')
external JSPromise<JSString> _decode(JSUint8Array image);
Future<String?> decodePhoto(Uint8List bytes) async =>
    (await _decode(bytes.toJS).toDart).toDart;
Future<List<String>> recognize(
  Uint8List bytes,
  void Function(double) progress,
) async {
  final result = await readImage(bytes.toJS, progress.toJS).toDart;
  final lines = jsonDecode(result.toDart) as List;
  return labelRows([
    for (final row in lines)
      (
        text: row[0] as String,
        x: (row[1] as num).toDouble(),
        y: (row[2] as num).toDouble(),
        h: (row[3] as num).toDouble(),
      ),
  ]);
}
