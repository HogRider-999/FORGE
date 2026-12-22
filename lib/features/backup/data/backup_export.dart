part of '../../../infrastructure/forge_database.dart';

/// Creates a consistent logical snapshot. Import is not yet implemented.
class BackupExporter {
  const BackupExporter(this.database);
  final ForgeDatabase database;

  Uint8List export({required DateTime createdAt}) {
    final db = database._db;
    late final List<int> data;
    db.execute('BEGIN');
    try {
      data = _snapshotData(db);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    if (data.length > BackupValidator._maxEntryBytes) {
      throw StateError('Backup exceeds supported data size');
    }
    final manifest = utf8.encode(
      jsonEncode(<String, Object>{
        'format': 'forge-backup',
        'format_version': 1,
        'schema_version': ForgeDatabase.schemaVersion,
        'app_version': '0.6.0',
        'created_at_utc': createdAt.toUtc().toIso8601String(),
        'modules': ['preferences', 'training', 'nutrition', 'wellness'],
        'units': {'load': 'kg', 'duration': 'seconds', 'distance': 'meters'},
        'entries': [
          {
            'path': 'data.json',
            'size': data.length,
            'sha256': sha256.convert(data).toString(),
          },
        ],
      }),
    );
    final archive = Archive()
      ..add(ArchiveFile.bytes('manifest.json', manifest))
      ..add(ArchiveFile.bytes('data.json', data));
    final encoded = Uint8List.fromList(ZipEncoder().encode(archive));
    if (encoded.length > BackupValidator._maxArchiveBytes) {
      throw StateError('Backup exceeds supported archive size');
    }
    return encoded;
  }
}

List<int> _snapshotData(CommonDatabase db) {
  final actualTables = db
      .select(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'",
      )
      .map((row) => row['name'] as String)
      .toSet();
  if (actualTables.length != BackupValidator._columns.length ||
      !actualTables.containsAll(BackupValidator._columns.keys)) {
    throw StateError('Backup schema does not cover all database tables');
  }
  final payload = <String, Object>{};
  var total = 0;
  for (final table in BackupValidator._columns.keys) {
    final actualColumns = db
        .select('PRAGMA table_info($table)')
        .map((row) => row['name'] as String)
        .toSet();
    final expectedColumns = BackupValidator._columns[table]!.keys.toSet();
    if (actualColumns.length != expectedColumns.length ||
        !actualColumns.containsAll(expectedColumns)) {
      throw StateError('Backup schema does not cover all columns');
    }
    final rows = db
        .select('SELECT * FROM $table')
        .map((row) => Map<String, Object?>.from(row))
        .toList(growable: false);
    total += rows.length;
    if (total > BackupValidator._maxRows) {
      throw StateError('Backup exceeds supported record count');
    }
    payload[table] = rows;
  }
  return utf8.encode(jsonEncode(payload));
}

class PortableJson {
  static Uint8List encode(Uint8List zip) {
    const BackupValidator().validate(zip);
    final archive = ZipDecoder().decodeBytes(zip);
    final data = utf8.encode(
      jsonEncode({
        for (final file in archive.files) file.name: utf8.decode(file.content),
      }),
    );
    if (data.length > BackupValidator._maxEntryBytes) {
      throw const FormatException('Backup too large');
    }
    return data;
  }

  static Uint8List toArchive(Uint8List input) {
    if (input.isEmpty || input.first != 123) return input;
    if (input.length > BackupValidator._maxEntryBytes) {
      throw const FormatException('Backup too large');
    }
    final map = jsonDecode(utf8.decode(input)) as Map<String, dynamic>;
    final archive = Archive();
    for (final key in ['manifest.json', 'data.json']) {
      archive.addFile(ArchiveFile.bytes(key, utf8.encode(map[key] as String)));
    }
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    const BackupValidator().validate(bytes);
    return bytes;
  }
}
