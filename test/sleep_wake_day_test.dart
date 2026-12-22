import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';

void check(bool ok, String name) {
  if (!ok) throw StateError(name);
}

void main() {
  test('two nights with same bedtime date migrate to separate wake dates', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final well = WellnessRepository(db), repo = SleepLogRepository(db);
    final a = SleepSession(
      DateTime(2026, 12, 21, 0, 29).toUtc(),
      DateTime(2026, 12, 21, 8, 32).toUtc(),
      '2026-12-21',
    );
    final b = SleepSession(
      DateTime(2026, 12, 21, 22, 38).toUtc(),
      DateTime(2026, 12, 22, 7, 6).toUtc(),
      '2026-12-21',
    );
    db.setPreference(
      'sleep_log_v1',
      jsonEncode({
        'date_policy': 'bedtime_v2',
        'active': null,
        'sessions': [b.toJson(), a.toJson()],
      }),
    );
    well.saveMetrics(a.day, {'sleep': a.hours + b.hours, 'weight': 58.0});
    check(repo.read().sessions.first.day == '2026-12-22', 'migration date');
    check(
      ((well.metrics('2026-12-21')['sleep'] as num) * 60).round() == 483,
      'yesterday',
    );
    check(
      ((well.metrics('2026-12-22')['sleep'] as num) * 60).round() == 508,
      'today',
    );
    check(well.metrics('2026-12-21')['weight'] == 58.0, 'weight unchanged');
    check(
      repo.read().sessions.length == 2 &&
          db.preference('sleep_log_migration_backup_v3') != null,
      'second read and backup',
    );

    final snapshot = ForgeConnectRepository(db).snapshot(
      now: DateTime(2026, 12, 22, 12),
      days: 1,
      training: false,
      recovery: true,
    );
    expect(snapshot['sleep_date_policy'], 'wake');
    expect(snapshot['sleep_sessions'], [
      {'day': '2026-12-22', 'duration_hours': b.hours},
    ]);
    repo.start(DateTime(2026, 12, 22, 13));
    check(repo.stop(DateTime(2026, 12, 22, 13, 30)), 'nap');
    check(
      ((well.metrics('2026-12-22')['sleep'] as num) * 60).round() == 538,
      'nap total',
    );
    repo.start(DateTime(2026, 12, 22, 23));
    check(repo.stop(DateTime(2026, 12, 23, 7)), 'new overnight');
    check(well.metrics('2026-12-23')['sleep'] == 8, 'new date');
    final e = repo.read().sessions.first;
    repo.deleteSession(e);
    check(well.metrics('2026-12-23')['sleep'] == null, 'deletion');
  });

  test(
    'Active timer survives migration and restore, manual totals survive edits',
    () async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final start = DateTime(2024, 1, 1, 23);
      final raw = jsonEncode({
        'date_policy': 'bedtime_v2',
        'active': start.toUtc().toIso8601String(),
        'active_day': '2024-01-01',
        'sessions': [],
      });
      db.setPreference('sleep_log_v1', raw);
      final repo = SleepLogRepository(db);
      expect(repo.read().startedAt, start.toUtc());
      expect(
        jsonDecode(
          db.preference('sleep_log_migration_backup_v3')!,
        )['previous_log'],
        jsonDecode(raw),
      );
      final dir = await Directory.systemTemp.createTemp('wake_restore');
      addTearDown(() => dir.delete(recursive: true));
      final path = '${dir.path}/restore.sqlite';
      final target = ForgeDatabase.open(path);
      final now = DateTime.now();
      await BackupRestorer(target).replace(
        BackupExporter(db).export(createdAt: now),
        confirmed: true,
        safetyDirectory: dir,
        now: now,
      );
      target.close();
      final reopened = ForgeDatabase.open(path);
      addTearDown(reopened.close);
      final log = SleepLogRepository(reopened);
      final well = WellnessRepository(reopened);
      expect(log.stop(DateTime(2024, 1, 2, 7)), isTrue);
      expect(well.metrics('2024-01-02')['sleep'], 8);
      well.saveMetrics('2024-01-03', {'sleep': 6.5});
      final moved = log.saveSession(
        original: log.read().sessions.single,
        start: DateTime(2024, 1, 2, 23),
        end: DateTime(2024, 1, 3, 7),
      );
      expect(moved.day, '2024-01-03');
      expect(well.metrics('2024-01-02')['sleep'], isNull);
      expect(well.metrics('2024-01-03')['sleep'], 6.5);
    },
  );
}
