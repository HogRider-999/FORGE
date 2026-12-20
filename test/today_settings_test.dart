import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:forge/main.dart' show ForgeApp;
import 'package:material_ui/material_ui.dart';

void main() {
  for (final zh in [false, true]) {
    testWidgets('Today opens settings in one tap and returns (zh: $zh)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      LocalAccount(
        db,
      ).complete({...LocalAccount.defaults, 'plan': LocalAccount.free}, zh: zh);
      db.setPreference('dashboard_widget_layout_v1', '["calendar"]');
      await tester.pumpWidget(ForgeApp(database: db));
      await tester.pumpAndSettle();

      final today = find.text(zh ? '今天' : 'Today');
      expect(today, findsOneWidget);
      await tester.tap(find.byTooltip(zh ? '設定' : 'Settings'));
      await tester.pumpAndSettle();
      expect(find.text(zh ? '個人資料與計畫' : 'Profile and plan'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(today, findsOneWidget);
      expect(db.preference('dashboard_widget_layout_v1'), '["calendar"]');
    });
  }
}
