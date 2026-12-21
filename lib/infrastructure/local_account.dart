part of 'forge_database.dart';

class LocalAccount {
  const LocalAccount(this.database);
  final ForgeDatabase database;
  static const languageKey = 'local_language_v1';
  static const readyKey = 'local_ready_v1';
  static const free = '@free';
  static const defaults = {
    'wake': '07:00',
    'bed': '23:00',
    'goal': 'maintain',
    'weeks': '12',
  };
  bool get ready => database.preference(readyKey) == '1';
  String? get language => database.preference(languageKey);
  String get selected {
    final id = database.preference('selected_training_program');
    if (id == free) return free;
    final programs = ProgramRepository(database).programs();
    return programs.any((p) => p.id == id)
        ? id!
        : programs.firstOrNull?.id ?? '';
  }

  Map<String, String> read() {
    final id = selected;
    return {
      for (final k in ['nickname', 'wake', 'bed', 'goal'])
        k: database.preference('rhythm_$k') ?? '',
      'plan': id,
      for (final k in ['start', 'weeks'])
        k: database.preference('rhythm_${id}_$k') ?? '',
    };
  }

  static DateTime? lastDay(String? start, String? weeks) {
    final n = int.tryParse(weeks ?? '') ?? 0;
    if (n < 1 ||
        n > 104 ||
        start == null ||
        !WellnessRepository.validDay(start)) {
      return null;
    }
    final d = DateTime.parse(start);
    return DateTime(d.year, d.month, d.day + n * 7 - 1);
  }

  static const plans = {
    'upper': (
      'Upper / Lower',
      '上下身分化',
      [
        (1, 'Upper A', '上身 A', [1, 12, 11, 14, 20, 18]),
        (2, 'Lower A', '下身 A', [0, 25, 26, 28, 30]),
        (4, 'Upper B', '上身 B', [8, 13, 3, 16, 17, 21]),
        (5, 'Lower B', '下身 B', [23, 27, 24, 26, 29]),
      ],
    ),
    'ppl': (
      'Push / Pull / Legs',
      '推、拉、腿',
      [
        (1, 'Push', '推', [1, 8, 3, 14, 20]),
        (3, 'Pull', '拉', [11, 12, 16, 18, 19]),
        (5, 'Legs', '腿', [0, 25, 24, 26, 28]),
      ],
    ),
    'hit': (
      'HIT · 4 days',
      '高強度分化 · 四日',
      [
        (1, 'Shoulders, triceps & abs', '肩、三頭與腹', [3, 14, 20, 21, 30]),
        (2, 'Back & rear delts', '背與後三角', [12, 11, 13, 16]),
        (4, 'Chest, biceps & abs', '胸、二頭與腹', [8, 10, 9, 18, 17, 30]),
        (6, 'Legs & calves', '腿與小腿', [22, 23, 25, 26, 28]),
      ],
    ),
  };
  String _seed(String code, bool zh) {
    final db = database._db;
    final old = database.preference('rhythm_seed_$code');
    if (old != null &&
        db.select('SELECT id FROM programs WHERE id=? AND archived=0', [
          old,
        ]).isNotEmpty) {
      return old;
    }
    final plan = plans[code]!;
    const uuid = Uuid();
    final pid = uuid.v4();
    db.execute(
      "INSERT INTO programs(id,name,schedule_kind) VALUES(?,?,'weekly')",
      [pid, zh ? plan.$2 : plan.$1],
    );
    final slots = <int, String>{};
    for (final (position, day) in plan.$3.indexed) {
      final tid = uuid.v4();
      slots[day.$1] = tid;
      db.execute(
        'INSERT INTO workout_templates(id,program_id,name,position) VALUES(?,?,?,?)',
        [tid, pid, zh ? day.$3 : day.$2, position],
      );
      for (final (index, i) in day.$4.indexed) {
        final move = ExerciseRepository.movements[i];
        final found = db.select(
          'SELECT id FROM exercises WHERE archived=0 AND (id=? OR name=? COLLATE NOCASE OR name=?) ORDER BY id=? DESC LIMIT 1',
          [move.$1, move.$2, move.$3, move.$1],
        ).firstOrNull;
        final eid = found?['id'] as String? ?? uuid.v4();
        if (found == null) {
          db.execute(
            'INSERT INTO exercises(id,name,measurement,equipment,muscle) VALUES(?,?,?,?,?)',
            [eid, zh ? move.$3 : move.$2, move.$4.name, move.$6, move.$5],
          );
        }
        db.execute(
          'INSERT INTO template_exercises(id,template_id,exercise_id,position,target_sets) VALUES(?,?,?,?,?)',
          [uuid.v4(), tid, eid, index, code == 'hit' ? 1 : 2],
        );
      }
    }
    for (int i = 1; i <= 7; i++) {
      db.execute(
        'INSERT INTO schedule_slots(id,program_id,position,weekday,template_id) VALUES(?,?,?,?,?)',
        [uuid.v4(), pid, i - 1, i, slots[i]],
      );
    }
    database.setPreference('rhythm_seed_$code', pid);
    return pid;
  }

