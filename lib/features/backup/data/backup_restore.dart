part of '../../../infrastructure/forge_database.dart';

/// Replaces existing records only after validation and a verified safety copy.
class BackupRestorer {
  const BackupRestorer(this.database);
  final ForgeDatabase database;

  /// [safetyDirectory] must be an app-private persistent directory.
  Future<File> replace(
    Uint8List source, {
    required bool confirmed,
    required Directory safetyDirectory,
    required DateTime now,
  }) async {
    if (!confirmed) throw StateError('Explicit confirmation required');
    final input = Uint8List.fromList(source);
    const validator = BackupValidator();
    validator.validate(input);
    final archive = ZipDecoder().decodeBytes(
      input,
      verify: true,
      throwOnError: true,
    );
    final payload = jsonDecode(
      utf8.decode(archive.findFile('data.json')!.readBytes()!),
    ) as Map<String, dynamic>;

    final safetyBytes = BackupExporter(database).export(createdAt: now);
    validator.validate(safetyBytes);
    await safetyDirectory.create(recursive: true);
    final folder = await safetyDirectory.createTemp('forge-safety-');
    final file = File('${folder.path}${Platform.pathSeparator}backup.zip');
    await file.writeAsBytes(safetyBytes, flush: true);
    final saved = await file.readAsBytes();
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
      db.execute('COMMIT');
      return file;
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }
}
