import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/skip_log.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/features/wellness/application/phase_plan.dart';
import 'package:forge/features/wellness/presentation/metrics_page.dart';
import 'package:forge/features/wellness/presentation/nutrition_week_summary.dart';
import 'package:forge/features/wellness/presentation/phase_graph.dart';
import 'package:forge/features/wellness/presentation/sleep_insight_section.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _harness(
  Widget child, {
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.dark,
  double textScale = 1,
}) => MaterialApp(
  theme: ForgeTheme.make(Brightness.light),
  darkTheme: ForgeTheme.make(Brightness.dark),
  themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
  locale: locale,
  supportedLocales: const [Locale('en'), _zh],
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
  home: Scaffold(body: child),
);

void _phone(WidgetTester tester, {double width = 360}) {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

String _key(DateTime d) => WellnessRepository.dateKey(d);
DateTime _ago(int days) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - days);
}

Finder _marker(DayLogState state) =>
    find.byWidgetPredicate((w) => w is DayStateMarker && w.state == state);

void main() {
  test('three states: a real record always wins over a skip', () {
    expect(dayLogState(logged: true, skipped: true), DayLogState.logged);
    expect(dayLogState(logged: true, skipped: false), DayLogState.logged);
    expect(dayLogState(logged: false, skipped: true), DayLogState.skipped);
    expect(dayLogState(logged: false, skipped: false), DayLogState.empty);

    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    SkipLog(db).skip(SkipKind.weight, '2026-12-25');
    expect(
      SkipLog(db).stateFor(SkipKind.weight, '2026-12-25', logged: true),
      DayLogState.logged,
    );
    expect(
      SkipLog(db).stateFor(SkipKind.weight, '2026-12-25', logged: false),
      DayLogState.skipped,
    );
    expect(
      SkipLog(db).stateFor(SkipKind.sleep, '2026-12-25', logged: false),
      DayLogState.empty,
    );
  });

  testWidgets('markers differ by color and shape; legend names all three', (
    tester,
  ) async {
    _phone(tester, width: 320);
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        _harness(
          const Padding(padding: EdgeInsets.all(16), child: DayStateLegend()),
          brightness: brightness,
          textScale: 1.6,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Logged'), findsOneWidget);
      expect(find.text('Skipped'), findsOneWidget);
      expect(find.text('No record'), findsOneWidget);
      // Colors: grey skipped sits between lime logged and faint empty.
      final context = tester.element(find.byType(DayStateLegend));
      final colors = {
        for (final s in DayLogState.values) s: dayStateColor(context, s),
      };
      expect(colors.values.toSet(), hasLength(3));
      expect(
        colors[DayLogState.skipped],
        Theme.of(context).colorScheme.onSurfaceVariant,
      );
      // Shapes: skipped disc carries a minus bar, empty is a ring
      // (border, no fill), logged is a filled dot.
      final skipped = tester.widgetList<Container>(
        find.descendant(
          of: _marker(DayLogState.skipped),
          matching: find.byType(Container),
        ),
      );
      expect(skipped.length, greaterThanOrEqualTo(2)); // disc + minus
      final empty = tester.widget<Container>(
        find
            .descendant(
              of: _marker(DayLogState.empty),
              matching: find.byType(Container),
            )
            .first,
      );
      final deco = empty.decoration! as BoxDecoration;
      expect(deco.color, isNull);
      expect(deco.border, isNotNull);
    }
  });

  testWidgets('sheet: undo a skip, skip an empty day, open the day', (
    tester,
  ) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    SkipLog(db).skip(SkipKind.nutrition, '2026-12-25');
    var changes = 0, opened = 0;
    await tester.pumpWidget(
      _harness(
        Builder(
          builder: (context) => Column(
            children: [
              TextButton(
                onPressed: () => showSkipDaySheet(
                  context,
                  db: db,
                  kind: SkipKind.nutrition,
                  day: '2026-12-25',
                  onChanged: () => changes++,
                  onOpenDay: () => opened++,
                ),
                child: const Text('skipped day'),
              ),
              TextButton(
                onPressed: () => showSkipDaySheet(
                  context,
                  db: db,
                  kind: SkipKind.nutrition,
                  day: '2026-12-24',
                  onChanged: () => changes++,
                ),
                child: const Text('empty day'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('skipped day'));
    await tester.pumpAndSettle();
    expect(find.text('Skipped'), findsOneWidget);
    await tester.tap(find.text('Open this day'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    // Opening does not undo; the record logged there wins instead.
    expect(SkipLog(db).isSkipped(SkipKind.nutrition, '2026-12-25'), isTrue);

    await tester.tap(find.text('skipped day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo skip'));
    await tester.pumpAndSettle();
    expect(SkipLog(db).isSkipped(SkipKind.nutrition, '2026-12-25'), isFalse);
    expect(changes, 1);

    await tester.tap(find.text('empty day'));
    await tester.pumpAndSettle();
    expect(find.text('No record'), findsOneWidget);
    await tester.tap(find.text('Skip this day'));
    await tester.pumpAndSettle();
    expect(SkipLog(db).isSkipped(SkipKind.nutrition, '2026-12-24'), isTrue);
    expect(changes, 2);
  });

  testWidgets('nutrition week: grey skipped cell, tap undoes it', (
    tester,
  ) async {
    _phone(tester, width: 320);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    repo.saveFood(
      FoodEntry(
        id: 'a',
        day: _key(_ago(0)),
        meal: 'Lunch',
        name: 'Meal',
        kcal: 2000,
        protein: 150,
        carbs: 200,
        fat: 60,
      ),
    );
    SkipLog(db).skip(SkipKind.nutrition, _key(_ago(1)));
    await tester.pumpWidget(
      _harness(
        ListView(
          children: [NutritionWeekSummary(repo: repo, endDay: _ago(0))],
        ),
        textScale: 1.6,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // 1 logged + legend, 1 skipped + legend, 5 empty + legend.
    expect(_marker(DayLogState.logged), findsNWidgets(2));
    expect(_marker(DayLogState.skipped), findsNWidgets(2));
    expect(_marker(DayLogState.empty), findsNWidgets(6));
    await tester.tap(_marker(DayLogState.skipped).first);
    await tester.pumpAndSettle();
    expect(find.text('Undo skip'), findsOneWidget);
    await tester.tap(find.text('Undo skip'));
    await tester.pumpAndSettle();
    expect(SkipLog(db).isSkipped(SkipKind.nutrition, _key(_ago(1))), isFalse);
    expect(_marker(DayLogState.skipped), findsOneWidget); // legend only
  });

  testWidgets('sleep week: skipped night is grey minus, tap selects day', (
    tester,
  ) async {
    _phone(tester, width: 320);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    WellnessRepository(db).saveMetrics(_key(_ago(0)), {'sleep': 7.5});
    SkipLog(db).skip(SkipKind.sleep, _key(_ago(1)));
    DateTime? selected;
    await tester.pumpWidget(
      _harness(
        ListView(
          children: [
            SleepInsightSection(
              database: db,
              date: _ago(0),
              onSelect: (d) => selected = d,
              onChanged: () {},
              onPickDate: () {},
              onEditWeight: () {},
            ),
          ],
        ),
        textScale: 1.6,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.remove), findsOneWidget);
    expect(find.text('Skipped'), findsOneWidget); // legend
    await tester.tap(find.byIcon(Icons.remove));
    await tester.pump();
    expect(selected, _ago(1));
  });

  testWidgets('history: skipped today shows strip before any workout', (
    tester,
  ) async {
    _phone(tester, width: 320);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    SkipLog(db).skip(SkipKind.workout, _key(_ago(0)));
    await tester.pumpWidget(
      _harness(WorkoutHistoryPage(database: db), textScale: 1.6),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(_marker(DayLogState.skipped), findsNWidgets(2)); // cell + legend
    await tester.tap(_marker(DayLogState.skipped).first);
    await tester.pumpAndSettle();
    expect(find.text('Undo skip'), findsOneWidget);
    expect(find.text('Open this day'), findsOneWidget);
    await tester.tap(find.text('Undo skip'));
    await tester.pumpAndSettle();
    expect(SkipLog(db).isSkipped(SkipKind.workout, _key(_ago(0))), isFalse);
  });

  testWidgets('metrics weight strip: skipped day offers undo / open', (
    tester,
  ) async {
    _phone(tester, width: 320);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    WellnessRepository(db).saveMetrics(_key(_ago(0)), {'weight': 80});
    SkipLog(db).skip(SkipKind.weight, _key(_ago(1)));
    await tester.pumpWidget(
      _harness(MetricsPage(database: db, recovery: false), textScale: 1.6),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(_marker(DayLogState.skipped), findsNWidgets(2));
    await tester.ensureVisible(_marker(DayLogState.skipped).first);
    await tester.pumpAndSettle();
    await tester.tap(_marker(DayLogState.skipped).first);
    await tester.pumpAndSettle();
    expect(find.text('Undo skip'), findsOneWidget);
    await tester.tap(find.text('Undo skip'));
    await tester.pumpAndSettle();
    expect(SkipLog(db).isSkipped(SkipKind.weight, _key(_ago(1))), isFalse);
  });

  testWidgets('phase graph: skipped week is marked and undoable', (
    tester,
  ) async {
    _phone(tester, width: 320);
    final today = _ago(0);
    final plan = PhasePlan(
      goal: PhaseGoal.cut,
      start: _ago(6),
      weeks: 12,
      initialKg: 80,
      finalKg: 74,
    );
    List<String>? undone;
    await tester.pumpWidget(
      _harness(
        ListView(
          children: [
            PhaseGraph(
              plan: plan,
              logs: {today: 79.4},
              today: today,
              targets: (_) => const NutritionTargets(2200, 160, 220, 70),
              skippedDays: {_key(_ago(1))},
              onUndoSkippedDays: (days) => undone = days,
            ),
          ],
        ),
        textScale: 1.6,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('Skipped day'), findsOneWidget); // legend
    expect(find.textContaining('1 skipped day this week'), findsOneWidget);
    await tester.ensureVisible(find.text('Undo skip'));
    await tester.tap(find.text('Undo skip'));
    await tester.pump();
    expect(undone, [_key(_ago(1))]);
  });
}
