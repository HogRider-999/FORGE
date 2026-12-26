import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pump(WidgetTester tester, ForgeDatabase db) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: NutritionPage(database: db)),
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

void main() {
  testWidgets('One Log food button, four plain choices, advanced tucked away', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await _pump(tester, db);

    // The page itself offers one obvious way in, no jargon entries.
    expect(find.text('Log food'), findsOneWidget);
    expect(find.text('Label OCR'), findsNothing);
    expect(find.text('Smart input'), findsNothing);
    expect(find.text('Meal templates'), findsNothing);

    await _tap(tester, find.text('Log food'));
    for (final label in [
      'Scan the barcode',
      'Search by name',
      'Ate it before',
      'Type it myself',
      'More ways…',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // Advanced paths are not on the first screen.
    expect(find.text('Copy yesterday'), findsNothing);
    expect(find.text('Saved meals'), findsNothing);

    await _tap(tester, find.text('More ways…'));
    expect(find.text('Copy yesterday'), findsOneWidget);
    expect(find.text('Saved meals'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Type it myself needs only a name and calories', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    final today = WellnessRepository.dateKey(DateTime.now());
    await _pump(tester, db);

    await _tap(tester, find.text('Log food'));
    await _tap(tester, find.text('Type it myself'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'What did you eat?'),
      'Beef noodles',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Calories (kcal)'),
      '650',
    );
    await _tap(tester, find.text('Log it'));

    final entry = repo.foods(today).single;
    expect(entry.name, 'Beef noodles');
    expect(entry.kcal, 650);
    expect(entry.protein, 0);
    // Clear feedback with Undo and a way to keep going.
    expect(find.textContaining('Logged ·'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Log food sheet fits 320px at 1.6x text', (tester) async {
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
        home: Scaffold(body: NutritionPage(database: db)),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Log food'));
    expect(tester.takeException(), isNull);
    expect(find.text('Scan the barcode'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
