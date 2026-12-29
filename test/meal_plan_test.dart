import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/meal_plan/meal_plan_section.dart';
import 'package:forge/features/wellness/foods/food_search.dart';
import 'package:forge/features/wellness/meal_plan/meal_plan.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pumpSection(
  WidgetTester tester,
  ForgeDatabase db, {
  Locale locale = const Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: 'Hant',
  ),
  Brightness brightness = Brightness.dark,
  double width = 390,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: const [
        Locale('en'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(brightness: brightness),
      home: Scaffold(
        body: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: ListView(children: [MealPlanSection(database: db)]),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('week frame lands near targets across typical ranges', () {
    for (final targets in [
      const NutritionTargets(1800, 140, 180, 55),
      const NutritionTargets(2400, 160, 270, 73),
      const NutritionTargets(3000, 180, 360, 90),
    ]) {
      final week = const MealPlanGenerator().generate(targets: targets);
      expect(week.days, hasLength(7));
      for (final day in week.days) {
        expect(
          day.totals.kcal,
          inInclusiveRange(targets.kcal * 0.85, targets.kcal * 1.15),
          reason: 'weekday ${day.weekday} at ${targets.kcal}',
        );
        expect(day.totals.protein, greaterThan(targets.protein * 0.7));
        expect(day.items.every((i) => i.estimated), isTrue);
      }
      // Rotation: not the same menu every day.
      final menus = week.days
          .map((d) => d.items.map((i) => i.name).join(','))
          .toSet();
      expect(menus.length, greaterThan(3));
    }
  });

  test('frequent and library foods rotate into the snack slot', () {
    final week = const MealPlanGenerator().generate(
      targets: const NutritionTargets(2400, 160, 270, 73),
      frequent: const [
        FoodEntry(
          id: 'f',
          day: '2026-12-20',
          meal: 'Snack',
          name: '無糖豆漿 400ml',
          kcal: 140,
          protein: 14,
          carbs: 8,
          fat: 6,
        ),
      ],
      library: const [
        ForgeFood(
          id: 'tw1',
          name: '茶葉蛋',
          source: FoodSource.taiwanFda,
          kcal100g: 140,
          protein100g: 13,
          carbs100g: 2,
          fat100g: 9,
        ),
      ],
    );
    final snacks = [
      for (final day in week.days)
        day.items.singleWhere((i) => i.meal == 'Snack').name,
    ];
    expect(snacks, contains('無糖豆漿 400ml'));
    expect(snacks, contains('茶葉蛋'));
  });

  test(
    'store generates from phase targets, edits persist, apply adds only',
    () {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final store = MealPlanStore(db);
      // No targets yet: honest null, no invented plan.
      expect(store.generateForToday(now: DateTime(2026, 12, 21)), isNull);
      WellnessRepository(db)
          .saveTargets(const NutritionTargets(2400, 160, 270, 73));
      WellnessRepository(db).saveFood(
        const FoodEntry(
          id: 'keep',
          day: '2026-12-21',
          meal: 'Breakfast',
          name: '既有紀錄',
          kcal: 300,
          protein: 20,
          carbs: 30,
          fat: 10,
        ),
      );
      final week = store.generateForToday(now: DateTime(2026, 12, 21))!;
      expect(store.load(now: DateTime(2026, 12, 21))?.days, hasLength(7));

      // Edit: remove one item, shrink another; reload sees the edit.
      final monday = week.dayFor(1);
      final edited = MealPlanDay(
        weekday: 1,
        items: [monday.items.first.scaled(0.5), ...monday.items.skip(2)],
      );
      store.save(week.replaceDay(edited));
      final reloaded = store.load(now: DateTime(2026, 12, 21))!.dayFor(1);
      expect(reloaded.items, hasLength(monday.items.length - 1));
      expect(
        reloaded.items.first.kcal,
        closeTo(monday.items.first.kcal / 2, 0.01),
      );

      final added = store.applyItems(reloaded.items, '2026-12-21');
      final foods = WellnessRepository(db).foods('2026-12-21');
      expect(added, reloaded.items.length);
      expect(foods, hasLength(1 + added));
      expect(foods.map((f) => f.name), contains('既有紀錄'));
    },
  );

  testWidgets('meal plan section: generate, add a day to today (zh)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    WellnessRepository(db)
        .saveTargets(const NutritionTargets(2400, 160, 270, 73));
    final today = WellnessRepository.dateKey(DateTime.now());
    WellnessRepository(db).saveFood(
      FoodEntry(
        id: 'existing',
        day: today,
        meal: 'Breakfast',
        name: '既有紀錄',
        kcal: 300,
        protein: 20,
        carbs: 30,
        fat: 10,
      ),
    );
    await _pumpSection(tester, db);
    expect(find.text('這週還沒有菜單'), findsOneWidget);
    expect(find.text('產生一週菜單'), findsOneWidget);
    await tester.tap(find.text('產生一週菜單'));
    await tester.pumpAndSettle();
    expect(find.textContaining('估算'), findsWidgets);
    // Week overview: 7 tappable days, today marked in semantics.
    expect(find.text('每日熱量 vs 目標'), findsOneWidget);
    expect(find.text('目標 2400 kcal'), findsOneWidget);
    for (var d = 1; d <= 7; d++) {
      expect(find.byKey(ValueKey('meal-plan-day-$d')), findsOneWidget);
    }
    expect(find.bySemanticsLabel(RegExp('今天')), findsWidgets);
    expect(WellnessRepository(db).foods(today), hasLength(1));
    await tester.scrollUntilVisible(
      find.textContaining('加入今天 ·'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.textContaining('加入今天 ·'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('加入今天 ·'));
    await tester.pumpAndSettle();
    // Confirmation states the day total and the existing record count.
    expect(find.textContaining('加入今天'), findsWidgets);
    expect(find.textContaining('kcal · 蛋白質'), findsOneWidget);
    expect(find.textContaining('已有 1 項紀錄'), findsOneWidget);
    expect(find.textContaining('不會刪除任何紀錄'), findsOneWidget);
    await tester.tap(find.textContaining(RegExp(r'^加入 \d+ 項$')));
    await tester.pumpAndSettle();
    final foods = WellnessRepository(db).foods(today);
    expect(foods.length, greaterThan(1));
    expect(foods.map((f) => f.name), contains('既有紀錄'));
  });

  test('every week saves independently; copy last week; swap options', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    WellnessRepository(db)
        .saveTargets(const NutritionTargets(2400, 160, 270, 73));
    final store = MealPlanStore(db);
    final monday = mealPlanMonday(DateTime(2026, 12, 21));
    final next = monday.add(const Duration(days: 7));

    final week1 = store.generateForWeek(monday)!;
    expect(week1.weekStart, '2026-12-21');
    expect(store.loadWeek(next), isNull);

    // Adjust week 1 only; next week stays empty until generated/copied.
    final trimmed = week1.replaceDay(
      MealPlanDay(weekday: 1, items: week1.dayFor(1).items.sublist(1)),
    );
    store.saveWeek(trimmed);
    expect(
      store.loadWeek(monday)!.dayFor(1).items.length,
      week1.dayFor(1).items.length - 1,
    );

    final copied = store.copyWeek(monday, next)!;
    expect(copied.weekStart, '2026-12-28');
    expect(
      store.loadWeek(next)!.dayFor(1).items.length,
      trimmed.dayFor(1).items.length,
    );
    // Editing the copy does not touch week 1.
    store.saveWeek(copied.replaceDay(const MealPlanDay(weekday: 1, items: [])));
    expect(store.loadWeek(monday)!.dayFor(1).items, isNotEmpty);

    // Generating next week rotates staples vs this week.
    final week2 = store.generateForWeek(next)!;
    expect(
      week2.dayFor(1).items.map((i) => i.name).join(),
      isNot(week1.dayFor(1).items.map((i) => i.name).join()),
    );

    // Swap options: same meal, roughly same kcal, different food.
    final item = week1.dayFor(1).items.first;
    final options = mealSwapOptions(item);
    expect(options, isNotEmpty);
    expect(
      options.every((o) => o.meal == item.meal && o.name != item.name),
      isTrue,
    );
    expect((options.first.kcal - item.kcal).abs(), lessThan(item.kcal * 0.35));
  });

  testWidgets('overview tap switches day; next week and back (zh)', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    WellnessRepository(db)
        .saveTargets(const NutritionTargets(2400, 160, 270, 73));
    MealPlanStore(db).generateForWeek(mealPlanMonday(DateTime.now()), zh: true);
    await _pumpSection(tester, db);
    expect(find.textContaining('本週 ·'), findsOneWidget);
    expect(find.text('回到本週'), findsNothing);
    // Tap Monday in the overview: day header follows.
    await tester.tap(find.byKey(const ValueKey('meal-plan-day-1')));
    await tester.pumpAndSettle();
    final monday = mealPlanMonday(DateTime.now());
    expect(
      find.textContaining('${monday.month}/${monday.day}（週一）'),
      findsWidgets,
    );
    // Meal groups carry subtotals.
    expect(find.textContaining('kcal · P '), findsWidgets);
    // Next week: labelled, empty, with a way back.
    await tester.tap(find.byTooltip('下一週'));
    await tester.pumpAndSettle();
    expect(find.textContaining('下週 ·'), findsOneWidget);
    expect(find.text('這週還沒有菜單'), findsOneWidget);
    await tester.tap(find.text('回到本週'));
    await tester.pumpAndSettle();
    expect(find.textContaining('本週 ·'), findsOneWidget);
    expect(find.text('回到本週'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('portion, swap entry and remove via overflow menu (zh)', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    WellnessRepository(db)
        .saveTargets(const NutritionTargets(2400, 160, 270, 73));
    final store = MealPlanStore(db);
    store.generateForWeek(mealPlanMonday(DateTime.now()), zh: true);
    await _pumpSection(tester, db);
    final weekday = DateTime.now().weekday;
    final before = store.load()!.dayFor(weekday);
    await tester.scrollUntilVisible(
      find.byTooltip('份量增加').first,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byTooltip('份量增加').first);
    await tester.pumpAndSettle();
    expect(
      store.load()!.dayFor(weekday).totals.kcal,
      greaterThan(before.totals.kcal),
    );
    // Swap is one tap and opens the alternatives sheet.
    await tester.tap(find.text('換').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('份量約同熱量'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    // Remove lives in the overflow menu, not a fourth crowded icon.
    final countBefore = store.load()!.dayFor(weekday).items.length;
    await tester.tap(find.byTooltip('更多操作').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('移除這項'));
    await tester.pumpAndSettle();
    expect(store.load()!.dayFor(weekday).items.length, countBefore - 1);
  });

  testWidgets('regenerate replaces directly, Undo restores adjustments (zh)', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    WellnessRepository(db)
        .saveTargets(const NutritionTargets(2400, 160, 270, 73));
    final store = MealPlanStore(db);
    final week = store.generateForWeek(
      mealPlanMonday(DateTime.now()),
      zh: true,
    )!;
    // A user adjustment the new plan will replace.
    store.saveWeek(week.replaceDay(const MealPlanDay(weekday: 1, items: [])));
    await _pumpSection(tester, db);
    await tester.scrollUntilVisible(
      find.text('重新產生'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('重新產生'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重新產生'));
    await tester.pumpAndSettle();
    // No confirmation dialog: the new plan is already in place.
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.load()!.dayFor(1).items, isNotEmpty);
    expect(find.text('新菜單已取代這週。'), findsOneWidget);
    // Undo brings the adjusted week back exactly.
    await tester.tap(find.text('復原'));
    await tester.pumpAndSettle();
    expect(store.load()!.dayFor(1).items, isEmpty);
  });

  testWidgets('copy last week replaces directly, Undo restores (zh)', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    WellnessRepository(db)
        .saveTargets(const NutritionTargets(2400, 160, 270, 73));
    final store = MealPlanStore(db);
    final monday = mealPlanMonday(DateTime.now());
    store.generateForWeek(monday.subtract(const Duration(days: 7)), zh: true);
    final week = store.generateForWeek(monday, zh: true)!;
    store.saveWeek(week.replaceDay(const MealPlanDay(weekday: 1, items: [])));
    await _pumpSection(tester, db);
    await tester.scrollUntilVisible(
      find.text('複製上週'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('複製上週'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('複製上週'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.load()!.dayFor(1).items, isNotEmpty);
    expect(find.text('上週菜單已取代這週。'), findsOneWidget);
    await tester.tap(find.text('復原'));
    await tester.pumpAndSettle();
    expect(store.load()!.dayFor(1).items, isEmpty);
  });

  testWidgets('no targets: honest empty state, generate disabled (en)', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await _pumpSection(tester, db, locale: const Locale('en'));
    expect(find.text('No plan for this week yet'), findsOneWidget);
    expect(
      find.textContaining('Set daily kcal and protein targets'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Generate week'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('320px, 1.6x text, light and dark: no overflow', (tester) async {
    for (final brightness in Brightness.values) {
      for (final locale in [
        const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        const Locale('en'),
      ]) {
        final db = ForgeDatabase.open(':memory:');
        WellnessRepository(db)
            .saveTargets(const NutritionTargets(2400, 160, 270, 73));
        MealPlanStore(db).generateForWeek(
          mealPlanMonday(DateTime.now()),
          zh: locale.languageCode == 'zh',
        );
        await _pumpSection(
          tester,
          db,
          locale: locale,
          brightness: brightness,
          width: 320,
          textScale: 1.6,
        );
        // Scroll the whole panel through the viewport.
        for (var i = 0; i < 6; i++) {
          await tester.drag(find.byType(ListView), const Offset(0, -500));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        db.close();
      }
    }
  });
}
