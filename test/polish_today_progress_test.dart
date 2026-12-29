import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/training/presentation/progress_page.dart';
import 'package:forge/features/training/presentation/training_dashboard.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _harness(
  Widget child, {
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  bool disableAnimations = false,
}) => MaterialApp(
  theme: ForgeTheme.make(Brightness.light),
  darkTheme: ForgeTheme.make(Brightness.dark),
  themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
  locale: locale,
  supportedLocales: const [Locale('en'), _zh],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  builder: (context, widget) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: disableAnimations,
    ),
    child: widget!,
  ),
  home: Scaffold(body: child),
);

void _small(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

ForgeDatabase _todayDb() {
  final db = ForgeDatabase.open(':memory:');
  final wellness = WellnessRepository(db);
  final today = WellnessRepository.dateKey(DateTime.now());
  wellness.saveTargets(const NutritionTargets(2400, 160, 260, 80));
  wellness.saveFood(
    FoodEntry(
      id: 'f1',
      day: today,
      meal: 'Breakfast',
      name: 'Oats',
      kcal: 520,
      protein: 42,
      carbs: 62,
      fat: 11,
    ),
  );
  wellness.saveMetrics(today, {'weight': 72.4});
  return db;
}

ForgeDatabase _historyDb() {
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
  final now = DateTime.now();
  void session(String id, DateTime start, double kg, int reps) {
    workouts.start(id, start);
    workouts.addExercise(id, 'se_$id', 'bench');
    workouts.addSet(
      'se_$id',
      WorkoutSet(id: 's_$id', loadKg: kg, repetitions: reps, completed: true),
    );
    workouts.finish(id, start.add(const Duration(minutes: 45)));
  }

  session('w_old', now.subtract(const Duration(days: 3, hours: 1)), 80, 8);
  session('w_new', now.subtract(const Duration(hours: 2)), 85, 5);
  return db;
}

void main() {
  testWidgets('Today light zh 320px/1.6x: no overflow, sleep guidance, '
      'readable macro color', (tester) async {
    _small(tester);
    final db = _todayDb();
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(
        TrainingDashboard(
          database: db,
          openSettings: () async {},
          openTraining: () async {},
        ),
        locale: _zh,
        brightness: Brightness.light,
        textScale: 1.6,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ListView), const Offset(0, -350));
    await tester.pump();
    expect(find.textContaining('還剩'), findsOneWidget);
    // Protein % uses the darker light-mode green, not dark-mode lime.
    final pct = tester.widget<Text>(find.text('26%'));
    expect(pct.style?.color, const Color(0xff4d7c0f));
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('點按記錄睡眠'), findsOneWidget);
    // Every filled button keeps a >=48dp touch height.
    for (final b in find.byType(FilledButton).evaluate()) {
      expect(
        tester.getSize(find.byWidget(b.widget)).height,
        greaterThanOrEqualTo(48),
      );
    }
  });

  testWidgets('Today respects disableAnimations: cards fully visible at once', (
    tester,
  ) async {
    _small(tester);
    final db = _todayDb();
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(
        TrainingDashboard(
          database: db,
          openSettings: () async {},
          openTraining: () async {},
        ),
        disableAnimations: true,
      ),
    );
    await tester.pump();
    for (final f in find.byType(FadeTransition).evaluate()) {
      expect((f.widget as FadeTransition).opacity.value, 1);
    }
    expect(find.textContaining('kcal left'), findsOneWidget);
  });

  testWidgets('Progress 320px/1.6x: 44dp choices, e1RM hint on demand, '
      'PR and Analytics copy', (tester) async {
    _small(tester);
    final db = _historyDb();
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(
        ProgressPage(database: db),
        brightness: Brightness.light,
        textScale: 1.6,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('e1RM:'), findsNothing);
    final tab = find.ancestor(
      of: find.text('Analytics'),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(tab.first).height, greaterThanOrEqualTo(48));
    final range = find.ancestor(
      of: find.text('1M'),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(range.first).height, greaterThanOrEqualTo(44));

    await tester.scrollUntilVisible(
      find.text('e1RM'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('e1RM'));
    await tester.pump();
    await tester.tap(find.text('e1RM'));
    await tester.pump();
    expect(find.textContaining('e1RM:'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.drag(find.byType(ListView), const Offset(0, 900));
    await tester.pump();
    await tester.tap(find.text('PRs'));
    await tester.pump();
    expect(find.text('Top PR'), findsOneWidget);
    expect(find.text('85 kg × 5'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.drag(find.byType(ListView), const Offset(0, 900));
    await tester.pump();
    await tester.tap(find.text('Analytics'));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Sets by muscle group'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sets by muscle group'), findsOneWidget);
    expect(find.textContaining('RPE:'), findsNothing);
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('Progress PR empty state guides in zh', (tester) async {
    _small(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(ProgressPage(database: db), locale: _zh, textScale: 1.6),
    );
    await tester.pump();
    await tester.tap(find.text('紀錄最佳'));
    await tester.pump();
    expect(find.textContaining('最重一組會顯示在這裡'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('History meta drops repeated date; detail header summarizes', (
    tester,
  ) async {
    _small(tester);
    final db = _historyDb();
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(WorkoutHistoryPage(database: db), textScale: 1.6),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('This week'), findsOneWidget);
    // Subtitle keeps duration/sets but not the full date again.
    expect(find.textContaining('45 min'), findsWidgets);
    expect(find.textContaining('${DateTime.now().year}'), findsNothing);

    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('1 set'), findsOneWidget);
    expect(find.textContaining('425 kg'), findsOneWidget);
    expect(find.text('Add a note'), findsOneWidget);
    expect(find.text('Bench press'), findsOneWidget);
  });
}
