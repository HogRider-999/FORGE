// Codes are identifiers, never integers. Preserve leading zeroes.
bool validBarcode(String code) {
  if (!RegExp(r'^[0-9]+$').hasMatch(code) ||
      ![8, 12, 13].contains(code.length)) {
    return false;
  }
  if (code.split('').toSet().length == 1) return false;
  bool checksum(String s) {
    var total = 0;
    for (var i = 0; i < s.length; i++) {
      total += int.parse(s[s.length - 1 - i]) * (i.isEven ? 1 : 3);
    }
    return total % 10 == 0;
  }

  if (checksum(code)) return true;
  final expanded = expandUpce(code);
  return expanded != null && checksum(expanded);
}

String? expandUpce(String code) {
  if (!RegExp(r'^[01]\d{7}$').hasMatch(code)) return null;
  final last = code[6];
  final body = switch (last) {
    '0' ||
    '1' ||
    '2' => '${code.substring(0, 3)}${last}0000${code.substring(3, 6)}',
    '3' => '${code.substring(0, 4)}00000${code.substring(4, 6)}',
    '4' => '${code.substring(0, 5)}00000${code[5]}',
    _ => '${code.substring(0, 6)}0000$last',
  };
  return body + code[7];
}

String barcodeKey(String code) => code.length == 12 ? '0$code' : code;
