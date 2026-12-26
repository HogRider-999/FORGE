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
      expect(store.load()?.days, hasLength(7));

      // Edit: remove one item, shrink another; reload sees the edit.
      final monday = week.dayFor(1);
      final edited = MealPlanDay(
        weekday: 1,
        items: [monday.items.first.scaled(0.5), ...monday.items.skip(2)],
      );
      store.save(week.replaceDay(edited));
      final reloaded = store.load()!.dayFor(1);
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
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
        ),
        supportedLocales: const [
          Locale('en'),
          Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
        ],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: ListView(children: [MealPlanSection(database: db)]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('產生一週菜單'), findsOneWidget);
    await tester.tap(find.text('產生一週菜單'));
    await tester.pumpAndSettle();
    expect(find.textContaining('估算'), findsWidgets);
    final today = WellnessRepository.dateKey(DateTime.now());
    expect(WellnessRepository(db).foods(today), isEmpty);
    await tester.scrollUntilVisible(
      find.text('把這天加入今天'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('把這天加入今天'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('把這天加入今天'));
    await tester.pumpAndSettle();
    expect(find.text('加入今天？'), findsOneWidget);
    await tester.tap(find.text('加入'));
    await tester.pumpAndSettle();
    expect(WellnessRepository(db).foods(today), isNotEmpty);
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
}
