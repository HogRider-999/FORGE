import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';

void main() {
  test('Meal templates copy snapshots and survive backup restore', () async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    const food = FoodEntry(
      id: 'food',
      day: '2026-12-19',
      meal: 'Breakfast',
      name: 'Oats',
      kcal: 200,
      protein: 7,
      carbs: 35,
      fat: 4,
    );
    repo.saveFood(food);
    repo.saveMealTemplate(
      const MealTemplate(id: 'template', name: 'Breakfast', foods: [food]),
    );
    repo.deleteFood(food.id);
    final template = repo.mealTemplates.single;
    repo.applyMealTemplate(template, '2026-12-20', 'Lunch');
    expect(repo.foods('2026-12-20').single.name, 'Oats');
    expect(repo.foods('2026-12-20').single.meal, 'Lunch');
    expect(repo.foods('2026-12-20').single.id, isNot(food.id));
    final archive = BackupExporter(db).export(createdAt: DateTime.utc(2026));
    final payload = const BackupValidator().validate(archive);
    expect(payload, isNotNull);
    final restored = ForgeDatabase.open(':memory:');
    addTearDown(restored.close);
    final directory = await Directory.systemTemp.createTemp(
      'forge-template-test-',
    );
    addTearDown(() => directory.delete(recursive: true));
    await BackupRestorer(restored).replace(
      archive,
      confirmed: true,
      safetyDirectory: directory,
      now: DateTime.utc(2026),
    );
    expect(
      WellnessRepository(restored).mealTemplates.single.foods.single.name,
      'Oats',
    );
    repo.deleteMealTemplate('template');
    expect(repo.mealTemplates, isEmpty);
    expect(repo.foods('2026-12-20'), hasLength(1));
  });
}
