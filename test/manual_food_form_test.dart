import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/foods/catalog.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, ForgeDatabase db) async {
  final catalogDb = sqlite3.openInMemory();
  addTearDown(catalogDb.close);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: NutritionPage(
          database: db,
          catalogLoader: (owner) async => FoodCatalog.attach(owner, catalogDb),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target.last);
  await tester.pumpAndSettle();
  await tester.tap(target.last);
  await tester.pumpAndSettle();
}

Future<void> _openCreateFood(WidgetTester tester) async {
  await _tap(tester, find.text('Log food'));
  await _tap(tester, find.text('Search by name'));
  await _tap(tester, find.text('Create food'));
}

void main() {
  testWidgets('Create food: plain labels, extras collapsed, name+kcal enough', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await _pump(tester, db);
    await _openCreateFood(tester);

    // Plain-language labels, never variable names.
    expect(find.text('Add a food'), findsOneWidget);
    expect(find.text('Food name'), findsOneWidget);
    expect(find.text('Calories (kcal)'), findsOneWidget);
    expect(find.text('Protein (g)'), findsOneWidget);
    expect(find.text('saturatedFat (g)'), findsNothing);
    expect(find.text('sodiumMg (mg)'), findsNothing);
    // Optional nutrients start tucked away.
    expect(find.text('More nutrients (optional)'), findsOneWidget);
    expect(find.text('Fiber (g)'), findsNothing);
    expect(find.text('Sodium (mg)'), findsNothing);
    // Serving defaults to 100 g with quick chips.
    expect(find.text('One serving is how many grams?'), findsOneWidget);
    expect(find.text('1 bowl · 300 g'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Food name'),
      'White rice',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Calories (kcal)'),
      '130',
    );
    await tester.pumpAndSettle();
    // Live preview shows both bases.
    expect(find.textContaining('130 kcal / 100 g'), findsOneWidget);

    // Macros left blank still saves.
    await _tap(tester, find.text('Save food'));
    // Back on the search sheet with the new food listed.
    expect(find.text('White rice'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Save stays visible above the keyboard', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _pump(tester, db);
    await _openCreateFood(tester);

    // Simulate the keyboard taking the bottom 320px.
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    final save = find.text('Save food');
    expect(save, findsOneWidget);
    final rect = tester.getRect(save);
    expect(rect.bottom, lessThanOrEqualTo(844 - 320));
    expect(tester.takeException(), isNull);
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Create food fits 320px at 1.6x text', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.6)),
          child: child!,
        ),
        home: Scaffold(
          body: NutritionPage(
            database: db,
            catalogLoader: (owner) async =>
                FoodCatalog.attach(owner, sqlite3.openInMemory()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _openCreateFood(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Save food'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
