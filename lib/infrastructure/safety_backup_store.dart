import 'dart:typed_data';

/// Reference to a persisted safety backup archive.
abstract class SafetyBackupHandle {
  Future<bool> exists();
}

/// Persists and reads back safety backup archives before destructive edits.
abstract class SafetyBackupStore {
  Future<(Uint8List, SafetyBackupHandle)> writeAndReadBack(Uint8List bytes);
  Future<Uint8List?> readLatest(bool Function(Uint8List bytes) isValid);
}
