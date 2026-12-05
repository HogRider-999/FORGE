import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/application/workout_controller.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:path/path.dart' as p;

void main() {
  test('deadline and exercise-specific default survive database reopen', () {
    final dir = Directory.systemTemp.createTempSync('forge_rest_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, 'data.sqlite');
    final first = ForgeDatabase.open(path);
    ExerciseRepository(first).save(
      const Exercise(
        id: 'squat',
        name: 'Squat',
        measurement: ExerciseMeasurement.loadReps,
        equipment: '',
        archived: false,
      ),
    );
    final workouts = WorkoutRepository(first);
    final now = DateTime.utc(2026, 1, 1, 12);
    workouts.start('draft', now);
    workouts.addExercise('draft', 'item', 'squat');
    final controller = WorkoutController(first);
    controller.startRest('draft', 'squat', 120, now: now);
    controller.pauseRest('draft', now: now.add(const Duration(seconds: 30)));
    expect(
      controller.restRemaining('draft', now: now.add(const Duration(hours: 2))),
      const Duration(seconds: 90),
    );
    controller.adjustRest('draft', -15, now: now);
    expect(controller.restRemaining('draft'), const Duration(seconds: 75));
    expect(controller.restTarget('draft'), 120);
    controller.resetRest('draft', now: now);
    expect(
      controller.restDeadline('draft'),
      now.add(const Duration(seconds: 120)),
    );
    controller.pauseRest('draft', now: now.add(const Duration(seconds: 45)));
    controller.resumeRest('draft', now: now.add(const Duration(seconds: 45)));
    expect(
      controller.restDeadline('draft'),
      now.add(const Duration(seconds: 120)),
    );
    expect(controller.restDeadline('other'), isNull);
    expect(
      () => controller.startRest('draft', 'squat', 0),
      throwsArgumentError,
    );
    controller.dispose();
    first.close();
    final reopened = ForgeDatabase.open(path);
    final restored = WorkoutController(reopened);
    expect(restored.restTarget('draft'), 120);
    expect(restored.defaultRestSeconds('squat'), 120);
    expect(restored.defaultRestSeconds('other'), 90);
    expect(
      restored.restDeadline('draft'),
      now.add(const Duration(seconds: 120)),
    );
    restored.dismissRest();
    expect(restored.restDeadline('draft'), isNull);
    restored.dispose();
    reopened.close();
  });
}
