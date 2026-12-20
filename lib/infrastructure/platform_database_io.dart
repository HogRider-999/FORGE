import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';

import 'safety_backup_store.dart';

CommonDatabase openSyncDatabase(String path) => sqlite3.open(path);

Future<String> databasePath(String name) async {
  final directory = await getApplicationSupportDirectory();
  return p.join(directory.path, name);
}

bool databaseExists(String path) => File(path).existsSync();

Future<CommonDatabase> openPlatformDatabase(String name) async {
  final path = await databasePath(name);
  await Directory(p.dirname(path)).create(recursive: true);
  return sqlite3.open(path);
}

Future<SafetyBackupStore> openPlatformSafetyStore() async {
  final root = await getApplicationSupportDirectory();
  return IoSafetyBackupStore(Directory(p.join(root.path, 'restore_safety')));
}

SafetyBackupStore safetyStoreFromDirectory(Object? directory) {
  if (directory is Directory) {
    return IoSafetyBackupStore(directory);
  }
  throw ArgumentError('A Directory safetyDirectory is required');
}

class _IoSafetyBackupHandle implements SafetyBackupHandle {
  const _IoSafetyBackupHandle(this.file);
  final File file;

  @override
  Future<bool> exists() => file.exists();
}

class IoSafetyBackupStore implements SafetyBackupStore {
  const IoSafetyBackupStore(this.root);
  final Directory root;

  @override
  Future<(Uint8List, SafetyBackupHandle)> writeAndReadBack(
    Uint8List bytes,
  ) async {
    await root.create(recursive: true);
    final folder = await root.createTemp('forge-safety-');
    final file = File(p.join(folder.path, 'backup.zip'));
    await file.writeAsBytes(bytes, flush: true);
    return (await file.readAsBytes(), _IoSafetyBackupHandle(file));
  }

  @override
  Future<Uint8List?> readLatest(bool Function(Uint8List bytes) isValid) async {
    if (!await root.exists()) return null;
    final files = <File>[];
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory ||
          !p.basename(entity.path).startsWith('forge-safety-')) {
        continue;
      }
      final candidate = File(p.join(entity.path, 'backup.zip'));
      if (await FileSystemEntity.type(candidate.path, followLinks: false) ==
              FileSystemEntityType.file &&
          await candidate.length() <= 10 * 1024 * 1024) {
        files.add(candidate);
      }
    }
    final dated = <(File, DateTime)>[];
    for (final file in files) {
      dated.add((file, await file.lastModified()));
    }
    dated.sort((a, b) => b.$2.compareTo(a.$2));
    for (final (file, _) in dated) {
      try {
        final bytes = await file.readAsBytes();
        if (isValid(bytes)) return bytes;
      } catch (_) {
        /* Try an earlier verified safety copy. */
      }
    }
    return null;
  }
}
