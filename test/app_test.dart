import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:forge/main.dart';
import 'package:forge/core/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('theme foreground and primary colors have readable contrast', () {
    for (final brightness in Brightness.values) {
      final scheme = ForgeTheme.make(brightness).colorScheme;
      double contrast(Color a, Color b) {
        final l1 = a.computeLuminance();
        final l2 = b.computeLuminance();
        return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) /
            (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
      }

      expect(
        contrast(scheme.onSurface, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(scheme.primary, scheme.surface),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  testWidgets('newer database error tells the user to update', (tester) async {
    await tester.pumpWidget(const StartupError(newerDatabase: true));
    expect(find.textContaining('newer version of FORGE'), findsOneWidget);
  });

  testWidgets('theme preference is persisted when selected', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.tap(find.byIcon(Icons.palette_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<ThemeMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();
    expect(db.preference('theme'), 'dark');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('appearance is usable in an expanded window', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = ForgeDatabase.open(':memory:');
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.tap(find.byIcon(Icons.palette_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Traditional Chinese fits a narrow window', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    tester.binding.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(
      tester.binding.platformDispatcher.clearTextScaleFactorTestValue,
    );
    tester.binding.platformDispatcher.localesTestValue = [
      const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    ];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    final db = ForgeDatabase.open(':memory:');
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.palette_outlined));
    await tester.pumpAndSettle();
    expect(find.text('\u5916\u89c0'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
