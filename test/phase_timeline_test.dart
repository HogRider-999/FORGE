import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/application/phase_plan.dart';
import 'package:forge/features/wellness/data/weekly_plan.dart';
import 'package:forge/features/wellness/presentation/phase_graph.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

WeeklyPlan phase(
  PhaseGoal goal,
  DateTime start, {
  int weeks = 4,
  double from = 60,
  double to = 62,
  double kcal = 2600,
  DateTime? through,
}) => WeeklyPlan(
  PhasePlan(
    goal: goal,
    start: start,
    weeks: weeks,
    initialKg: from,
    finalKg: to,
  ),
  List.filled(weeks, NutritionTargets(kcal, 150, 300, 70)),
  through: through,
);

Widget harness(Widget child, {Locale locale = const Locale('en')}) =>
    MaterialApp(
      locale: locale,
      supportedLocales: const [
        Locale('en'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  // Bulk Jan, Maintain Feb, Cut Mar 2027; "today" sits inside Maintain.
  final bulk = phase(PhaseGoal.bulk, DateTime(2027, 1, 4), from: 60, to: 62);
  final maintain = phase(
    PhaseGoal.maintain,
    DateTime(2027, 2, 1),
    weeks: 2,
    from: 62,
    to: 62,
    kcal: 2400,
  );
  final cut = phase(
    PhaseGoal.cut,
    DateTime(2027, 3, 1),
    weeks: 6,
    from: 62,
    to: 59,
    kcal: 2100,
  );
  final today = DateTime(2027, 2, 3);

  test('timeline sorts by start without mutating the input', () {
    final input = [cut, bulk, maintain];
    expect(sortedPhaseTimeline(input), [bulk, maintain, cut]);
    expect(input, [cut, bulk, maintain]);
  });

  test('current is the inclusive span, early end included', () {
    expect(phaseIsCurrent(maintain, DateTime(2027, 2, 1)), isTrue);
    expect(phaseIsCurrent(maintain, maintain.end), isTrue);
    expect(phaseIsCurrent(maintain, DateTime(2027, 1, 31)), isFalse);
    expect(
      phaseIsCurrent(maintain, maintain.end.add(const Duration(days: 1))),
      isFalse,
    );
    final ended = phase(
      PhaseGoal.bulk,
      DateTime(2027, 1, 4),
      weeks: 12,
      through: DateTime(2027, 1, 20),
    );
    expect(phaseIsCurrent(ended, DateTime(2027, 1, 20)), isTrue);
    expect(phaseIsCurrent(ended, DateTime(2027, 1, 21)), isFalse);
    expect(phaseSpanWeeks(ended), 3); // weeks run, not weeks planned
    expect(phaseSpanWeeks(bulk), 4);
  });

  testWidgets('segments render in order with the current one marked', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(PhaseTimeline(plans: [cut, bulk, maintain], today: today)),
    );
    expect(find.text('Phase timeline'), findsOneWidget);
    final bulkY = tester.getTopLeft(find.text('Bulk')).dy;
    final maintainY = tester.getTopLeft(find.text('Maintain')).dy;
    final cutY = tester.getTopLeft(find.text('Cut')).dy;
    expect(bulkY < maintainY && maintainY < cutY, isTrue);
    expect(find.text('Current'), findsOneWidget);
    // The marker sits on the Maintain row, not on a neighbour.
    expect(
      (tester.getTopLeft(find.text('Current')).dy - maintainY).abs() < 8,
      isTrue,
    );
    expect(find.text('2027-01-04 – 2027-01-31'), findsOneWidget);
    expect(find.text('4 wk'), findsOneWidget);
    expect(find.text('2 wk'), findsOneWidget);
    expect(find.text('6 wk'), findsOneWidget);
    expect(find.text('60.0 → 62.0 kg (+2.0)'), findsOneWidget);
    expect(find.text('62.0 → 62.0 kg'), findsOneWidget);
    expect(find.text('62.0 → 59.0 kg (−3.0)'), findsOneWidget);
    // Read-only: no buttons, no edit affordance, no history entry
    // without versions.
    expect(find.byType(TextButton), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
  });

  testWidgets('no current marker outside every phase', (tester) async {
    await tester.pumpWidget(
      harness(PhaseTimeline(plans: [bulk, cut], today: DateTime(2027, 2, 15))),
    );
    expect(find.text('Current'), findsNothing);
  });

  testWidgets('early-terminated segment says so', (tester) async {
    final ended = phase(
      PhaseGoal.bulk,
      DateTime(2027, 1, 4),
      weeks: 12,
      through: DateTime(2027, 1, 20),
    );
    await tester.pumpWidget(
      harness(PhaseTimeline(plans: [ended], today: DateTime(2027, 3, 1))),
    );
    expect(find.text('3 wk'), findsOneWidget);
    expect(find.textContaining('Ended early'), findsOneWidget);
  });

  testWidgets('empty state, English and Chinese', (tester) async {
    await tester.pumpWidget(
      harness(PhaseTimeline(plans: const [], today: today)),
    );
    expect(find.text('Phase timeline'), findsOneWidget);
    expect(find.text('No phases yet'), findsOneWidget);

    await tester.pumpWidget(
      harness(
        PhaseTimeline(plans: const [], today: today),
        locale: const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
        ),
      ),
    );
    expect(find.text('階段時間軸'), findsOneWidget);
    expect(find.text('尚無階段'), findsOneWidget);
  });

  testWidgets('Chinese labels for goals, current and weeks', (tester) async {
    await tester.pumpWidget(
      harness(
        PhaseTimeline(plans: [bulk, maintain, cut], today: today),
        locale: const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
        ),
      ),
    );
    expect(find.text('增肌'), findsOneWidget);
    expect(find.text('維持'), findsOneWidget);
    expect(find.text('減脂'), findsOneWidget);
    expect(find.text('目前'), findsOneWidget);
    expect(find.text('4 週'), findsOneWidget);
  });

  testWidgets('history lists versions newest first, read-only', (tester) async {
    // v1 bulk, v2 same start revised down, v3 maintain.
    final revised = phase(
      PhaseGoal.bulk,
      DateTime(2027, 1, 4),
      from: 60,
      to: 62,
      kcal: 2450,
    );
    await tester.pumpWidget(
      harness(
        PhaseTimeline(
          plans: [revised, maintain],
          versions: [bulk, revised, maintain],
          today: today,
        ),
      ),
    );
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    expect(find.text('Phase history'), findsOneWidget);
    expect(find.text('Maintain · v3'), findsOneWidget);
    expect(find.text('Bulk · v2'), findsOneWidget);
    expect(find.text('Bulk · v1'), findsOneWidget);
    final v3Y = tester.getTopLeft(find.text('Maintain · v3')).dy;
    final v1Y = tester.getTopLeft(find.text('Bulk · v1')).dy;
    expect(v3Y < v1Y, isTrue);
    // Latest per start is in use; the superseded revision is labelled.
    expect(find.text('In use'), findsNWidgets(2));
    expect(find.text('Superseded'), findsOneWidget);
    expect(find.textContaining('2450 kcal'), findsOneWidget);
    expect(find.textContaining('2600 kcal'), findsOneWidget);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('history page empty state', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: PhaseHistoryPage(versions: [])),
    );
    expect(find.text('No phase history yet'), findsOneWidget);
  });

  testWidgets('fits a narrow dark screen at large text', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: PhaseTimeline(
                plans: [bulk, maintain, cut],
                versions: [bulk, maintain, cut],
                today: today,
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Current'), findsOneWidget);
  });
}
