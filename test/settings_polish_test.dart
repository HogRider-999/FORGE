import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/empty_state.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:forge/main.dart' show ForgeApp;
import 'package:material_ui/material_ui.dart';

Future<void> openSettings(WidgetTester tester, {required bool zh}) async {
  tester.view.physicalSize = const Size(320, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final db = ForgeDatabase.open(':memory:');
  addTearDown(db.close);
  LocalAccount(db)
      .complete({...LocalAccount.defaults, 'plan': LocalAccount.free}, zh: zh);
  db.setPreference('dashboard_widget_layout_v1', '["calendar"]');
  await tester.pumpWidget(ForgeApp(database: db));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip(zh ? '設定' : 'Settings'));
  await tester.pumpAndSettle();
}

/// Text widgets only — find.text also matches the search field's input.
Finder label(String text) =>
    find.byWidgetPredicate((w) => w is Text && w.data == text);

void main() {
  testWidgets('settings search finds a subpage setting and opens it (zh)', (
    tester,
  ) async {
    await openSettings(tester, zh: true);
    await tester.tap(find.textContaining('搜尋設定'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '字體');
    await tester.pumpAndSettle();
    // Both the font and the text-size rows live inside Appearance.
    expect(label('字體'), findsOneWidget);
    expect(find.text('字體大小'), findsOneWidget);
    await tester.tap(label('字體'));
    await tester.pumpAndSettle();
    expect(find.text('外觀'), findsWidgets);
    await tester.scrollUntilVisible(
      find.text('字體大小'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('字體大小'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings search finds the glass navigation bar (zh)', (
    tester,
  ) async {
    await openSettings(tester, zh: true);
    await tester.tap(find.textContaining('搜尋設定'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '導覽');
    await tester.pumpAndSettle();
    expect(label('玻璃導覽列'), findsOneWidget);
    await tester.tap(label('玻璃導覽列'));
    await tester.pumpAndSettle();
    expect(find.text('外觀'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings search jumps to an on-page toggle (zh)', (
    tester,
  ) async {
    await openSettings(tester, zh: true);
    await tester.tap(find.textContaining('搜尋設定'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '震動');
    await tester.pumpAndSettle();
    expect(find.text('觸覺回饋'), findsOneWidget);
    await tester.tap(find.text('觸覺回饋'));
    await tester.pumpAndSettle();
    // Back on the full list, scrolled to the training toggles.
    expect(find.text('觸覺回饋'), findsOneWidget);
    expect(find.text('自動開始休息計時'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings search with no match offers a clear action (en)', (
    tester,
  ) async {
    await openSettings(tester, zh: false);
    await tester.tap(find.textContaining('Search settings'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.textContaining('No settings match'), findsOneWidget);
    await tester.tap(find.text('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Profile and plan'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Profile and plan'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('version sits in a labelled About group (zh)', (tester) async {
    await openSettings(tester, zh: true);
    await tester.scrollUntilVisible(
      find.text('關於'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('關於'), findsOneWidget);
    expect(find.text('檢查更新'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty state centers and pins CTA size at 320 / 1.6', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.6)),
          child: child!,
        ),
        home: Scaffold(
          body: EmptyState(
            title: '還沒有紀錄',
            message: '完成第一次訓練後會顯示在這裡。',
            icon: Icons.history,
            action: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton(onPressed: () {}, child: const Text('開始訓練')),
                TextButton(onPressed: () {}, child: const Text('看歷史')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final filled = tester.getSize(find.byType(FilledButton));
    final text = tester.getSize(find.byType(TextButton));
    expect(filled.width, greaterThanOrEqualTo(240));
    expect(filled.height, greaterThanOrEqualTo(52));
    expect(text.width, greaterThanOrEqualTo(240));
    expect(text.height, greaterThanOrEqualTo(48));
    // Centered in the page, not stuck to the top.
    final center = tester.getCenter(find.text('還沒有紀錄'));
    expect(center.dy, greaterThan(740 * 0.3));
    expect(center.dy, lessThan(740 * 0.6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty state still works inside an unbounded list', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              EmptyState(
                message: 'Nothing here yet.',
                action: FilledButton(
                  onPressed: () {},
                  child: const Text('Add'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nothing here yet.'), findsOneWidget);
    expect(find.text('Add'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
