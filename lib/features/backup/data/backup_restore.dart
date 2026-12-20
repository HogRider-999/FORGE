part of '../../../infrastructure/forge_database.dart';

/// Replaces existing records only after validation and a verified safety copy.
class BackupRestorer {
  const BackupRestorer(this.database);
  final ForgeDatabase database;

  /// Either [safetyStore] or a platform [safetyDirectory] must be provided.
  Future<SafetyBackupHandle> replace(
    Uint8List source, {
    required bool confirmed,
    Object? safetyDirectory,
    SafetyBackupStore? safetyStore,
    required DateTime now,
  }) async {
    if (!confirmed) throw StateError('Explicit confirmation required');
    final store =
        safetyStore ?? platform_db.safetyStoreFromDirectory(safetyDirectory);
    final input = Uint8List.fromList(source);
    const validator = BackupValidator();
    final payload = validator._validate(input).payload;

    return _withSafetyCopy(database, store, now, (db) {
      for (final table in BackupValidator._columns.keys.toList().reversed) {
        db.execute('DELETE FROM $table');
      }
      for (final table in BackupValidator._columns.keys) {
        final columns = BackupValidator._columns[table]!.keys;
        final sql =
            'INSERT INTO $table (${columns.join(',')}) VALUES (${List.filled(columns.length, '?').join(',')})';
        for (final row in payload[table] as List) {
          final record = row as Map<String, dynamic>;
          db.execute(sql, [for (final key in columns) record[key]]);
        }
      }
      if (db.select('PRAGMA foreign_key_check').isNotEmpty) {
        throw StateError('Restore references are invalid');
      }
    });
  }
}

Future<SafetyBackupHandle> _withSafetyCopy(
  ForgeDatabase database,
  SafetyBackupStore safetyStore,
  DateTime now,
  void Function(CommonDatabase) change,
) async {
  const validator = BackupValidator();
  final safetyBytes = BackupExporter(database).export(createdAt: now);
  validator.validate(safetyBytes);
  final (saved, handle) = await safetyStore.writeAndReadBack(safetyBytes);
  if (sha256.convert(saved) != sha256.convert(safetyBytes)) {
    throw StateError('Safety backup verification failed');
  }
  validator.validate(saved);
  final savedZip = ZipDecoder().decodeBytes(
    saved,
    verify: true,
    throwOnError: true,
  );
  final safetyData = savedZip.findFile('data.json')!.readBytes()!;

  final db = database._db;
  db.execute('BEGIN IMMEDIATE');
  try {
    if (sha256.convert(_snapshotData(db)) != sha256.convert(safetyData)) {
      throw StateError('Data changed after the safety backup');
    }
    change(db);
    db.execute('COMMIT');
    return handle;
  } catch (_) {
    db.execute('ROLLBACK');
    rethrow;
  }
}
