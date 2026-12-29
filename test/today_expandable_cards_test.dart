import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/training/presentation/training_dashboard.dart';
import 'package:forge/features/wellness/presentation/macro_display.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _harness(
  Widget child, {
  Locale locale = const Locale('en'),
  double textScale = 1,
}) => MaterialApp(
  theme: ForgeTheme.make(Brightness.light),
  darkTheme: ForgeTheme.make(Brightness.dark),
  themeMode: ThemeMode.dark,
  locale: locale,
  supportedLocales: const [Locale('en'), _zh],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  builder: (context, widget) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: widget!,
  ),
  home: Scaffold(body: child),
);

TrainingDashboard _dashboard(ForgeDatabase db) => TrainingDashboard(
  database: db,
  openSettings: () async {},
  openTraining: () async {},
);

void _phone(WidgetTester tester, {double width = 390, double height = 1600}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

String _day(int back) {
  final now = DateTime.now();
  return WellnessRepository.dateKey(
    DateTime(now.year, now.month, now.day - back),
  );
}

ForgeDatabase _seededDb() {
  final db = ForgeDatabase.open(':memory:');
  final wellness = WellnessRepository(db);
  wellness.saveTargets(const NutritionTargets(2400, 160, 260, 80));
  wellness.saveFood(
    FoodEntry(
      id: 'f1',
      day: _day(0),
      meal: 'Breakfast',
      name: 'Oats',
      kcal: 520,
      protein: 42,
      carbs: 62,
      fat: 11,
    ),
  );
  wellness.saveFood(
    FoodEntry(
      id: 'f2',
      day: _day(0),
      meal: 'Lunch',
      name: 'Rice bowl',
      kcal: 700,
      protein: 50,
      carbs: 80,
      fat: 20,
    ),
  );
  wellness.saveMetrics(_day(0), {'weight': 72.4, 'sleep': 7.5});
  wellness.saveMetrics(_day(1), {'weight': 72.8, 'sleep': 7});
  wellness.saveMetrics(_day(2), {'weight': 73});
  ExerciseRepository(db).save(
    const Exercise(
      id: 'bench',
      name: 'Bench Press',
      measurement: ExerciseMeasurement.loadReps,
      equipment: 'Barbell',
      archived: false,
      muscle: 'Chest',
    ),
  );
  final programs = ProgramRepository(db);
  programs.createProgram('p', 'Weekly', ProgramSchedule.weekly);
  programs.createTemplate('push', 'p', 'Push');
  programs.setWeekly('slot', 'p', DateTime.now().weekday, 'push');
  programs.addExercise('te1', 'push', 'bench', 3, minReps: 8, maxReps: 12);
  return db;
}

void main() {
  test('nutrition display preference defaults to bars and round-trips', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    expect(nutritionDisplayOf(db), NutritionDisplay.bars);
    setNutritionDisplay(db, NutritionDisplay.donut);
    expect(db.preference('nutrition_display'), 'donut');
    expect(nutritionDisplayOf(db), NutritionDisplay.donut);
    setNutritionDisplay(db, NutritionDisplay.bars);
    expect(nutritionDisplayOf(db), NutritionDisplay.bars);
  });

  testWidgets('cards start collapsed; title row expands and remembers', (
    tester,
  ) async {
    _phone(tester);
    final db = _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_harness(_dashboard(db)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Main numbers are on the faces, details are not built yet.
    expect(find.textContaining('kcal left'), findsOneWidget);
    expect(find.text('Meals'), findsNothing);
    // Bars mode: the face mini-bars are the only macro display; the
    // detail area must not repeat them. Training face ends at Start:
    // Choose workout / Skip wait in the detail area.
    expect(find.byType(MacroDisplay), findsNothing);
    expect(find.text('Choose workout'), findsNothing);
    expect(find.text('Skip'), findsNothing);
    expect(find.text('Bench Press'), findsNothing);
    expect(db.preference('today_card_nutrition_open'), isNull);

    // Header touch target is at least 44dp tall.
    final header = find.ancestor(
      of: find.text('Nutrition'),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(header.first).height, greaterThanOrEqualTo(44));

    await tester.tap(find.text('Nutrition'));
    await tester.pumpAndSettle();
    expect(find.text('Meals'), findsOneWidget);
    expect(find.text('520 kcal · Protein 42 g'), findsOneWidget);
    expect(find.text('700 kcal · Protein 50 g'), findsOneWidget);
    // Expanded shows other details (meals), not a second copy of the
    // macro bars already on the face.
    expect(find.byType(MacroDisplay), findsNothing);
    expect(db.preference('today_card_nutrition_open'), '1');

    await tester.tap(find.text('Nutrition'));
    await tester.pumpAndSettle();
    expect(find.text('Meals'), findsNothing);
    expect(db.preference('today_card_nutrition_open'), '0');
  });

  testWidgets('donut preference renders ring, legend and meal subtotals', (
    tester,
  ) async {
    _phone(tester);
    final db = _seededDb();
    addTearDown(db.close);
    setNutritionDisplay(db, NutritionDisplay.donut);
    await tester.pumpWidget(_harness(_dashboard(db)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Donut selected: the ring is on the collapsed face and the bar
    // version is gone (no duplicated macro display).
    expect(
      find.descendant(
        of: find.byType(MacroDisplay),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
    expect(find.text('92 / 160 g'), findsNothing);
    // Protein 92 g of 1215 macro kcal is a 30% share; ring centre is
    // progress toward the kcal target (1220/2400), not a repeat of
    // the kcal total printed above it.
    expect(find.text('92 g · 30%'), findsOneWidget);
    expect(find.text('51%'), findsOneWidget);
    expect(find.text('Meals'), findsNothing);
    // Expanding adds meal subtotals only; still one macro display.
    await tester.tap(find.text('Nutrition'));
    await tester.pumpAndSettle();
    expect(find.byType(MacroDisplay), findsOneWidget);
    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
  });

  testWidgets('weight, training and sleep details expand with real data', (
    tester,
  ) async {
    _phone(tester);
    final db = _seededDb();
    addTearDown(db.close);
    await tester.pumpWidget(_harness(_dashboard(db)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Body weight'));
    await tester.pumpAndSettle();
    // Face value plus today's row in the 7-day list.
    expect(find.text('72.4 kg'), findsNWidgets(2));
    expect(find.text('73 kg'), findsOneWidget);
    expect(db.preference('today_card_weight_open'), '1');

    await tester.tap(find.text('Training'));
    await tester.pumpAndSettle();
    expect(find.text('Bench Press'), findsOneWidget);
    expect(find.text('3 sets · 8–12 reps'), findsOneWidget);
    // Below-the-Start-button actions live in the detail area.
    expect(find.text('Choose workout'), findsOneWidget);

    await tester.tap(find.text('Sleep'));
    await tester.pumpAndSettle();
    expect(
      find.text('Average 7 h 15 min over 2 logged nights'),
      findsOneWidget,
    );
    expect(find.text('7 h 30 min'), findsNWidgets(2));

    // Rebuilding from scratch restores the remembered open state.
    await tester.pumpWidget(_harness(_dashboard(db)));
    await tester.pumpAndSettle();
    expect(find.text('Bench Press'), findsOneWidget);
    expect(
      find.text('Average 7 h 15 min over 2 logged nights'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('MacroDisplay: no target shows grams only, empty donut honest', (
    tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(
      _harness(
        const Padding(
          padding: EdgeInsets.all(16),
          child: MacroDisplay(
            total: NutritionTargets(520, 42, 62, 11),
            target: null,
            display: NutritionDisplay.bars,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('42 g'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);

    await tester.pumpWidget(
      _harness(
        const Padding(
          padding: EdgeInsets.all(16),
          child: MacroDisplay(
            total: NutritionTargets(0, 0, 0, 0),
            target: NutritionTargets(2400, 160, 260, 80),
            display: NutritionDisplay.donut,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('No food logged yet'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('all cards open, donut, zh 320px/1.6x: no overflow', (
    tester,
  ) async {
    _phone(tester, width: 320, height: 900);
    final db = _seededDb();
    addTearDown(db.close);
    setNutritionDisplay(db, NutritionDisplay.donut);
    for (final id in ['weight', 'training', 'nutrition', 'sleep']) {
      db.setPreference('today_card_${id}_open', '1');
    }
    await tester.pumpWidget(
      _harness(_dashboard(db), locale: _zh, textScale: 1.6),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.textContaining('已記錄 2 晚平均'), findsOneWidget);
  });
}
