part of '../../../infrastructure/forge_database.dart';

/// A read-only validation result; validation does not modify user data.
class BackupPreview {
  const BackupPreview(this.counts);
  final Map<String, int> counts;
}

class _ValidatedBackup {
  const _ValidatedBackup(this.preview, this.payload);
  final BackupPreview preview;
  final Map<String, dynamic> payload;
}

class BackupValidator {
  const BackupValidator();
  static const _maxArchiveBytes = 10 * 1024 * 1024;
  static const _maxEntryBytes = 20 * 1024 * 1024;
  static const _maxRows = 100000;
  static const _columnsV3 = <String, Map<String, String>>{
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

  static const _columnsV4 = <String, Map<String, String>>{
    'preferences': {'key': 'text', 'value': 'text'},
    'exercises': {
      'id': 'text',
      'name': 'text',
      'measurement': 'text',
      'equipment': 'text',
      'archived': 'int',
    },
    'programs': {
      'id': 'text',
      'name': 'text',
      'schedule_kind': 'text',
      'cycle_position': 'int',
      'archived': 'int',
    },
    'workout_templates': {
      'id': 'text',
      'program_id': 'text',
      'name': 'text',
      'position': 'int',
      'note': 'text',
      'archived': 'int',
    },
    'template_exercises': {
      'id': 'text',
      'template_id': 'text',
      'exercise_id': 'text',
      'position': 'int',
      'target_sets': 'int',
    },
    'schedule_slots': {
      'id': 'text',
      'program_id': 'text',
      'position': 'int',
      'weekday': 'int?',
      'template_id': 'text?',
    },
    'workout_sessions': {
      'id': 'text',
      'status': 'text',
      'started_at_utc': 'text',
      'finished_at_utc': 'text?',
      'note': 'text',
      'template_id': 'text?',
      'template_name_snapshot': 'text?',
      'program_id': 'text?',
      'program_name_snapshot': 'text?',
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

  static const _columns = <String, Map<String, String>>{
    'preferences': {'key': 'text', 'value': 'text'},
    'exercises': {
      'id': 'text',
      'name': 'text',
      'measurement': 'text',
      'equipment': 'text',
      'archived': 'int',
      'muscle': 'text',
      'favorite': 'int',
    },
    'programs': {
      'id': 'text',
      'name': 'text',
      'schedule_kind': 'text',
      'cycle_position': 'int',
      'archived': 'int',
    },
    'workout_templates': {
      'id': 'text',
      'program_id': 'text',
      'name': 'text',
      'position': 'int',
      'note': 'text',
      'archived': 'int',
    },
    'template_exercises': {
      'id': 'text',
      'template_id': 'text',
      'exercise_id': 'text',
      'position': 'int',
      'target_sets': 'int',
      'target_reps_min': 'int?',
      'target_reps_max': 'int?',
    },
    'schedule_slots': {
      'id': 'text',
      'program_id': 'text',
      'position': 'int',
      'weekday': 'int?',
      'template_id': 'text?',
    },
    'workout_sessions': {
      'id': 'text',
      'status': 'text',
      'started_at_utc': 'text',
      'finished_at_utc': 'text?',
      'note': 'text',
      'template_id': 'text?',
      'template_name_snapshot': 'text?',
      'program_id': 'text?',
      'program_name_snapshot': 'text?',
    },
    'session_exercises': {
      'id': 'text',
      'session_id': 'text',
      'exercise_id': 'text',
      'position': 'int',
      'name_snapshot': 'text',
      'measurement_snapshot': 'text',
      'equipment_snapshot': 'text',
      'target_reps_min': 'int?',
      'target_reps_max': 'int?',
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
      'set_type': 'text',
      'rir': 'int?',
      'rpe': 'number?',
      'failure': 'int',
      'technique': 'text',
      'set_note': 'text',
    },
    'food_entries': {
      'id': 'text',
      'day': 'text',
      'meal': 'text',
      'name': 'text',
      'kcal': 'number',
      'protein': 'number',
      'carbs': 'number',
      'fat': 'number',
    },
    'daily_metrics': {
      'day': 'text',
      'weight': 'number?',
      'body_fat': 'number?',
      'waist': 'number?',
      'sleep': 'number?',
      'sleep_quality': 'int?',
      'energy': 'int?',
      'fatigue': 'int?',
      'stress': 'int?',
      'soreness': 'int?',
      'heart_rate': 'int?',
      'hrv': 'number?',
      'steps': 'int?',
      'water': 'number?',
      'note': 'text',
    },
  };

  BackupPreview validate(Uint8List bytes) => _validate(bytes).preview;

  _ValidatedBackup _validate(Uint8List bytes) {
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
        (manifest['schema_version'] != 3 &&
            manifest['schema_version'] != 4 &&
            manifest['schema_version'] != ForgeDatabase.schemaVersion)) {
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
        modules.length != (manifest['schema_version'] == 5 ? 4 : 2) ||
        (manifest['schema_version'] == 5 &&
            !modules.toSet().containsAll({'nutrition', 'wellness'})) ||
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
    final rawPayload = jsonDecode(utf8.decode(dataBytes));
    final sourceColumns = manifest['schema_version'] == 3
        ? _columnsV3
        : manifest['schema_version'] == 4
        ? _columnsV4
        : _columns;
    if (rawPayload is! Map<String, dynamic> ||
        rawPayload.length != sourceColumns.length ||
        !rawPayload.keys.toSet().containsAll(sourceColumns.keys)) {
      throw const FormatException('Unexpected data schema');
    }
    var sourceCount = 0;
    for (final entry in sourceColumns.entries) {
      final rows = rawPayload[entry.key];
      if (rows is! List || (sourceCount += rows.length) > _maxRows) {
        throw const FormatException('Invalid row count');
      }
      for (final row in rows) {
        if (row is! Map<String, dynamic> ||
            row.length != entry.value.length ||
            !row.keys.toSet().containsAll(entry.value.keys)) {
          throw const FormatException('Invalid record');
        }
      }
    }
    final payload = <String, dynamic>{...rawPayload};
    if (manifest['schema_version'] == 3) {
      payload.addAll({
        'programs': <Object>[],
        'workout_templates': <Object>[],
        'template_exercises': <Object>[],
        'schedule_slots': <Object>[],
      });
      payload['workout_sessions'] = (rawPayload['workout_sessions'] as List)
          .map(
            (row) => <String, dynamic>{
              ...row as Map<String, dynamic>,
              'template_id': null,
              'template_name_snapshot': null,
              'program_id': null,
              'program_name_snapshot': null,
            },
          )
          .toList();
    }
    if (manifest['schema_version'] != 5) {
      payload['exercises'] = (payload['exercises'] as List)
          .map(
            (row) => <String, dynamic>{
              ...row as Map<String, dynamic>,
              'muscle': '',
              'favorite': 0,
            },
          )
          .toList();
      payload['template_exercises'] = (payload['template_exercises'] as List)
          .map(
            (row) => <String, dynamic>{
              ...row as Map<String, dynamic>,
              'target_reps_min': null,
              'target_reps_max': null,
            },
          )
          .toList();
      payload['session_exercises'] = (payload['session_exercises'] as List)
          .map(
            (r) => <String, dynamic>{
              ...r as Map<String, dynamic>,
              'target_reps_min': null,
              'target_reps_max': null,
            },
          )
          .toList();
      payload['training_sets'] = (payload['training_sets'] as List)
          .map(
            (r) => <String, dynamic>{
              ...r as Map<String, dynamic>,
              'set_type': 'working',
              'rir': null,
              'rpe': null,
              'failure': 0,
              'technique': '',
              'set_note': '',
            },
          )
          .toList();
      payload['food_entries'] = <Object>[];
      payload['daily_metrics'] = <Object>[];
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
          if (table == 'food_entries' || table == 'daily_metrics') {
            final day = row['day'] as String;
            if (!WellnessRepository.validDay(day)) {
              throw const FormatException('Invalid log date');
            }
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
      if (db.select(
            '''SELECT s.id FROM schedule_slots s
          JOIN programs p ON p.id=s.program_id
          LEFT JOIN workout_templates t ON t.id=s.template_id
          WHERE (t.id IS NOT NULL AND t.program_id != s.program_id)
            OR (p.schedule_kind='weekly' AND (s.weekday IS NULL OR s.position != s.weekday-1))
            OR (p.schedule_kind='rotating' AND s.weekday IS NOT NULL)
            OR p.schedule_kind='flexible' LIMIT 1''',
          ).isNotEmpty ||
          db.select(
            '''SELECT p.id FROM programs p LEFT JOIN schedule_slots s ON s.program_id=p.id
            GROUP BY p.id HAVING (p.schedule_kind='rotating' AND COUNT(s.id)>0 AND
              (MIN(s.position)!=0 OR MAX(s.position)!=COUNT(s.id)-1 OR p.cycle_position>=COUNT(s.id)))
            OR (p.schedule_kind!='rotating' AND p.cycle_position!=0)
            OR (p.schedule_kind='rotating' AND COUNT(s.id)=0 AND p.cycle_position!=0) LIMIT 1''',
          ).isNotEmpty ||
          db.select(
            '''SELECT id FROM workout_sessions WHERE
            (template_id IS NULL AND template_name_snapshot IS NOT NULL) OR
            (template_id IS NOT NULL AND template_name_snapshot IS NULL) OR
            (program_id IS NULL AND program_name_snapshot IS NOT NULL) OR
            (program_id IS NOT NULL AND program_name_snapshot IS NULL) LIMIT 1''',
          ).isNotEmpty ||
          db.select(
            '''SELECT s.id FROM workout_sessions s JOIN workout_templates t ON t.id=s.template_id
            WHERE s.program_id IS NULL OR s.program_id != t.program_id LIMIT 1''',
          ).isNotEmpty) {
        throw const FormatException('Invalid program relationships');
      }
      try {
        FoodLibrary.decode(temporary.preference(FoodLibrary.key));
        final wellness = WellnessRepository(temporary);
        final ids = <String>{};
        for (final t in wellness.mealTemplates) {
          wellness.validateTemplate(t);
          if (!ids.add(t.id)) {
            throw const FormatException('Duplicate meal template');
          }
        }
        final plans = wellness.plans;
        for (int i = 1; i < plans.length; i++) {
          if (!plans[i].phase.start.isAfter(plans[i - 1].end)) {
            throw const FormatException('Overlapping phases');
          }
        }
        final draft = temporary.preference('nutrition_draft_v1') ?? '';
        if (draft.isNotEmpty) {
          final data = Map<String, String>.from(jsonDecode(draft) as Map);
          if (!['bulk', 'cut', 'maintain'].contains(data['goal']) ||
              !WellnessRepository.validDay(data['date'] ?? '')) {
            throw const FormatException('Invalid draft');
          }
        }
      } catch (_) {
        throw const FormatException('Invalid nutrition plan or template');
      }
      db.execute('ROLLBACK');
      return _ValidatedBackup(BackupPreview(Map.unmodifiable(counts)), payload);
    } catch (_) {
      if (db.autocommit == false) db.execute('ROLLBACK');
      rethrow;
    } finally {
      temporary.close();
    }
  }
}
