import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  test(
    'common movements are idempotent and never overwrite archived edits',
    () {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final repo = ExerciseRepository(db);
      repo.addCommonExercises(traditionalChinese: true);
      expect(repo.list().length, 8);
      final squat = repo.list().firstWhere((e) => e.name == '深蹲');
      repo.save(
        Exercise(
          id: squat.id,
          name: '自訂深蹲',
          measurement: squat.measurement,
          equipment: '槓鈴',
          archived: true,
        ),
      );
      repo.addCommonExercises(traditionalChinese: false);
      expect(repo.list().length, 7);
      expect(repo.list(includeArchived: true).length, 8);
      expect(
        repo
            .list(includeArchived: true)
            .firstWhere((e) => e.id == squat.id)
            .name,
        '自訂深蹲',
      );
    },
  );

  test('failed v1 to v2 migration leaves v1 data intact', () {
    final dir = Directory.systemTemp.createTempSync('forge_migration_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, 'data.sqlite');
    final old = sqlite3.open(path);
    old.execute('CREATE TABLE preferences (key TEXT PRIMARY KEY, value TEXT)');
    old.execute("INSERT INTO preferences VALUES ('theme', 'dark')");
    old.execute('CREATE TABLE exercises (id TEXT)');
    old.execute('PRAGMA user_version = 1');
    old.close();
    expect(() => ForgeDatabase.open(path), throwsA(isA<SqliteException>()));
    final check = sqlite3.open(path);
    expect(check.select('PRAGMA user_version').first.values.first, 1);
    expect(
      check.select('SELECT value FROM preferences').first['value'],
      'dark',
    );
    check.close();
  });

  test('v1 data survives migration and exercises persist and archive', () {
    final dir = Directory.systemTemp.createTempSync('forge_migration_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, 'data.sqlite');
    final old = sqlite3.open(path);
    old.execute(
      'CREATE TABLE preferences (key TEXT PRIMARY KEY NOT NULL, value TEXT NOT NULL)',
    );
    old.execute("INSERT INTO preferences VALUES ('theme', 'dark')");
    old.execute('PRAGMA user_version = 1');
    old.close();

    final db = ForgeDatabase.open(path);
    expect(db.preference('theme'), 'dark');
    final repository = ExerciseRepository(db);
    repository.save(
      const Exercise(
        id: 'stable-id',
        name: ' Squat ',
        measurement: ExerciseMeasurement.loadReps,
        equipment: ' Barbell ',
        archived: false,
      ),
    );
    expect(repository.list().single.name, 'Squat');
    expect(repository.list().single.equipment, 'Barbell');
    db.close();

    final reopened = ForgeDatabase.open(path);
    final reopenedRepository = ExerciseRepository(reopened);
    expect(reopenedRepository.list().single.id, 'stable-id');
    reopenedRepository.archive('stable-id');
    expect(reopenedRepository.list(), isEmpty);
    expect(
      reopenedRepository.list(includeArchived: true).single.archived,
      isTrue,
    );
    reopened.close();
  });

  test('invalid exercise is rejected without writing', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repository = ExerciseRepository(db);
    expect(
      () => repository.save(
        const Exercise(
          id: 'id',
          name: ' ',
          measurement: ExerciseMeasurement.time,
          equipment: '',
          archived: false,
        ),
      ),
      throwsArgumentError,
    );
    expect(repository.list(), isEmpty);
  });
}