  void complete(Map<String, String> values, {required bool zh}) {
    final db = database._db;
    db.execute('BEGIN IMMEDIATE');
    try {
      var id = values['plan'] ?? '';
      if (id.startsWith('new:')) id = _seed(id.substring(4), zh);
      if (id.isEmpty) id = selected;
      if (id.isNotEmpty &&
          id != free &&
          !ProgramRepository(database).programs().any((p) => p.id == id)) {
        throw StateError('Program unavailable');
      }
      if (id.isNotEmpty) {
        database.setPreference('selected_training_program', id);
      }
      for (final k in ['nickname', 'wake', 'bed', 'goal']) {
        database.setPreference('rhythm_$k', values[k]?.trim() ?? '');
      }
      for (final k in ['start', 'weeks']) {
        database.setPreference('rhythm_${id}_$k', values[k] ?? '');
      }
      database.setPreference(languageKey, zh ? 'zh' : 'en');
      database.setPreference(readyKey, '1');
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
  }

  Future<void> verifiedReset({
    required bool confirmed,
    required String catalogPath,
    required bool zh,
    required SafetyBackupStore store,
  }) async {
    if (!confirmed) {
      throw StateError('Confirmation required');
    }
    final now = DateTime.now();
    final bytes = BackupExporter(database).export(createdAt: now);
    const validator = BackupValidator();
    validator.validate(bytes);
    final (saved, _) = await store.writeAndReadBack(bytes);
    validator.validate(saved);
    if (sha256.convert(saved) != sha256.convert(bytes) ||
        sha256.convert(_snapshotData(database._db)) !=
            sha256.convert(
              ZipDecoder()
                  .decodeBytes(saved)
                  .findFile('data.json')!
                  .readBytes()!,
            )) {
      throw StateError('Safety backup mismatch');
    }
    reset(confirmed: confirmed, catalogPath: catalogPath, zh: zh);
  }

  void reset({
    required bool confirmed,
    required String catalogPath,
    required bool zh,
  }) {
    if (!confirmed) throw StateError('Confirmation required');
    final db = database._db;
    final attach = platform_db.databaseExists(catalogPath);
    if (attach) db.execute('ATTACH DATABASE ? AS rhythm_food', [catalogPath]);
    try {
      db.execute('BEGIN IMMEDIATE');
      try {
        if (attach) {
          db.execute(
            "DELETE FROM rhythm_food.catalog WHERE key NOT LIKE 'tw:%'",
          );
        }
        for (final table in BackupValidator._columns.keys.toList().reversed) {
          db.execute('DELETE FROM main.$table');
        }
        ExerciseRepository(database)._populate(traditionalChinese: zh);
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
    } finally {
      if (attach) db.execute('DETACH DATABASE rhythm_food');
    }
  }
}
