part of '../../../infrastructure/forge_database.dart';

/// A read-only validation result; validation does not modify user data.
class BackupPreview {
  const BackupPreview(this.counts);
  final Map<String, int> counts;
}

class BackupValidator {
  const BackupValidator();
  static const _maxArchiveBytes = 10 * 1024 * 1024;
  static const _maxEntryBytes = 20 * 1024 * 1024;
  static const _maxRows = 100000;
  static const _columns = <String, Map<String, String>>{
    'preferences': {'key': 'text', 'value': 'text'},
    'exercises': {
      'id': 'text',
      'name': 'text',
      'measurement': 'text',
      'equipment': 'text',
      'archived': 'int',
    },
    'workout_sessions': {
      'id': 'text',
      'status': 'text',
      'started_at_utc': 'text',
      'finished_at_utc': 'text?',
      'note': 'text',
    },
    'session_exercises': {
      'id': 'text',
      'session_id': 'text',
      'exercise_id': 'text',
      'position': 'int',
      'name_snapshot': 'text',
      'measurement_snapshot': 'text',
      'equipment_snapshot': 'text',
    },
    'training_sets': {
      'id': 'text',
      'session_exercise_id': 'text',
      'position': 'int',
      'load_kg': 'number?',
      'repetitions': 'int?',
      'duration_seconds': 'int?',
      'distance_meters': 'number?',
      'completed': 'int',
    },
  };

  BackupPreview validate(Uint8List bytes) {
    if (bytes.isEmpty || bytes.length > _maxArchiveBytes) {
      throw const FormatException('Invalid archive size');
    }
    final directory = ZipDirectory();
    final headers = directory
        .headers(InputMemoryStream(bytes), verify: true, files: false)
        .toList();
    if (headers.length != 2 ||
        headers.map((h) => h.filename).toSet().length != 2 ||
        !headers.map((h) => h.filename).toSet().containsAll({
          'manifest.json',
          'data.json',
        })) {
      throw const FormatException('Unexpected archive entries');
    }
    for (final h in headers) {
      final unixType = (h.externalFileAttributes >> 16) & 0xf000;
      if (h.uncompressedSize <= 0 ||
          h.uncompressedSize > _maxEntryBytes ||
          h.compressedSize < 0 ||
          h.compressedSize > _maxArchiveBytes ||
          (h.generalPurposeBitFlag & 1) != 0 ||
          (h.compressionMethod != 0 && h.compressionMethod != 8) ||
          (unixType != 0 && unixType != 0x8000) ||
          (h.externalFileAttributes & 0x10) != 0) {
        throw const FormatException('Unsupported archive entry');
      }
    }
    final archive = ZipDecoder().decodeBytes(
      bytes,
      verify: true,
      throwOnError: true,
    );
    if (archive.files.length != 2 ||
        archive.files.any(
          (file) =>
              !file.isFile ||
              file.isSymbolicLink ||
              (file.name != 'manifest.json' && file.name != 'data.json'),
        )) {
      throw const FormatException('Unexpected archive entries');
    }
    final manifestBytes = archive.findFile('manifest.json')?.readBytes();
    final dataBytes = archive.findFile('data.json')?.readBytes();
    if (manifestBytes == null ||
        dataBytes == null ||
        manifestBytes.length > _maxEntryBytes ||
        dataBytes.length > _maxEntryBytes) {
      throw const FormatException('Missing archive content');
    }
    final manifest = jsonDecode(utf8.decode(manifestBytes));
    if (manifest is! Map<String, dynamic> ||
        manifest['format'] != 'forge-backup' ||
        manifest['format_version'] is! int ||
        manifest['format_version'] != 1 ||
        manifest['schema_version'] is! int ||
        manifest['schema_version'] != ForgeDatabase.schemaVersion) {
      throw const FormatException('Unsupported backup format');
    }
    final created = manifest['created_at_utc'];
    final timestamp = created is String ? DateTime.tryParse(created) : null;
    final modules = manifest['modules'];
    final units = manifest['units'];
    if (manifest['app_version'] is! String ||
        timestamp == null ||
        !timestamp.isUtc ||
        modules is! List ||
        modules.length != 2 ||
        !modules.toSet().containsAll({'preferences', 'training'}) ||
        units is! Map ||
        units.length != 3 ||
        units['load'] != 'kg' ||
        units['duration'] != 'seconds' ||
        units['distance'] != 'meters') {
      throw const FormatException('Invalid backup metadata');
    }
    final entries = manifest['entries'];
    if (entries is! List ||
        entries.length != 1 ||
        entries.single is! Map ||
        entries.single['path'] != 'data.json' ||
        entries.single['size'] != dataBytes.length ||
        entries.single['sha256'] != sha256.convert(dataBytes).toString()) {
      throw const FormatException('Backup checksum mismatch');
    }
    final payload = jsonDecode(utf8.decode(dataBytes));
    if (payload is! Map<String, dynamic> ||
        payload.length != _columns.length ||
        !payload.keys.toSet().containsAll(_columns.keys)) {
      throw const FormatException('Unexpected data schema');
    }
    final temporary = ForgeDatabase.open(':memory:');
    final db = temporary._db;
    final counts = <String, int>{};
    try {
      db.execute('BEGIN');
      var total = 0;
      for (final table in _columns.keys) {
        final rows = payload[table];
        if (rows is! List || (total += rows.length) > _maxRows) {
          throw const FormatException('Invalid row count');
        }
        counts[table] = rows.length;
        final columns = _columns[table]!;
        final sql =
            'INSERT INTO $table (${columns.keys.join(',')}) VALUES (${List.filled(columns.length, '?').join(',')})';
        for (final row in rows) {
          if (row is! Map<String, dynamic> ||
              row.length != columns.length ||
              !row.keys.toSet().containsAll(columns.keys)) {
            throw const FormatException('Invalid record');
          }
          for (final column in columns.entries) {
            final value = row[column.key];
            final kind = column.value;
            final valid = value == null
                ? kind.endsWith('?')
                : kind.startsWith('text')
                ? value is String
                : kind.startsWith('int')
                ? value is int
                : value is num && value.isFinite;
            if (!valid) throw const FormatException('Invalid field type');
          }
          if (row.containsKey('id') && (row['id'] as String).trim().isEmpty) {
            throw const FormatException('Invalid identifier');
          }
          if (table == 'workout_sessions') {
            final start = DateTime.tryParse(row['started_at_utc'] as String);
            final end = row['finished_at_utc'] == null
                ? null
                : DateTime.tryParse(row['finished_at_utc'] as String);
            if (start == null ||
                !start.isUtc ||
                (row['finished_at_utc'] != null &&
                    (end == null || !end.isUtc || end.isBefore(start)))) {
              throw const FormatException('Invalid workout time');
            }
          }
          if (table == 'session_exercises' &&
              !ExerciseMeasurement.values.any(
                (e) => e.name == row['measurement_snapshot'],
              )) {
            throw const FormatException('Invalid measurement');
          }
          db.execute(sql, [for (final key in columns.keys) row[key]]);
        }
      }
      if (db.select('PRAGMA foreign_key_check').isNotEmpty) {
        throw const FormatException('Invalid references');
      }
      db.execute('ROLLBACK');
      return BackupPreview(Map.unmodifiable(counts));
    } catch (_) {
      if (db.autocommit == false) db.execute('ROLLBACK');
      rethrow;
    } finally {
      temporary.close();
    }
  }
}
