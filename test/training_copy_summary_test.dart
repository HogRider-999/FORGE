import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/exercise_page.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

ForgeDatabase _seededDb() {
  final db = ForgeDatabase.open(':memory:');
  ExerciseRepository(db).save(
    const Exercise(
      id: 'bench',
      name: 'Bench press',
      measurement: ExerciseMeasurement.loadReps,
      equipment: 'Barbell',
      archived: false,
      muscle: 'Chest',
    ),
  );
  final workouts = WorkoutRepository(db);
  // Older session: best set 75 kg x 10.
  workouts.start('w_old', DateTime.utc(2026, 12, 18, 10));
  workouts.addExercise('w_old', 'se_old', 'bench');
  workouts.addSet(
    'se_old',
    const WorkoutSet(id: 's_old', loadKg: 75, repetitions: 10, completed: true),
  );
  workouts.finish('w_old', DateTime.utc(2026, 12, 18, 11));
  // Newer session: warmup and an incomplete set must not win best/top set.
  workouts.start('w_new', DateTime.utc(2026, 12, 20, 10));
  workouts.addExercise('w_new', 'se_new', 'bench');
  workouts.addSet(
    'se_new',
    const WorkoutSet(
      id: 's_warm',
      loadKg: 100,
      repetitions: 1,
      completed: true,
      type: TrainingSetType.warmup,
    ),
  );
  workouts.addSet(
    'se_new',
    const WorkoutSet(id: 's_1', loadKg: 80, repetitions: 8, completed: true),
  );
  workouts.addSet(
    'se_new',
    const WorkoutSet(id: 's_2', loadKg: 85, repetitions: 5, completed: true),
  );
  workouts.addSet(
    'se_new',
    const WorkoutSet(id: 's_3', loadKg: 90, repetitions: 3),
  );
  workouts.finish('w_new', DateTime.utc(2026, 12, 20, 11));
  return db;
}

void main() {
  String? clipboardText;

  setUp(() {
    clipboardText = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboardText =
                (call.arguments as Map<Object?, Object?>)['text'] as String?;
          }
          return null;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('exercise detail lists recent sessions with best set', (
    tester,
  ) async {
    final db = _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ExercisePage(database: db)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bench press'));
    await tester.pumpAndSettle();
    expect(find.text('Recent sessions'), findsOneWidget);
    expect(find.text('Best 85 kg · 5 reps'), findsOneWidget);
    expect(find.text('Best 75 kg · 10 reps'), findsOneWidget);
    expect(find.textContaining('Dec'), findsNWidgets(2));
    // Edit is still reachable from the detail sheet.
    await tester.tap(find.text('Edit exercise'));
    await tester.pumpAndSettle();
    expect(find.text('Edit exercise'), findsOneWidget);
    expect(find.byType(TextFormField), findsWidgets);
  });

  testWidgets('history record copies plain-text summary', (tester) async {
    final db = _seededDb();
    addTearDown(db.close);
    final workouts = WorkoutRepository(db);
    final session = workouts.history().first;
    await tester.pumpWidget(
      MaterialApp(
        home: WorkoutRecordPage(workouts: workouts, session: session),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy summary'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Copied'), findsOneWidget);
    expect(find.text('Summary copied'), findsOneWidget);
    final date = session.startedAt.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    expect(clipboardText, contains('Workout summary'));
    expect(
      clipboardText,
      contains('Date: ${date.year}-${two(date.month)}-${two(date.day)}'),
    );
    expect(clipboardText, contains('Duration: 60 min'));
    expect(clipboardText, contains('Total sets: 3'));
    expect(clipboardText, contains('Volume: 1065.0 kg'));
    expect(
      clipboardText,
      contains('- Bench press: top set 85 kg · 5 reps (3 sets)'),
    );
  });

  testWidgets('finish summary copies plain-text summary', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    ExerciseRepository(db).save(
      const Exercise(
        id: 'bench',
        name: 'Bench press',
        measurement: ExerciseMeasurement.loadReps,
        equipment: 'Barbell',
        archived: false,
        muscle: 'Chest',
      ),
    );
    final workouts = WorkoutRepository(db);
    workouts.start(
      'w_active',
      DateTime.now().toUtc().subtract(const Duration(minutes: 45)),
    );
    workouts.addExercise('w_active', 'se_active', 'bench');
    workouts.addSet(
      'se_active',
      const WorkoutSet(
        id: 's_active',
        loadKg: 85,
        repetitions: 5,
        completed: true,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WorkoutPage(database: db)),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Finish'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Workout summary'), findsOneWidget);
    await tester.tap(find.text('Copy summary'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Copied'), findsOneWidget);
    expect(find.text('Summary copied'), findsOneWidget);
    expect(clipboardText, contains('Duration: 45 min'));
    expect(clipboardText, contains('Total sets: 1'));
    expect(clipboardText, contains('Volume: 425.0 kg'));
    expect(
      clipboardText,
      contains('- Bench press: top set 85 kg · 5 reps (1 set)'),
    );
    await tester.tap(find.text('Edit workout'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
