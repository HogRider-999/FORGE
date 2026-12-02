import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('database reopens in app-private storage', (tester) async {
    final root = await getApplicationSupportDirectory();
    final dir = await Directory(root.path).createTemp('foundation_test_');
    final path = p.join(dir.path, 'test.sqlite');
    try {
      final first = ForgeDatabase.open(path);
      first.setPreference('theme', 'dark');
      ExerciseRepository(first).save(
        const Exercise(
          id: 'integration-exercise',
          name: 'Squat',
          measurement: ExerciseMeasurement.loadReps,
          equipment: '',
          archived: false,
        ),
      );
      final programs = ProgramRepository(first);
      programs.createProgram(
        'integration-program',
        'Program',
        ProgramSchedule.weekly,
      );
      programs.createTemplate(
        'integration-template',
        'integration-program',
        'Day',
      );
      programs.addExercise(
        'integration-template-item',
        'integration-template',
        'integration-exercise',
        3,
      );
      programs.setWeekly(
        'integration-monday',
        'integration-program',
        1,
        'integration-template',
      );
      final workouts = WorkoutRepository(first);
      workouts.start('integration-workout', DateTime.utc(2026));
      workouts.addExercise(
        'integration-workout',
        'integration-session-exercise',
        'integration-exercise',
      );
      workouts.addSet(
        'integration-session-exercise',
        const WorkoutSet(
          id: 'integration-set',
          loadKg: 40,
          repetitions: 8,
          completed: true,
        ),
      );
      first.close();
      final second = ForgeDatabase.open(path);
      expect(second.preference('theme'), 'dark');
      final reopened = WorkoutRepository(second);
      expect(reopened.active()!.id, 'integration-workout');
      expect(
        reopened.sets('integration-session-exercise').single.repetitions,
        8,
      );
      final archive = BackupExporter(second)
          .export(createdAt: DateTime.utc(2026));
      final clean = ForgeDatabase.open(p.join(dir.path, 'clean.sqlite'));
      final safety = await BackupRestorer(clean).replace(
        archive,
        confirmed: true,
        safetyDirectory: dir,
        now: DateTime.utc(2026),
      );
      expect(await safety.exists(), isTrue);
      expect(WorkoutRepository(clean).active()!.id, 'integration-workout');
      expect(ProgramRepository(clean).programs().single.name, 'Program');
      expect(
        ProgramRepository(clean).slots('integration-program').single.templateId,
        'integration-template',
      );
      expect(
        WorkoutRepository(clean)
            .sets('integration-session-exercise')
            .single
            .repetitions,
        8,
      );
      clean.close();
      second.close();
    } finally {
      if (await dir.exists()) await dir.delete(recursive: true);
    }
  });
}
