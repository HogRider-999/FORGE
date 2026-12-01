import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:forge/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('theme preference is persisted when selected', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.tap(find.byType(DropdownButtonFormField<ThemeMode>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').last);
    await tester.pumpAndSettle();
    expect(db.preference('theme'), 'dark');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Traditional Chinese fits a narrow window', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.platformDispatcher.localesTestValue = [
      const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    ];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    final db = ForgeDatabase.open(':memory:');
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.pumpAndSettle();
    expect(find.text('\u5916\u89c0'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
