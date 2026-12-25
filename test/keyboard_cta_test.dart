import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/app/account_flow.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/wellness/presentation/metrics_page.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

/// Regression: Scaffold (resizeToAvoidBottomInset) and Dialog already
/// account for the keyboard once. Pages must not add
/// MediaQuery.viewInsets.bottom again, or the bottom CTA floats a whole
/// keyboard-height up over the form.
Widget _harness(Widget child, {double textScale = 1}) => MaterialApp(
  theme: ForgeTheme.make(Brightness.light),
  darkTheme: ForgeTheme.make(Brightness.dark),
  locale: const Locale('en'),
  supportedLocales: const [
    Locale('en'),
    Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
  ],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: child,
);

void _view(WidgetTester tester, Size size, {double keyboard = 0}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);
}

void main() {
  testWidgets('plan editor CTA sits just above keyboard, moves once', (
    tester,
  ) async {
    const height = 844.0;
    const keyboard = 300.0;
    _view(tester, const Size(390, height));
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(PlanEditor(repo: WellnessRepository(db), day: DateTime.now())),
    );
    await tester.pumpAndSettle();
    final closedBottom = tester
        .getRect(find.widgetWithText(FilledButton, 'Next'))
        .bottom;
    // The taller Skip button defines the CTA row's bottom edge.
    expect(
      tester
          .getRect(find.widgetWithText(TextButton, 'Skip & save draft'))
          .bottom,
      closeTo(height - 16, 1),
    );

    // Keyboard opens: CTA rises by exactly the keyboard height (Scaffold
    // resize), not twice it, and stays clear of the form fields.
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
    await tester.pumpAndSettle();
    final next = tester.getRect(find.widgetWithText(FilledButton, 'Next'));
    expect(
      tester
          .getRect(find.widgetWithText(TextButton, 'Skip & save draft'))
          .bottom,
      closeTo(height - keyboard - 16, 1),
    );
    expect(closedBottom - next.bottom, closeTo(keyboard, 1));
    final field = tester.getRect(find.byType(TextFormField).first);
    expect(next.overlaps(field), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('plan editor stacked CTA above keyboard at 320 / 1.6x', (
    tester,
  ) async {
    const height = 800.0;
    const keyboard = 260.0;
    _view(tester, const Size(320, height), keyboard: keyboard);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(
        PlanEditor(repo: WellnessRepository(db), day: DateTime.now()),
        textScale: 1.6,
      ),
    );
    await tester.pumpAndSettle();
    final next = tester.getRect(find.widgetWithText(FilledButton, 'Next'));
    final skip = tester.getRect(
      find.widgetWithText(TextButton, 'Skip & save draft'),
    );
    // Stacked, with the last CTA flush above the keyboard.
    expect(next.bottom, lessThanOrEqualTo(skip.top));
    expect(skip.bottom, closeTo(height - keyboard - 16, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('account flow adds no dead keyboard scroll space', (
    tester,
  ) async {
    const height = 844.0;
    const keyboard = 300.0;
    _view(tester, const Size(390, height), keyboard: keyboard);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(
        AccountFlow(
          database: db,
          onLanguage: (_) {},
          onDone: () {},
          editing: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final list = tester.widget<ListView>(find.byType(ListView).first);
    expect(list.padding, const EdgeInsets.fromLTRB(20, 8, 20, 24));
    // The final action is reachable above the keyboard.
    await tester.scrollUntilVisible(find.text('Save'), 200);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.text('Save')).bottom,
      lessThanOrEqualTo(height - keyboard),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('metrics dialog is not pushed up twice by keyboard', (
    tester,
  ) async {
    const height = 844.0;
    const keyboard = 300.0;
    _view(tester, const Size(390, height), keyboard: keyboard);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(Scaffold(body: MetricsPage(database: db, recovery: false))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Weight').first);
    await tester.pumpAndSettle();
    expect(find.text('Daily measurements'), findsOneWidget);
    // Dialog adds viewInsets itself; insetPadding must not repeat it.
    final dialog = tester.widget<AlertDialog>(find.byType(AlertDialog));
    expect(dialog.insetPadding, const EdgeInsets.fromLTRB(20, 24, 20, 16));
    final save = tester.getRect(find.widgetWithText(FilledButton, 'Save'));
    expect(save.bottom, lessThanOrEqualTo(height - keyboard));
    // Double-counting would squeeze it to the top of the screen.
    expect(save.bottom, greaterThan(height - keyboard - 220));
    expect(tester.takeException(), isNull);
  });
}
