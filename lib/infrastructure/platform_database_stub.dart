import 'package:sqlite3/common.dart';

import 'safety_backup_store.dart';

CommonDatabase openSyncDatabase(String path) =>
    throw UnsupportedError('SQLite is not available on this platform.');

Future<String> databasePath(String name) =>
    throw UnsupportedError('No database');

bool databaseExists(String path) => throw UnsupportedError('No database');

Future<CommonDatabase> openPlatformDatabase(String name) =>
    throw UnsupportedError('SQLite is not available on this platform.');

Future<SafetyBackupStore> openPlatformSafetyStore() =>
    throw UnsupportedError('Safety storage is not available on this platform.');

SafetyBackupStore safetyStoreFromDirectory(Object? directory) =>
    throw UnsupportedError('Directory safety storage is not available.');
