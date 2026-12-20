import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:sqlite3/wasm.dart';
import 'package:web/web.dart' as web;

import 'safety_backup_store.dart';

WasmSqlite3? _sqlite;
late IndexedDbFileSystem _fileSystem;
Future<WasmSqlite3>? _loading;

Future<WasmSqlite3> _ensureWasmSqlite() {
  if (_sqlite != null) return Future.value(_sqlite!);
  return _loading ??=
      () async {
        final sqlite = await WasmSqlite3.loadFromUrlString('sqlite3.wasm');
        _fileSystem = await IndexedDbFileSystem.open(dbName: 'forge_db');
        sqlite.registerVirtualFileSystem(_fileSystem, makeDefault: true);
        _sqlite = sqlite;
        return sqlite;
      }().catchError((Object error, StackTrace stack) {
        _loading = null;
        throw error;
      });
}

CommonDatabase openSyncDatabase(String path) {
  final sqlite = _sqlite;
  if (path == ':memory:' && sqlite != null) {
    return sqlite.open(':memory:');
  }
  throw UnsupportedError(
    'Synchronous database open is not available on web; use ForgeDatabase.openApp().',
  );
}

Future<String> databasePath(String name) async => name;

bool databaseExists(String path) =>
    _fileSystem.xAccess(_fileSystem.xFullPathName(path), 0) != 0;

Future<CommonDatabase> openPlatformDatabase(String name) async {
  final sqlite = await _ensureWasmSqlite();
  return sqlite.open(name);
}

Future<SafetyBackupStore> openPlatformSafetyStore() async =>
    const WebSafetyBackupStore();

SafetyBackupStore safetyStoreFromDirectory(Object? directory) =>
    throw UnsupportedError('Directory safety storage is not supported on web.');

class _WebSafetyBackupHandle implements SafetyBackupHandle {
  const _WebSafetyBackupHandle(this._exists);
  final bool _exists;

  @override
  Future<bool> exists() async => _exists;
}

class WebSafetyBackupStore implements SafetyBackupStore {
  const WebSafetyBackupStore();
  static const _dbName = 'forge_safety';
  static const _storeName = 'backups';
  static const _maxBackups = 5;

  Future<web.IDBDatabase> _openDb() {
    final factory = web.window.indexedDB;
    final request = factory.open(_dbName, 1);
    final completer = Completer<web.IDBDatabase>();
    request.onupgradeneeded = (web.IDBVersionChangeEvent _) {
      final db = request.result as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_storeName)) {
        db.createObjectStore(
          _storeName,
          web.IDBObjectStoreParameters(autoIncrement: true),
        );
      }
    }.toJS;
    request.onsuccess = (web.Event _) {
      if (!completer.isCompleted) {
        completer.complete(request.result as web.IDBDatabase);
      }
    }.toJS;
    request.onerror = (web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(
          request.error ?? StateError('Failed to open safety storage'),
        );
      }
    }.toJS;
    return completer.future;
  }

  Future<T> _completeRequest<T extends JSAny?>(web.IDBRequest request) {
    final completer = Completer<T>();
    request.onsuccess = (web.Event _) {
      if (!completer.isCompleted) {
        completer.complete(request.result as T);
      }
    }.toJS;
    request.onerror = (web.Event _) {
      if (!completer.isCompleted) {
        completer.completeError(
          request.error ?? StateError('Safety storage request failed'),
        );
      }
    }.toJS;
    return completer.future;
  }

  @override
  Future<(Uint8List, SafetyBackupHandle)> writeAndReadBack(
    Uint8List bytes,
  ) async {
    final db = await _openDb();
    try {
      final writeTx = db.transaction(_storeName.toJS, 'readwrite');
      final txDone = Completer<void>();
      writeTx.oncomplete = (web.Event _) {
        if (!txDone.isCompleted) txDone.complete();
      }.toJS;
      writeTx.onerror = (web.Event _) {
        if (!txDone.isCompleted) {
          txDone.completeError(
            writeTx.error ?? StateError('Safety backup write failed'),
          );
        }
      }.toJS;
      writeTx.onabort = (web.Event _) {
        if (!txDone.isCompleted) {
          txDone.completeError(
            writeTx.error ?? StateError('Safety backup write aborted'),
          );
        }
      }.toJS;

      final putReq = writeTx.objectStore(_storeName).put(bytes.toJS);
      final key = await _completeRequest<JSAny>(putReq);
      await txDone.future;

      final readTx = db.transaction(_storeName.toJS, 'readonly');
      final stored = await _completeRequest<JSAny?>(
        readTx.objectStore(_storeName).get(key),
      );
      if (stored == null) {
        throw StateError('Safety backup could not be read back');
      }

      // Prune older safety backups asynchronously after verifying read-back.
      final pruneTx = db.transaction(_storeName.toJS, 'readwrite');
      final pruneStore = pruneTx.objectStore(_storeName);
      final keysReq = pruneStore.getAllKeys();
      keysReq.onsuccess = (web.Event _) {
        final keyList = (keysReq.result as JSArray<JSAny>).toDart;
        if (keyList.length > _maxBackups) {
          for (var i = 0; i < keyList.length - _maxBackups; i++) {
            pruneStore.delete(keyList[i]);
          }
        }
      }.toJS;

      return (
        (stored as JSUint8Array).toDart,
        const _WebSafetyBackupHandle(true),
      );
    } finally {
      db.close();
    }
  }

  @override
  Future<Uint8List?> readLatest(bool Function(Uint8List bytes) isValid) async {
    final db = await _openDb();
    try {
      final tx = db.transaction(_storeName.toJS, 'readonly');
      final entries = await _completeRequest<JSArray<JSAny?>>(
        tx.objectStore(_storeName).getAll(),
      );
      final list = entries.toDart;
      for (var i = list.length - 1; i >= 0; i--) {
        final item = list[i];
        if (item == null) continue;
        try {
          final bytes = (item as JSUint8Array).toDart;
          if (isValid(bytes)) return bytes;
        } catch (_) {
          /* Try an earlier verified safety copy. */
        }
      }
      return null;
    } finally {
      db.close();
    }
  }
}
