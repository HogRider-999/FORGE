import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/training/presentation/training_dashboard.dart';
import 'package:forge/features/wellness/application/phase_plan.dart';
import 'package:forge/features/wellness/data/weekly_plan.dart';
import 'package:forge/features/wellness/presentation/sleep_insight_section.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _harness(
  Widget child, {
  Locale locale = const Locale('en'),
  double textScale = 1,
}) => MaterialApp(
  theme: ForgeTheme.make(Brightness.dark),
  locale: locale,
  supportedLocales: const [Locale('en'), _zh],
  localizationsDelegates: const [
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  builder: (context, widget) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: widget!,
  ),
  home: Scaffold(body: child),
);

void _phone(WidgetTester tester, {double width = 390}) {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

DateTime _ago(int days, [int hour = 0]) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day - days, hour);
}

String _key(int back) => WellnessRepository.dateKey(_ago(back));

void main() {
  group('averageBedtimeMinutes', () {
    SleepSession session(DateTime start, double hours, String day) =>
        SleepSession(
          start,
          start.add(Duration(minutes: (hours * 60).round())),
          day,
        );

    test('averages across midnight, not through noon', () {
      final avg = averageBedtimeMinutes([
        session(DateTime(2026, 1, 1, 23, 30), 7, '2026-01-02'),
        session(DateTime(2026, 1, 3, 0, 30), 7, '2026-01-03'),
      ]);
      expect(avg, 0); // 00:00
    });

    test('a same-day nap does not drag the average', () {
      final avg = averageBedtimeMinutes([
        session(DateTime(2026, 1, 1, 23), 8, '2026-01-02'),
        session(DateTime(2026, 1, 2, 14), 1, '2026-01-02'),
      ]);
      expect(avg, 23 * 60);
    });

    test('empty is null, nothing invented', () {
      expect(averageBedtimeMinutes(const []), isNull);
    });
  });

  test('sleepShortfallHours counts logged nights only', () {
    expect(sleepShortfallHours([7, 8, 9, 6.5]), 2.5);
    expect(sleepShortfallHours([8, 8.5]), 0);
    expect(sleepShortfallHours(const []), 0);
  });

  testWidgets('sleep trend shows avg bedtime and shortfall (320/1.6)', (
    tester,
  ) async {
    _phone(tester, width: 320);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final sleep = SleepLogRepository(db);
    // Wake yesterday after 7h from 23:00; wake two days ago after 6h
    // from 00:00. Average bedtime 23:30, shortfall 1h + 2h = 3h.
    // (Ends stay in the past whatever time the test runs.)
    sleep.saveSession(start: _ago(2, 23), end: _ago(1, 6));
    sleep.saveSession(start: _ago(2, 0), end: _ago(2, 6));
    await tester.pumpWidget(
      _harness(
        ListView(
          children: [
            SleepInsightSection(
              database: db,
              date: _ago(0),
              onSelect: (_) {},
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
    expect(find.textContaining('Avg bedtime'), findsOneWidget);
    expect(find.textContaining('11:30'), findsOneWidget);
    expect(
      find.textContaining('3h 0m short of 8h on logged nights'),
      findsOneWidget,
    );
  });

  testWidgets('manual sleep hours show shortfall without a bedtime', (
    tester,
  ) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    WellnessRepository(db).saveMetrics(_key(0), {'sleep': 8.5});
    await tester.pumpWidget(
      _harness(
        ListView(
          children: [
            SleepInsightSection(
              database: db,
              date: _ago(0),
              onSelect: (_) {},
              onChanged: () {},
              onPickDate: () {},
              onEditWeight: () {},
            ),
          ],
        ),
        locale: _zh,
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('已記錄的晚上都達 8 小時'), findsOneWidget);
    expect(find.textContaining('平均入睡'), findsNothing);
  });

  testWidgets('weight card detail shows distance to goal weight', (
    tester,
  ) async {
    _phone(tester, width: 320);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    // 7-day average exactly 72.0; cut goal 70 kg → 2.0 kg to lose.
    for (var back = 0; back < 3; back++) {
      repo.saveMetrics(_key(back), {'weight': 72});
    }
    repo.applyPlan(
      WeeklyPlan(
        PhasePlan(
          goal: PhaseGoal.cut,
          start: calendarDay(DateTime.now()),
          weeks: 8,
          initialKg: 75,
          finalKg: 70,
        ),
        List.filled(8, const NutritionTargets(2000, 160, 200, 60)),
      ),
    );
    await tester.pumpWidget(
      _harness(
        TrainingDashboard(
          database: db,
          openSettings: () async {},
          openTraining: () async {},
        ),
        locale: _zh,
        textScale: 1.6,
      ),
    );
    await tester.pump();
    // Collapsed face must not duplicate the detail row.
    expect(find.textContaining('距目標體重'), findsNothing);
    await tester.tap(find.text('體重'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('距目標體重'), findsOneWidget);
    expect(find.textContaining('2.0 kg 待減少'), findsOneWidget);
    expect(find.textContaining('目標 70 kg'), findsOneWidget);
    expect(find.textContaining('以近 7 天平均計算'), findsOneWidget);
  });

  testWidgets('no phase plan, no goal row invented', (tester) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    WellnessRepository(db).saveMetrics(_key(0), {'weight': 72});
    await tester.pumpWidget(
      _harness(
        TrainingDashboard(
          database: db,
          openSettings: () async {},
          openTraining: () async {},
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Body weight'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('To goal weight'), findsNothing);
  });
}
