import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/training/presentation/training_dashboard.dart';
import 'package:forge/features/wellness/application/weight_trend.dart';
import 'package:forge/features/wellness/presentation/nutrition_week_summary.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _harness(Widget child) => MaterialApp(
  theme: ForgeTheme.make(Brightness.light),
  darkTheme: ForgeTheme.make(Brightness.dark),
  themeMode: ThemeMode.dark,
  locale: _zh,
  supportedLocales: const [Locale('en'), _zh],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: const TextScaler.linear(1.6)),
    child: child!,
  ),
  home: Scaffold(body: child),
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

DateTime _ago(int days) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - days);
}

void main() {
  group('computeWeightTrend', () {
    test('averages logged days only, missing days are never 0', () {
      final trend = computeWeightTrend([
        81, null, 80, null, null, null, null, // prior 7: avg 80.5
        null, 79.5, null, 79, null, null, 80, // recent 7: avg 79.5
      ]);
      expect(trend.priorAverage, 80.5);
      expect(trend.priorCount, 2);
      expect(trend.recentAverage, 79.5);
      expect(trend.recentCount, 3);
      expect(trend.change, -1.0);
    });

    test('one weigh-in is not dressed up as an average', () {
      final trend = computeWeightTrend([...List<double?>.filled(13, null), 80]);
      expect(trend.recentAverage, isNull);
      expect(trend.recentCount, 1);
      expect(trend.change, isNull);
    });

    test('no prior week: average stands alone, no invented change', () {
      final trend = computeWeightTrend([
        ...List<double?>.filled(7, null),
        80,
        80,
        null,
        null,
        null,
        null,
        null,
      ]);
      expect(trend.recentAverage, 80);
      expect(trend.priorAverage, isNull);
      expect(trend.change, isNull);
    });
  });

  group('computeNutritionWeek calories on target', () {
    NutritionWeekDay day(double? kcal, [double? targetKcal]) => (
      day: DateTime(2026, 12, 28),
      total: kcal == null ? null : NutritionTargets(kcal, 100, 200, 60),
      target: targetKcal == null
          ? null
          : NutritionTargets(targetKcal, 160, 260, 80),
    );

    test('±10% band is inclusive; empty and targetless days excluded', () {
      final data = computeNutritionWeek([
        day(2160, 2400), // exactly -10%: on target
        day(2640, 2400), // exactly +10%: on target
        day(2641, 2400), // just over: miss
        day(2000, 2400), // well under: miss
        day(null, 2400), // not logged: neither
        day(2400), // no target: neither
        day(2400, 0), // zero target: not eligible
      ]);
      expect(data.kcalOnTargetDays, 2);
      expect(data.kcalEligibleDays, 4);
    });
  });

  testWidgets('Today weight card shows the 7-day average trend, 320/1.6 zh', (
    tester,
  ) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    // Prior 7 days avg 80.5, recent 7 days avg 79.5 (today included).
    for (final (back, kg) in [
      (13, 81.0),
      (11, 80.0),
      (2, 79.5),
      (1, 79.0),
      (0, 80.0),
    ]) {
      repo.saveMetrics(WellnessRepository.dateKey(_ago(back)), {'weight': kg});
    }
    await tester.pumpWidget(
      _harness(
        TrainingDashboard(
          database: db,
          openSettings: () async {},
          openTraining: () async {},
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('近 7 天平均 79.5 kg · 較前 7 天 −1.0 kg'), findsOneWidget);
  });

  testWidgets('week summary shows calories-close-to-target days, 320/1.6 zh', (
    tester,
  ) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    repo.saveTargets(const NutritionTargets(2400, 160, 260, 80));
    for (final (back, kcal) in [(0, 2300.0), (1, 2900.0)]) {
      repo.saveFood(
        FoodEntry(
          id: 'f$back',
          day: WellnessRepository.dateKey(_ago(back)),
          meal: 'Lunch',
          name: 'Meal',
          kcal: kcal,
          protein: 150,
          carbs: 200,
          fat: 60,
        ),
      );
    }
    await tester.pumpWidget(
      _harness(
        ListView(
          children: [NutritionWeekSummary(repo: repo, endDay: _ago(0))],
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('熱量接近目標（±10% 內）1/2 天（有紀錄且有目標）'), findsOneWidget);
  });
}
