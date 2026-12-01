import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/backup/presentation/backup_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

class FakeFiles implements BackupFileAccess {
  FakeFiles(this.root);
  final Directory root;
  Uint8List? selected;
  Uint8List? saved;
  Uint8List? safetyData;
  String? savedName;
  bool safetyRequested = false;
  @override
  Future<Uint8List?> pick() async => selected;
  @override
  Future<bool> save(Uint8List bytes, {required String fileName}) async {
    saved = bytes;
    savedName = fileName;
    return true;
  }

  @override
  Future<Directory> safetyDirectory() async {
    safetyRequested = true;
    return root;
  }

  @override
  Future<Uint8List?> latestSafety() async => safetyData;
}

void main() {
  test('latest safety lookup skips corrupt newer copy', () async {
    final root = Directory.systemTemp.createTempSync('forge_safety_lookup_');
    addTearDown(() => root.deleteSync(recursive: true));
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final bytes = BackupExporter(db).export(createdAt: DateTime.utc(2026));
    final validDir = await Directory(p.join(root.path, 'forge-safety-valid'))
        .create();
    final corruptDir = await Directory(
      p.join(root.path, 'forge-safety-corrupt'),
    ).create();
    final valid = await File(p.join(validDir.path, 'backup.zip'))
        .writeAsBytes(bytes);
    final corrupt = await File(p.join(corruptDir.path, 'backup.zip'))
        .writeAsBytes([1, 2, 3]);
    await valid.setLastModified(DateTime.utc(2026));
    await corrupt.setLastModified(DateTime.utc(2026, 1, 2));
    expect(await readLatestSafety(root), bytes);
  });

  testWidgets('export safety backup is available when a verified copy exists', (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync('forge_ui_safety_');
    addTearDown(() => root.deleteSync(recursive: true));
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final files = FakeFiles(root)
      ..safetyData = BackupExporter(db).export(createdAt: DateTime.utc(2026));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BackupPage(database: db, files: files, onRestored: () {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export latest safety backup'));
    await tester.pumpAndSettle();
    expect(files.savedName, 'forge-safety-backup.zip');
    expect(files.saved, files.safetyData);
  });

  testWidgets('export and confirmed restore use validated backup', (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync('forge_ui_backup_');
    addTearDown(() => root.deleteSync(recursive: true));
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final exercises = ExerciseRepository(db);
    exercises.save(
      const Exercise(
        id: 'first',
        name: 'First',
        measurement: ExerciseMeasurement.time,
        equipment: '',
        archived: false,
      ),
    );
    final files = FakeFiles(root);
    var restored = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BackupPage(
            database: db,
            files: files,
            onRestored: () => restored = true,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Export data'));
    await tester.pumpAndSettle();
    expect(files.saved, isNotNull);
    files.selected = files.saved;
    exercises.save(
      const Exercise(
        id: 'second',
        name: 'Second',
        measurement: ExerciseMeasurement.time,
        equipment: '',
        archived: false,
      ),
    );
    await tester.tap(find.text('Import data'));
    await tester.pumpAndSettle();
    expect(find.text('Exercises: 1, workouts: 0, sets: 0'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(exercises.list().length, 2);
    await tester.tap(find.text('Import data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      for (var i = 0; i < 100 && !restored; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(
      find.text('Backup operation failed. Check the file and try again.'),
      findsNothing,
    );
    expect(files.safetyRequested, isTrue);
    expect(restored, isTrue);
    expect(exercises.list().single.name, 'First');
  });
}
