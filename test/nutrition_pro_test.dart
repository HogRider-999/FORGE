import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/wellness/application/phase_plan.dart';
import 'package:forge/features/wellness/data/weekly_plan.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _app(
  Widget home, {
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  Locale locale = _zh,
}) => MaterialApp(
  locale: locale,
  supportedLocales: const [Locale('en'), _zh],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  theme: ForgeTheme.make(brightness),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: true,
    ),
    child: child!,
  ),
  home: Scaffold(body: home),
);

void _view(WidgetTester tester, double width, double height) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
}

void main() {
  test('macro palette keeps ≥4.5:1 contrast on both themes', () {
    // Mirrors _macroColor in nutrition_page.dart: deep hues on the
    // light panel, pale tints on the dark panel.
    for (final color in const [
      Color(0xff4d7c0f),
      Color(0xffb45309),
      Color(0xff4053c9),
    ]) {
      expect(_contrast(color, const Color(0xffffffff)), greaterThan(4.5));
    }
    for (final color in const [
      Color(0xffb2ee61),
      Color(0xffe1b56b),
      Color(0xffa8baf9),
    ]) {
      expect(_contrast(color, const Color(0xff151815)), greaterThan(4.5));
    }
  });

  testWidgets('hero first, manual source named, macros read at a glance', (
    tester,
  ) async {
    _view(tester, 390, 1100);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    repo.saveTargets(const NutritionTargets(2400, 160, 260, 80));
    repo.saveFood(
      FoodEntry(
        id: 'a',
        day: today,
        meal: 'Breakfast',
        name: '雞胸肉便當',
        kcal: 600,
        protein: 120,
        carbs: 60,
        fat: 20,
      ),
    );
    await tester.pumpWidget(_app(NutritionPage(database: db)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Today first: hero, then the one log entry, then today's meals.
    final heroY = tester.getTopLeft(find.text('今天已吃')).dy;
    final logY = tester.getTopLeft(find.text('記錄食物')).dy;
    final mealsY = tester.getTopLeft(find.text('今天吃的')).dy;
    expect(heroY, lessThan(logY));
    expect(logY, lessThan(mealsY));

    // Target source is honest: these came from manual settings.
    expect(find.text('手動設定的每日目標'), findsOneWidget);
    // Week summary below repeats the target; hero is the first.
    expect(find.text('/ 2400 kcal'), findsWidgets);
    expect(find.textContaining('1800 kcal 今日剩餘'), findsOneWidget);

    // Eaten/target on one line, remaining grams, percent.
    expect(find.textContaining('120 / 160 g'), findsOneWidget);
    expect(find.text('還差 40 g'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);

    // Meal subtotal ties back to the day; empty meals show a dash,
    // never a fake 0 kcal.
    expect(find.textContaining('600 kcal · 100%'), findsOneWidget);
    expect(find.text('—'), findsWidgets);
    expect(find.text('0 kcal'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('phase plan source names goal and week, plan wins', (
    tester,
  ) async {
    _view(tester, 390, 1100);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    // A manual target exists too; inside the phase the plan target
    // applies, and the hero must say so.
    repo.saveTargets(const NutritionTargets(3000, 200, 300, 100));
    final start = calendarDay(DateTime.now()).subtract(const Duration(days: 7));
    repo.applyPlan(
      WeeklyPlan(
        PhasePlan(
          goal: PhaseGoal.cut,
          start: start,
          weeks: 12,
          initialKg: 80,
          finalKg: 74,
        ),
        List.filled(12, const NutritionTargets(2000, 150, 200, 60)),
      ),
      now: DateTime.now(),
    );
    await tester.pumpWidget(_app(NutritionPage(database: db)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('減脂計畫 · 第 2/12 週'), findsOneWidget);
    expect(find.text('/ 2000 kcal'), findsWidgets);
    expect(find.text('手動設定的每日目標'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('protein past target is reached, carbs past is over', (
    tester,
  ) async {
    _view(tester, 390, 800);
    await tester.pumpWidget(
      _app(
        Padding(
          padding: const EdgeInsets.all(16),
          child: NutritionCard(
            total: const NutritionTargets(2500, 180, 300, 70),
            targets: const NutritionTargets(2400, 160, 260, 80),
            onWizard: () {},
            onManual: () {},
          ),
        ),
        brightness: Brightness.light,
        locale: const Locale('en'),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Goal reached ✓'), findsOneWidget);
    expect(find.text('40 g over'), findsOneWidget);
    expect(find.text('10 g to go'), findsOneWidget);
    expect(find.textContaining('180 / 160 g'), findsOneWidget);
    // Protein bar keeps its macro color (deep lime in light theme);
    // only the over-target carbs bar turns error.
    final bars = tester
        .widgetList<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        )
        .toList();
    expect(bars, hasLength(3));
    expect(bars[0].color, const Color(0xff4d7c0f));
    expect(bars[1].color, ForgeTheme.make(Brightness.light).colorScheme.error);
    expect(bars[2].color, const Color(0xff4053c9));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('no target, no food: honest empty state at 320px 1.6x', (
    tester,
  ) async {
    _view(tester, 320, 1200);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _app(
        NutritionPage(database: db),
        brightness: Brightness.light,
        textScale: 1.6,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('未設定每日目標'), findsOneWidget);
    expect(find.text('記錄食物'), findsOneWidget);
    expect(find.text('尚未設定每日目標'), findsOneWidget);
    expect(find.text('建立營養計畫'), findsOneWidget);
    expect(find.text('0 kcal'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('今天吃的'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('點按新增'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('320px at 1.6x stacks macros as rows with status+percent', (
    tester,
  ) async {
    _view(tester, 320, 1200);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    repo.saveTargets(const NutritionTargets(2400, 160, 260, 80));
    repo.saveFood(
      FoodEntry(
        id: 'a',
        day: today,
        meal: 'Lunch',
        name: '滷肉飯',
        kcal: 700,
        protein: 120,
        carbs: 90,
        fat: 25,
      ),
    );
    await tester.pumpWidget(_app(NutritionPage(database: db), textScale: 1.6));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('還差 40 g · 75%'), findsOneWidget);
    expect(find.textContaining('120 / 160 g'), findsOneWidget);
    expect(find.text('手動設定的每日目標'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
