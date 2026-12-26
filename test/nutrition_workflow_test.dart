import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/data/weekly_plan.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late ForgeDatabase db;
  late WellnessRepository repo;
  final now = DateTime.now();
  setUp(() {
    db = ForgeDatabase.open(':memory:');
    repo = WellnessRepository(db);
  });
  tearDown(() => db.close());
  testWidgets(
    'Traditional Chinese template save, copy and delete retains log',
    (tester) async {
      repo.saveFood(
        FoodEntry(
          id: 'breakfast',
          day: dayKey(now),
          meal: 'Breakfast',
          name: '燕麥',
          kcal: 140,
          protein: 6,
          carbs: 22,
          fat: 3,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh', 'TW'),
          supportedLocales: const [Locale('zh', 'TW')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(body: NutritionPage(database: db)),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        if (find.text(label).evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            find.text(label),
            -170,
            scrollable: find.byType(Scrollable).first,
            maxScrolls: 8,
          );
        }
        final target = find.text(label).last;
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('記錄食物');
      await tap('更多方式…');
      await tap('我存好的餐');
      await tap('儲存這一天的餐點');
      await tap('早餐');
      await tester.enterText(find.byType(TextField).last, '晨間餐');
      await tap('儲存');
      expect(repo.mealTemplates.single.name, '晨間餐');
      await tap('記錄食物');
      await tap('更多方式…');
      await tap('我存好的餐');
      await tap('加入已儲存範本');
      await tap('晨間餐');
      await tap('午餐');
      expect(
        repo.foods(dayKey(now)).map((e) => e.meal),
        containsAll(['Breakfast', 'Lunch']),
      );
      await tap('記錄食物');
      await tap('更多方式…');
      await tap('我存好的餐');
      await tap('刪除範本');
      await tap('晨間餐');
      await tap('刪除');
      expect(repo.mealTemplates, isEmpty);
      expect(repo.foods(dayKey(now)), hasLength(2));
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'Estimate uses each start weight once and rejects minors before apply',
    (tester) async {
      db.setPreference('rhythm_goal', 'bulk');
      repo.saveMetrics(dayKey(now), {'weight': 70.0});
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) =>
                      PlanEditor(repo: repo, day: now, estimate: true),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      Future<void> enter(String key, String value) async {
        final f = find.byKey(ValueKey(key));
        await tester.ensureVisible(f);
        await tester.enterText(f, value);
        await tester.pump();
      }

      await tap('Open');
      await enter('to', '71');
      await tap('Next');
      await enter('weeks', '2');
      await tap('Next');
      await enter('cm', '178');
      await enter('age', '17');
      await tap('Male');
      await tap('Light');
      await enter('delta', '125');
      await tap('Next');
      expect(repo.plans, isEmpty);
      expect(find.textContaining('Check manual targets'), findsOneWidget);
      await enter('age', '32');
      await tap('Next');
      expect(repo.plans, isEmpty);
      await tap('Apply plan');
      final plan = repo.plans.single;
      for (int i = 0; i < 2; i++) {
        final energy = NutritionTargets.estimate(
          kg: 70 + .5 * i,
          cm: 178,
          age: 32,
          male: true,
          activity: 1.375,
          adjustment: 0,
        ).kcal;
        expect(plan.maintenance[i], energy);
        expect(plan.targets[i].kcal, energy + 125);
      }
    },
  );
}
