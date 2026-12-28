import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/measure_format.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';

Widget _zhApp(Widget home) => MaterialApp(
  locale: const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  supportedLocales: const [
    Locale('en'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  ],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  home: home,
);

void main() {
  group('measure format helpers', () {
    test('clock duration formats min:sec and hr:min:sec', () {
      expect(clockDuration(0), '0:00');
      expect(clockDuration(45), '0:45');
      expect(clockDuration(1530), '25:30');
      expect(clockDuration(3930), '1:05:30');
    });

    test('parse min:sec, hr:min:sec, and plain numbers', () {
      expect(parseClockDuration('25:30', plainMinutes: true), 1530);
      expect(parseClockDuration('1:05:30', plainMinutes: true), 3930);
      // Cardio: plain number is minutes.
      expect(parseClockDuration('25', plainMinutes: true), 1500);
      expect(parseClockDuration('25.5', plainMinutes: true), 1530);
      // Timed holds: plain number is seconds, colon form still works.
      expect(parseClockDuration('60', plainMinutes: false), 60);
      expect(parseClockDuration('1:30', plainMinutes: false), 90);
      expect(parseClockDuration('', plainMinutes: true), isNull);
      expect(parseClockDuration('25:99', plainMinutes: true), isNull);
      expect(parseClockDuration('abc', plainMinutes: true), isNull);
      expect(parseClockDuration('-5', plainMinutes: true), isNull);
    });

    test('smart distance switches km/m, pace needs both values', () {
      expect(smartDistance(5200, zh: false), '5.2 km');
      expect(smartDistance(5200, zh: true), '5.2 公里');
      expect(smartDistance(800, zh: false), '800 m');
      expect(smartDistance(800, zh: true), '800 公尺');
      expect(kmInputText(5200), '5.2');
      expect(kmInputText(20), '0.02');
      expect(pacePerKm(1500, 5000), '5:00 /km');
      expect(pacePerKm(1530, 5000), '5:06 /km');
      expect(pacePerKm(null, 5000), isNull);
      expect(pacePerKm(1500, null), isNull);
      expect(pacePerKm(1500, 0), isNull);
    });

    test('cardio catalog: machines with distance readouts are distance', () {
      final byName = {for (final m in ExerciseRepository.movements) m.$2: m.$4};
      for (final name in [
        'Running',
        'Treadmill running',
        'Stationary cycling',
        'Rowing ergometer',
        'Stair climber',
        'Elliptical trainer',
        'Air bike',
        'Outdoor cycling',
        'Swimming',
        'Ski ergometer',
      ]) {
        expect(byName[name], ExerciseMeasurement.distance, reason: name);
      }
      // Holds stay time-only.
      expect(byName['Plank'], ExerciseMeasurement.time);
      expect(byName['Jump rope'], ExerciseMeasurement.time);
    });
  });

  testWidgets('running set records time (min:sec) and distance (km)', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final workouts = WorkoutRepository(db);
    ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: true);
    final running = ExerciseRepository.movements.firstWhere(
      (m) => m.$2 == 'Running',
    );
    workouts.start('session', DateTime.now());
    workouts.addExercise('session', 'ex', running.$1);
    workouts.addSet('ex', const WorkoutSet(id: 'set1'));

    await tester.pumpWidget(_zhApp(Scaffold(body: WorkoutPage(database: db))));
    await tester.pump();

    // Both fields exist: 時間 and 公里 columns, +/- 1 分鐘 stepper.
    expect(find.text('時間'), findsWidgets);
    expect(find.text('公里'), findsWidgets);
    expect(find.text('+ 1 分鐘'), findsOneWidget);
    expect(find.text('+ 100 公尺'), findsOneWidget);

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    // Type 25:30 time and 5 km distance.
    await tester.enterText(fields.first, '25:30');
    await tester.pump();
    await tester.enterText(fields.last, '5');
    await tester.pump();

    var set = workouts.sets('ex').single;
    expect(set.durationSeconds, 1530);
    expect(set.distanceMeters, 5000);

    // Pace shows once both are recorded.
    expect(find.textContaining('配速 5:06 /km'), findsWidgets);

    // +1 minute stepper adds exactly a minute.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('+ 1 分鐘'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ 1 分鐘'));
    await tester.pump();
    set = workouts.sets('ex').single;
    expect(set.durationSeconds, 1590);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('cardio set completes with time only, old distance kept', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final workouts = WorkoutRepository(db);
    ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: false);
    final running = ExerciseRepository.movements.firstWhere(
      (m) => m.$2 == 'Running',
    );
    workouts.start('session', DateTime.now());
    workouts.addExercise('session', 'ex', running.$1);
    // Legacy record: distance only, no duration.
    workouts.addSet(
      'ex',
      const WorkoutSet(id: 'old', distanceMeters: 3000, completed: true),
    );
    workouts.addSet('ex', const WorkoutSet(id: 'set1'));

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WorkoutPage(database: db)),
      ),
    );
    await tester.pump();

    // Legacy completed set still displays (3 km), nothing fabricated.
    expect(find.text('3'), findsWidgets);
    expect(find.textContaining('/km'), findsNothing);

    // Plain number in the time field means minutes for cardio.
    final fields = find.byType(TextField);
    await tester.enterText(fields.first, '20');
    await tester.pump();
    expect(workouts.sets('ex').last.durationSeconds, 1200);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('cardio table fits 320px at 1.6x text', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final workouts = WorkoutRepository(db);
    ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: true);
    final running = ExerciseRepository.movements.firstWhere(
      (m) => m.$2 == 'Running',
    );
    workouts.start('session', DateTime.now());
    workouts.addExercise('session', 'ex', running.$1);
    workouts.addSet(
      'ex',
      const WorkoutSet(id: 'set1', durationSeconds: 1530, distanceMeters: 5200),
    );

    await tester.pumpWidget(
      _zhApp(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.6),
          ),
          child: Scaffold(body: WorkoutPage(database: db)),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final texts = tester
        .widgetList<EditableText>(find.byType(EditableText))
        .map((e) => e.controller.text)
        .toList();
    expect(texts, containsAll(['25:30', '5.2']));

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
