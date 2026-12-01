import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('export refuses a database containing an unknown table', () {
    final dir = Directory.systemTemp.createTempSync('forge_schema_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, 'database.sqlite');
    ForgeDatabase.open(path).close();
    final raw = sqlite3.open(path);
    raw.execute('CREATE TABLE future_data (id TEXT)');
    raw.close();
    final db = ForgeDatabase.open(path);
    addTearDown(db.close);
    expect(
      () => BackupExporter(db).export(createdAt: DateTime.utc(2026)),
      throwsStateError,
    );
  });

  test('export contains current records, schema and matching hash', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    db.setPreference('theme', 'dark');
    ExerciseRepository(db).save(
      const Exercise(
        id: 'ex',
        name: 'Squat',
        measurement: ExerciseMeasurement.loadReps,
        equipment: 'Barbell',
        archived: false,
      ),
    );
    final workouts = WorkoutRepository(db);
    workouts.start('draft', DateTime.utc(2026));
    workouts.addExercise('draft', 'item', 'ex');
    workouts.addSet('item', const WorkoutSet(id: 'set', repetitions: 5));
    final bytes = BackupExporter(db).export(createdAt: DateTime.utc(2026, 2));
    final zip = ZipDecoder().decodeBytes(bytes, verify: true);
    expect(zip.files.map((entry) => entry.name).toSet(), {
      'manifest.json',
      'data.json',
    });
    final manifest = jsonDecode(
      utf8.decode(zip.findFile('manifest.json')!.readBytes()!),
    ) as Map<String, dynamic>;
    final data = zip.findFile('data.json')!.readBytes()!;
    final entry = (manifest['entries'] as List).single as Map<String, dynamic>;
    expect(entry['sha256'], sha256.convert(data).toString());
    expect(entry['size'], data.length);
    expect(manifest['schema_version'], ForgeDatabase.schemaVersion);
    final payload = jsonDecode(utf8.decode(data)) as Map<String, dynamic>;
    expect((payload['preferences'] as List).single['value'], 'dark');
    expect((payload['exercises'] as List).single['name'], 'Squat');
    expect((payload['workout_sessions'] as List).single['status'], 'active');
    expect(
      (payload['session_exercises'] as List).single['name_snapshot'],
      'Squat',
    );
    expect((payload['training_sets'] as List).single['repetitions'], 5);
    expect((payload['training_sets'] as List).single['load_kg'], isNull);
    final preview = const BackupValidator().validate(bytes);
    expect(preview.counts['training_sets'], 1);
    expect(preview.counts['preferences'], 1);
  });

  test('validator rejects checksum mismatch, traversal and duplicate IDs', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    ExerciseRepository(db).save(
      const Exercise(
        id: 'ex',
        name: 'Squat',
        measurement: ExerciseMeasurement.loadReps,
        equipment: '',
        archived: false,
      ),
    );
    final original = ZipDecoder().decodeBytes(
      BackupExporter(db).export(createdAt: DateTime.utc(2026)),
    );
    final originalData = original.findFile('data.json')!.readBytes()!;
    final manifestBytes = original.findFile('manifest.json')!.readBytes()!;
    Uint8List pack(String dataPath, List<int> data, List<int> manifest) {
      final archive = Archive()
        ..add(ArchiveFile.bytes('manifest.json', manifest))
        ..add(ArchiveFile.bytes(dataPath, data));
      return Uint8List.fromList(ZipEncoder().encode(archive));
    }

    final badData = utf8.encode('{}');
    expect(
      () => const BackupValidator().validate(
        pack('data.json', badData, manifestBytes),
      ),
      throwsFormatException,
    );
    expect(
      () => const BackupValidator().validate(
        pack('../data.json', originalData, manifestBytes),
      ),
      throwsFormatException,
    );
    final payload =
        jsonDecode(utf8.decode(originalData)) as Map<String, dynamic>;
    final exercises = payload['exercises'] as List;
    exercises.add(Map<String, dynamic>.from(exercises.single));
    final duplicateData = utf8.encode(jsonEncode(payload));
    final manifest =
        jsonDecode(utf8.decode(manifestBytes)) as Map<String, dynamic>;
    manifest['entries'] = [
      {
        'path': 'data.json',
        'size': duplicateData.length,
        'sha256': sha256.convert(duplicateData).toString(),
      },
    ];
    expect(
      () => const BackupValidator().validate(
        pack('data.json', duplicateData, utf8.encode(jsonEncode(manifest))),
      ),
      throwsA(isA<Exception>()),
    );
    expect(ExerciseRepository(db).list().single.name, 'Squat');
  });

  test(
    'validator rejects oversized, symbolic-link and broken-reference archives',
    () {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      ExerciseRepository(db).save(
        const Exercise(
          id: 'ex',
          name: 'Squat',
          measurement: ExerciseMeasurement.loadReps,
          equipment: '',
          archived: false,
        ),
      );
      final workouts = WorkoutRepository(db);
      workouts.start('draft', DateTime.utc(2026));
      workouts.addExercise('draft', 'item', 'ex');
      final original = ZipDecoder().decodeBytes(
        BackupExporter(db).export(createdAt: DateTime.utc(2026)),
      );
      final manifestBytes = original.findFile('manifest.json')!.readBytes()!;
      final dataBytes = original.findFile('data.json')!.readBytes()!;
      expect(
        () => const BackupValidator().validate(Uint8List(10 * 1024 * 1024 + 1)),
        throwsFormatException,
      );
      final link = ArchiveFile.bytes('data.json', dataBytes)
        ..symbolicLink = '../outside';
      final withLink = Archive()
        ..add(ArchiveFile.bytes('manifest.json', manifestBytes))
        ..add(link);
      expect(
        () => const BackupValidator().validate(
          Uint8List.fromList(ZipEncoder().encode(withLink)),
        ),
        throwsFormatException,
      );
      final payload =
          jsonDecode(utf8.decode(dataBytes)) as Map<String, dynamic>;
      ((payload['session_exercises'] as List).single
              as Map<String, dynamic>)['exercise_id'] =
          'missing';
      final brokenData = utf8.encode(jsonEncode(payload));
      final manifest =
          jsonDecode(utf8.decode(manifestBytes)) as Map<String, dynamic>;
      manifest['entries'] = [
        {
          'path': 'data.json',
          'size': brokenData.length,
          'sha256': sha256.convert(brokenData).toString(),
        },
      ];
      final broken = Archive()
        ..add(
          ArchiveFile.bytes('manifest.json', utf8.encode(jsonEncode(manifest))),
        )
        ..add(ArchiveFile.bytes('data.json', brokenData));
      expect(
        () => const BackupValidator().validate(
          Uint8List.fromList(ZipEncoder().encode(broken)),
        ),
        throwsA(isA<Exception>()),
      );
      expect(workouts.active()!.id, 'draft');
    },
  );
}
