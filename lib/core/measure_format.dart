// Formatting and parsing for cardio / timed set values.
//
// Durations are stored as whole seconds and distances as meters; these
// helpers are the single place that turns them into what a person reads
// (25:30, 5.2 km, 5:30 /km) and back.

/// "25:30", "1:05:30", "0:45".
String clockDuration(int seconds) {
  final total = seconds < 0 ? 0 : seconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// Parses a typed duration. Accepts "25:30" (min:sec), "1:05:30"
/// (hr:min:sec) and a plain number. A plain number means minutes when
/// [plainMinutes] (cardio: typing 25 means 25 minutes) and seconds
/// otherwise (timed holds: typing 60 means 60 seconds). Plain minutes may
/// be decimal ("25.5"). Returns null for empty or invalid input.
int? parseClockDuration(String raw, {required bool plainMinutes}) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (text.contains(':')) {
    final parts = text.split(':');
    if (parts.length > 3) return null;
    var total = 0;
    for (var i = 0; i < parts.length; i++) {
      final part = parts[i].trim();
      if (part.isEmpty) return null;
      final value = int.tryParse(part);
      if (value == null || value < 0) return null;
      // Minutes/seconds components after the first must be under 60.
      if (i > 0 && value > 59) return null;
      total = total * 60 + value;
    }
    return total <= 86400 * 7 ? total : null;
  }
  final value = double.tryParse(text);
  if (value == null || !value.isFinite || value < 0) return null;
  final seconds = plainMinutes ? (value * 60).round() : value.round();
  return seconds <= 86400 * 7 ? seconds : null;
}

String _trimmed(double value) {
  var text = value.toStringAsFixed(3);
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'0+$'), '');
    text = text.replaceFirst(RegExp(r'\.$'), '');
  }
  return text;
}

/// Distance as a person reads it: kilometers from 1 km up, meters below.
/// "5.2 km" / "5.2 公里", "800 m" / "800 公尺".
String smartDistance(double meters, {required bool zh}) {
  if (meters >= 1000) {
    return '${_trimmed(meters / 1000)} ${zh ? '公里' : 'km'}';
  }
  return '${_trimmed(meters)} ${zh ? '公尺' : 'm'}';
}

/// Kilometers for an input field: 5200 m -> "5.2", 20 m -> "0.02".
String kmInputText(double meters) => _trimmed(meters / 1000);

/// Pace "5:30 /km" when both time and distance are real; null otherwise
/// (never fabricate a pace from a missing value).
String? pacePerKm(int? durationSeconds, double? distanceMeters) {
  if (durationSeconds == null ||
      distanceMeters == null ||
      durationSeconds <= 0 ||
      distanceMeters <= 0) {
    return null;
  }
  final perKm = (durationSeconds / (distanceMeters / 1000)).round();
  return '${clockDuration(perKm)} /km';
}
