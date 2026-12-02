import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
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
  test(
    'program, schedule and template workout survive backup restore',
    () async {
      final root = Directory.systemTemp.createTempSync('forge_program_backup_');
      addTearDown(() => root.deleteSync(recursive: true));
      final source = ForgeDatabase.open(':memory:');
      ExerciseRepository(source).save(exercise('ex', 'Squat'));
      final programs = ProgramRepository(source);
      programs.createProgram('p', 'Strength', ProgramSchedule.weekly);
      programs.createTemplate('t', 'p', 'Leg day', note: 'note');
      programs.addExercise('te', 't', 'ex', 3);
      programs.setWeekly('mon', 'p', 1, 't');
      programs.startTemplate('session', 't', DateTime.utc(2026));
      final bytes = BackupExporter(source)
          .export(createdAt: DateTime.utc(2026));
      source.close();
      final dest = ForgeDatabase.open(':memory:');
      addTearDown(dest.close);
      await BackupRestorer(dest).replace(
        bytes,
        confirmed: true,
        safetyDirectory: root,
        now: DateTime.utc(2026),
      );
      final restored = ProgramRepository(dest);
      expect(restored.programs().single.name, 'Strength');
      expect(restored.slots('p').single.templateId, 't');
      expect(restored.templateExercises('t').single.targetSets, 3);
      final session = WorkoutRepository(dest).active()!;
      expect(session.programName, 'Strength');
      expect(session.templateName, 'Leg day');
      final item = WorkoutRepository(dest).exercises('session').single;
      expect(WorkoutRepository(dest).sets(item.id).length, 3);
    },
  );

  test(
    'schema 3 backup restores into schema 4 without losing records',
    () async {
      final root = Directory.systemTemp.createTempSync('forge_v3_backup_');
      addTearDown(() => root.deleteSync(recursive: true));
      final source = ForgeDatabase.open(':memory:');
      ExerciseRepository(source).save(exercise('ex', 'Squat'));
      final workouts = WorkoutRepository(source);
      workouts.start('draft', DateTime.utc(2026));
      workouts.addExercise('draft', 'item', 'ex');
      workouts.addSet(
        'item',
        const WorkoutSet(id: 'set', loadKg: 50, repetitions: 5),
      );
      final zip = ZipDecoder().decodeBytes(
        BackupExporter(source).export(createdAt: DateTime.utc(2026)),
      );
      final manifest = jsonDecode(
        utf8.decode(zip.findFile('manifest.json')!.readBytes()!),
      ) as Map<String, dynamic>;
      final data = jsonDecode(
        utf8.decode(zip.findFile('data.json')!.readBytes()!),
      ) as Map<String, dynamic>;
      for (final table in [
        'programs',
        'workout_templates',
        'template_exercises',
        'schedule_slots',
      ]) {
        data.remove(table);
      }
      for (final row in data['workout_sessions'] as List) {
        (row as Map).remove('template_id');
        row.remove('template_name_snapshot');
        row.remove('program_id');
        row.remove('program_name_snapshot');
      }
      final payload = utf8.encode(jsonEncode(data));
      manifest['schema_version'] = 3;
      manifest['entries'] = [
        {
          'path': 'data.json',
          'size': payload.length,
          'sha256': sha256.convert(payload).toString(),
        },
      ];
      final legacy = Archive()
        ..add(
          ArchiveFile.bytes('manifest.json', utf8.encode(jsonEncode(manifest))),
        )
        ..add(ArchiveFile.bytes('data.json', payload));
      source.close();
      final dest = ForgeDatabase.open(':memory:');
      addTearDown(dest.close);
      await BackupRestorer(dest).replace(
        Uint8List.fromList(ZipEncoder().encode(legacy)),
        confirmed: true,
        safetyDirectory: root,
        now: DateTime.utc(2026),
      );
      expect(WorkoutRepository(dest).active()!.id, 'draft');
      expect(WorkoutRepository(dest).sets('item').single.loadKg, 50);
      expect(ProgramRepository(dest).programs(), isEmpty);
    },
  );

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
