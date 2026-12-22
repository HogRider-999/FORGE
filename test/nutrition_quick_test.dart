import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Quick log, undo and edit a duplicate without changing history', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    final food = FoodEntry(
      id: 'test',
      day: today,
      meal: 'Breakfast',
      name: 'Oats',
      kcal: 125,
      protein: 6,
      carbs: 22,
      fat: 3,
    );
    repo.saveFood(food);
    repo.saveMealTemplate(
      MealTemplate(id: 'saved', name: 'Oat bowl', foods: [food]),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: NutritionPage(database: db)),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target.last);
      await tester.pumpAndSettle();
      await tester.tap(target.last);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('Quick add'));
    expect(repo.foods(today), hasLength(2));
    await tap(find.text('Undo'));
    expect(repo.foods(today), hasLength(1));
    await tester.drag(find.byType(ListView).first, const Offset(0, 700));
    await tester.pumpAndSettle();
    await tap(find.text('Meal templates'));
    await tap(find.text('Duplicate meal'));
    await tap(
      find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text('Oat bowl'),
      ),
    );
    await tester.enterText(find.byType(TextField).last, 'Double');
    await tap(find.text('Oats'));
    await tester.enterText(find.byType(TextField).last, '2');
    await tap(find.text('Apply'));
    await tap(find.text('Save'));
    expect(repo.mealTemplates.last.foods.single.kcal, 250);
    expect(repo.foods(today).single.kcal, 125);
    expect(repo.mealTemplates.first.foods.single.kcal, 125);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
