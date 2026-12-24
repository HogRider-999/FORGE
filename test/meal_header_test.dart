import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Meal header has no press rectangle or tinted band, expanded or not',
    (tester) async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final repo = WellnessRepository(db);
      repo.saveFood(
        FoodEntry(
          id: 'breakfast',
          day: WellnessRepository.dateKey(DateTime.now()),
          meal: 'Breakfast',
          name: 'Oats',
          kcal: 140,
          protein: 6,
          carbs: 22,
          fat: 3,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ForgeTheme.make(Brightness.dark),
          home: Scaffold(body: NutritionPage(database: db)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Breakfast'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      void expectNoArtifact() {
        final inkWell = tester.widget<InkWell>(
          find.ancestor(
            of: find.text('Breakfast'),
            matching: find.byType(InkWell),
          ),
        );
        expect(inkWell.splashColor, Colors.transparent);
        expect(inkWell.highlightColor, Colors.transparent);
        expect(inkWell.hoverColor, Colors.transparent);
        expect(inkWell.focusColor, Colors.transparent);
        final material = tester.widget<Material>(
          find
              .ancestor(
                of: find.text('Breakfast'),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(material.color, Colors.transparent);
      }

      expectNoArtifact();
      // Expand: chevron/AnimatedSize still work, still no rectangle.
      await tester.tap(find.text('Breakfast'));
      await tester.pumpAndSettle();
      expect(find.text('Oats'), findsWidgets);
      expectNoArtifact();
      // Collapse again.
      await tester.tap(find.text('Breakfast'));
      await tester.pumpAndSettle();
      expectNoArtifact();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  test('Expansion headers never paint a tinted band', () {
    for (final brightness in Brightness.values) {
      final theme = ForgeTheme.make(brightness);
      expect(theme.expansionTileTheme.backgroundColor, Colors.transparent);
      expect(
        theme.expansionTileTheme.collapsedBackgroundColor,
        Colors.transparent,
      );
    }
  });

  test('Press feedback is flash-free app-wide in both brightnesses', () {
    for (final brightness in Brightness.values) {
      final theme = ForgeTheme.make(brightness);
      expect(theme.splashFactory, NoSplash.splashFactory);
      expect(theme.splashColor, Colors.transparent);
      expect(theme.highlightColor, Colors.transparent);
      expect(theme.hoverColor, Colors.transparent);
      expect(theme.focusColor, Colors.transparent);
      expect(theme.listTileTheme.tileColor, Colors.transparent);
      expect(theme.listTileTheme.selectedTileColor, Colors.transparent);
      for (final style in [
        theme.filledButtonTheme.style,
        theme.outlinedButtonTheme.style,
        theme.textButtonTheme.style,
        theme.iconButtonTheme.style,
        theme.segmentedButtonTheme.style,
      ]) {
        expect(
          style?.overlayColor?.resolve({WidgetState.pressed}),
          Colors.transparent,
        );
      }
      expect(theme.sliderTheme.overlayColor, Colors.transparent);
    }
  });
}
