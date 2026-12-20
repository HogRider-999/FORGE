import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';

void main() {
  test('catalog initializes once and preserves custom names, favorites and archived entries', () {
    final db = ForgeDatabase.open(':memory:');
    try {
      final repo = ExerciseRepository(db);
      repo.ensureBuiltInExercises(traditionalChinese: false);
      expect(repo.list().length, ExerciseRepository.catalogSize);
      final bench = repo.list().firstWhere((e) => e.name == 'Bench press');
      repo.setFavorite(bench.id, true);
      repo.archive(bench.id);
      repo.ensureBuiltInExercises(traditionalChinese: true);
      repo.addCommonExercises(traditionalChinese: true);
      expect(repo.list().length, ExerciseRepository.catalogSize - 1);
      final archived = repo
          .list(includeArchived: true)
          .firstWhere((e) => e.id == bench.id);
      expect(archived.archived, true);
      expect(archived.favorite, true);
      expect(archived.name, 'Bench press');
    } finally {
      db.close();
    }
  });
  test(
    'pre-existing same-name custom movement is not overwritten or duplicated',
    () {
      final db = ForgeDatabase.open(':memory:');
      try {
        final repo = ExerciseRepository(db);
        repo.save(
          const Exercise(
            id: 'custom',
            name: ' BENCH PRESS ',
            measurement: ExerciseMeasurement.loadReps,
            equipment: 'Custom',
            archived: false,
            favorite: true,
          ),
        );
        repo.ensureBuiltInExercises(traditionalChinese: false);
        final matches = repo.list().where(
          (e) => e.name.toLowerCase() == 'bench press',
        );
        expect(matches.single.id, 'custom');
        expect(matches.single.favorite, true);
        expect(matches.single.equipment, 'Custom');
        expect(repo.list().length, ExerciseRepository.catalogSize);
      } finally {
        db.close();
      }
    },
  );
  test(
    'sleep survives database reopen, records bedtime day and separates naps',
    () async {
      final dir = await Directory.systemTemp.createTemp('forge-sleep-');
      final path = '${dir.path}${Platform.pathSeparator}forge.sqlite';
      var db = ForgeDatabase.open(path);
      try {
        final bedtime = DateTime(2026, 12, 10, 23);
        SleepLogRepository(db).start(bedtime);
        db.close();
        db = ForgeDatabase.open(path);
        final repo = SleepLogRepository(db);
        expect(repo.read().startedAt, bedtime.toUtc());
        expect(repo.stop(DateTime(2026, 12, 11, 7)), true);
        expect(repo.read().startedAt, isNull);
        expect(repo.read().sessions.single.duration, const Duration(hours: 8));
        expect(repo.read().sessions.single.day, '2026-12-10');
        expect(WellnessRepository(db).metrics('2026-12-10')['sleep'], 8);
        expect(WellnessRepository(db).metrics('2026-12-11')['sleep'], isNull);
        repo.start(DateTime(2026, 12, 11, 14));
        expect(repo.stop(DateTime(2026, 12, 11, 14, 30)), true);
        expect(WellnessRepository(db).metrics('2026-12-11')['sleep'], 0.5);
        expect(WellnessRepository(db).metrics('2026-12-10')['sleep'], 8);
      } finally {
        db.close();
        await dir.delete(recursive: true);
      }
    },
  );
  test('manual metric remains intact and clock reversal does not discard active timer', () {
    final db = ForgeDatabase.open(':memory:');
    try {
      final repo = SleepLogRepository(db);
      final wellness = WellnessRepository(db);
      wellness.saveMetrics('2026-12-11', {'sleep': 7, 'energy': 4});
      final start = DateTime(2026, 12, 11, 1);
      repo.start(start);
      expect(
        () => repo.stop(start.subtract(const Duration(minutes: 1))),
        throwsStateError,
      );
      expect(repo.read().startedAt, start.toUtc());
      expect(repo.stop(start.add(const Duration(hours: 5))), false);
      expect(repo.read().sessions.single.duration, const Duration(hours: 5));
      expect(wellness.metrics('2026-12-11')['sleep'], 7);
      expect(wellness.metrics('2026-12-11')['energy'], 4);
    } finally {
      db.close();
    }
  });
  test(
    'legacy wake-date session is reassigned once, other measurements remain',
    () {
      final db = ForgeDatabase.open(':memory:');
      try {
        final wellness = WellnessRepository(db);
        final start = DateTime(2026, 12, 10, 23, 43),
            end = DateTime(2026, 12, 11, 7, 57);
        final hours =
            end.difference(start).inMilliseconds / Duration.millisecondsPerHour;
        wellness.saveMetrics('2026-12-11', {'sleep': hours, 'energy': 4});
        db.setPreference(
          'sleep_log_v1',
          jsonEncode({
            'active': null,
            'sessions': [
              {
                'start': start.toUtc().toIso8601String(),
                'end': end.toUtc().toIso8601String(),
                'day': '2026-12-11',
              },
            ],
          }),
        );
        final repo = SleepLogRepository(db);
        expect(repo.read().sessions.single.day, '2026-12-10');
        expect(repo.read().sessions.single.day, '2026-12-10');
        expect(wellness.metrics('2026-12-10')['sleep'], hours);
        expect(wellness.metrics('2026-12-11')['sleep'], isNull);
        expect(wellness.metrics('2026-12-11')['energy'], 4);
      } finally {
        db.close();
      }
    },
  );
  test(
    'migration retains conflicting manual sleep at destination and source',
    () {
      final db = ForgeDatabase.open(':memory:');
      try {
        final wellness = WellnessRepository(db);
        wellness.saveMetrics('2026-12-10', {'sleep': 7});
        wellness.saveMetrics('2026-12-11', {'sleep': 6});
        db.setPreference(
          'sleep_log_v1',
          jsonEncode({
            'active': null,
            'sessions': [
              {
                'start': DateTime(2026, 12, 10, 23).toUtc().toIso8601String(),
                'end': DateTime(2026, 12, 11, 7).toUtc().toIso8601String(),
                'day': '2026-12-11',
              },
            ],
          }),
        );
        expect(SleepLogRepository(db).read().sessions.single.day, '2026-12-10');
        expect(wellness.metrics('2026-12-10')['sleep'], 7);
        expect(wellness.metrics('2026-12-11')['sleep'], 6);
      } finally {
        db.close();
      }
    },
  );
  test('bilingual catalog search retains saved exercise name', () {
    final db = ForgeDatabase.open(':memory:');
    try {
      final repo = ExerciseRepository(db);
      repo.ensureBuiltInExercises(traditionalChinese: true);
      final match = repo
          .list()
          .where((e) => ExerciseRepository.matches(e, 'archer pull-up'))
          .toList();
      expect(match, isNotEmpty);
      expect(
        match.any(
          (e) => ExerciseRepository.namesFor(e.id)?.$1 == 'Archer pull-up',
        ),
        true,
      );
    } finally {
      db.close();
    }
  });
}
