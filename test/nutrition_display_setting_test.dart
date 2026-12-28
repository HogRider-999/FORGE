import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/wellness/presentation/macro_display.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:forge/main.dart' show ForgeApp;
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _app(Widget home, {double textScale = 1}) => MaterialApp(
  locale: _zh,
  supportedLocales: const [Locale('en'), _zh],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  theme: ForgeTheme.make(Brightness.dark),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: true,
    ),
    child: child!,
  ),
  home: Scaffold(body: home),
);

void _view(WidgetTester tester, double width, double height) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// A day with targets and one logged meal: protein 120 / 160 g.
ForgeDatabase _seededDb() {
  final db = ForgeDatabase.open(':memory:');
  final repo = WellnessRepository(db);
  repo.saveTargets(const NutritionTargets(2400, 160, 260, 80));
  repo.saveFood(
    FoodEntry(
      id: 'a',
      day: WellnessRepository.dateKey(DateTime.now()),
      meal: 'Breakfast',
      name: '雞胸肉便當',
      kcal: 600,
      protein: 120,
      carbs: 60,
      fat: 20,
    ),
  );
  return db;
}

void main() {
  testWidgets('settings search finds 營養顯示 and the choice persists (zh)', (
    tester,
  ) async {
    _view(tester, 320, 740);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    LocalAccount(
      db,
    ).complete({...LocalAccount.defaults, 'plan': LocalAccount.free}, zh: true);
    db.setPreference('dashboard_widget_layout_v1', '["calendar"]');
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('設定'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('搜尋設定'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '圓餅');
    await tester.pumpAndSettle();
    // Text widgets only — find.text also matches the search input.
    final entry = find.byWidgetPredicate((w) => w is Text && w.data == '營養顯示');
    expect(entry, findsOneWidget);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.text('外觀'), findsWidgets);

    await tester.scrollUntilVisible(
      find.text('營養顯示'),
      160,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('營養顯示'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('圓餅圖'),
      160,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('進度條'), findsOneWidget);
    // Default is bars until the user picks donut.
    expect(db.preference('nutrition_display'), isNull);
    expect(nutritionDisplayOf(db), NutritionDisplay.bars);

    await tester.tap(find.text('圓餅圖'));
    await tester.pumpAndSettle();
    expect(db.preference('nutrition_display'), 'donut');
    expect(nutritionDisplayOf(db), NutritionDisplay.donut);
    final segmented = tester.widget<SegmentedButton<NutritionDisplay>>(
      find.byType(SegmentedButton<NutritionDisplay>),
    );
    expect(segmented.selected, {NutritionDisplay.donut});

    await tester.tap(find.text('進度條'));
    await tester.pumpAndSettle();
    expect(db.preference('nutrition_display'), 'bars');
    expect(tester.takeException(), isNull);
  });

  testWidgets('nutrition hero follows the preference at 320 / 1.6 (zh)', (
    tester,
  ) async {
    _view(tester, 320, 900);
    final db = _seededDb();
    addTearDown(db.close);

    // Default: original progress bars, with the remaining-grams text.
    await tester.pumpWidget(_app(NutritionPage(database: db), textScale: 1.6));
    await tester.pumpAndSettle();
    expect(find.byType(MacroDisplay), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsWidgets);
    expect(find.textContaining('還差 40 g'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Donut: the shared chart replaces the bars in the hero.
    db.setPreference('nutrition_display', 'donut');
    await tester.pumpWidget(_app(NutritionPage(database: db), textScale: 1.6));
    await tester.pumpAndSettle();
    final donut = tester.widget<MacroDisplay>(find.byType(MacroDisplay));
    expect(donut.display, NutritionDisplay.donut);
    expect(donut.total.protein, 120);
    expect(donut.target?.protein, 160);
    // Legend keeps the gram amounts readable, not just the ring.
    expect(find.textContaining('120'), findsWidgets);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('NutritionCard honors the same display choice (zh)', (
    tester,
  ) async {
    _view(tester, 320, 700);
    const total = NutritionTargets(600, 120, 60, 20);
    const target = NutritionTargets(2400, 160, 260, 80);

    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: NutritionCard(
            total: total,
            targets: target,
            onWizard: () {},
            onManual: () {},
          ),
        ),
        textScale: 1.6,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MacroDisplay), findsNothing);
    expect(find.textContaining('還差 40 g'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: NutritionCard(
            total: total,
            targets: target,
            onWizard: () {},
            onManual: () {},
            display: NutritionDisplay.donut,
          ),
        ),
        textScale: 1.6,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MacroDisplay), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
