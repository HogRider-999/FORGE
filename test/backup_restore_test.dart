import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

Exercise exercise(String id, String name) => Exercise(
  id: id,
  name: name,
  measurement: ExerciseMeasurement.loadReps,
  equipment: '',
  archived: false,
);

void main() {
  test('restore refuses if records change after safety snapshot', () async {
    final root = Directory.systemTemp.createTempSync('forge_restore_');
    addTearDown(() => root.deleteSync(recursive: true));
    final source = ForgeDatabase.open(':memory:');
    ExerciseRepository(source).save(exercise('new', 'New'));
    final bytes = BackupExporter(source).export(createdAt: DateTime.utc(2026));
    source.close();
    final dest = ForgeDatabase.open(':memory:');
    addTearDown(dest.close);
    final exercises = ExerciseRepository(dest);
    exercises.save(exercise('old', 'Old'));
    final future = BackupRestorer(dest).replace(
      bytes,
      confirmed: true,
      safetyDirectory: root,
      now: DateTime.utc(2026),
    );
    exercises.save(exercise('later', 'Later'));
    await expectLater(future, throwsStateError);
    expect(exercises.list().map((e) => e.name).toSet(), {'Old', 'Later'});
  });

  test('restore replaces only after confirmation and leaves verified safety backup', () async {
    final root = Directory.systemTemp.createTempSync('forge_restore_');
    addTearDown(() => root.deleteSync(recursive: true));
    final source = ForgeDatabase.open(':memory:');
    ExerciseRepository(source).save(exercise('new', 'New'));
    final bytes = BackupExporter(source).export(createdAt: DateTime.utc(2026));
    source.close();
    final dest = ForgeDatabase.open(':memory:');
    addTearDown(dest.close);
    ExerciseRepository(dest).save(exercise('old', 'Old'));
    final restorer = BackupRestorer(dest);
    await expectLater(
      () => restorer.replace(
        bytes,
        confirmed: false,
        safetyDirectory: root,
        now: DateTime.utc(2026),
      ),
      throwsStateError,
    );
    expect(ExerciseRepository(dest).list().single.name, 'Old');
    final file = await restorer.replace(
      bytes,
      confirmed: true,
      safetyDirectory: root,
      now: DateTime.utc(2026),
    );
    expect(ExerciseRepository(dest).list().single.name, 'New');
    expect(
      const BackupValidator()
          .validate(await file.readAsBytes())
          .counts['exercises'],
      1,
    );
  });

  test('invalid input or failed insert leaves original data intact', () async {
    final root = Directory.systemTemp.createTempSync('forge_restore_');
    addTearDown(() => root.deleteSync(recursive: true));
    final source = ForgeDatabase.open(':memory:');
    ExerciseRepository(source).save(exercise('new', 'New'));
    final bytes = BackupExporter(source).export(createdAt: DateTime.utc(2026));
    source.close();
    final path = p.join(root.path, 'live.sqlite');
    final initial = ForgeDatabase.open(path);
    ExerciseRepository(initial).save(exercise('old', 'Old'));
    initial.close();
    final raw = sqlite3.open(path);
    raw.execute(
      "CREATE TRIGGER reject_new BEFORE INSERT ON exercises WHEN new.id='new' BEGIN SELECT RAISE(ABORT, 'rejected'); END",
    );
    raw.close();
    final dest = ForgeDatabase.open(path);
    addTearDown(dest.close);
    final restorer = BackupRestorer(dest);
    await expectLater(
      () => restorer.replace(
        Uint8List.fromList([1, 2, 3]),
        confirmed: true,
        safetyDirectory: root,
        now: DateTime.utc(2026),
      ),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      () => restorer.replace(
        bytes,
        confirmed: true,
        safetyDirectory: root,
        now: DateTime.utc(2026),
      ),
      throwsA(isA<Exception>()),
    );
    expect(ExerciseRepository(dest).list().single.name, 'Old');
    final safetyFiles = root
        .listSync()
        .whereType<Directory>()
        .where((d) => d.path.contains('forge-safety-'))
        .toList();
    expect(safetyFiles.length, 1);
    expect(
      const BackupValidator()
          .validate(
            File(p.join(safetyFiles.single.path, 'backup.zip'))
                .readAsBytesSync(),
          )
          .counts['exercises'],
      1,
    );
  });
}
