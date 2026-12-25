import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/training_dashboard.dart';
import 'package:forge/features/wellness/application/phase_plan.dart';
import 'package:forge/features/wellness/data/weekly_plan.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/features/wellness/presentation/phase_graph.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:forge/main.dart' show ForgeApp;
import 'package:material_ui/material_ui.dart';

void main() {
  final today = calendarDay(DateTime.now());
  String key(DateTime d) => dayKey(d);

  Future<void> tapText(WidgetTester tester, String label) async {
    final finder = find.text(label);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openEditor(WidgetTester tester, WellnessRepository repo) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                c,
                MaterialPageRoute<void>(
                  builder: (_) => PlanEditor(repo: repo, day: today),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tapText(tester, 'Open');
  }

  bool chipSelected(WidgetTester tester, String label) => tester
      .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
      .selected;

  Future<void> enterField(
    WidgetTester tester,
    String fieldKey,
    String value,
  ) async {
    await tester.enterText(
      find.descendant(
        of: find.byKey(ValueKey(fieldKey)),
        matching: find.byType(EditableText),
      ),
      value,
    );
    await tester.pumpAndSettle();
  }

  void answerQuestionnaire(
    ForgeDatabase db, {
    required String goal,
    required DateTime start,
    required int weeks,
  }) {
    LocalAccount(db).complete({
      'plan': LocalAccount.free,
      'goal': goal,
      'start': key(start),
      'weeks': '$weeks',
    }, zh: false);
  }

  WeeklyPlan bulkPhase({int weeks = 4, double kcal = 2600}) => WeeklyPlan(
    PhasePlan(
      goal: PhaseGoal.bulk,
      start: today,
      weeks: weeks,
      initialKg: 60,
      finalKg: 62,
    ),
    List.filled(weeks, NutritionTargets(kcal, 160, 320, 80)),
    inputs: const {'goal': 'bulk', 'weeks': '4'},
  );

  testWidgets('Questionnaire goal/start/weeks prefill the plan draft', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final start = today.add(const Duration(days: 30));
    answerQuestionnaire(db, goal: 'cut', start: start, weeks: 8);
    final repo = WellnessRepository(db);
    await openEditor(tester, repo);
    expect(chipSelected(tester, 'Cut'), isTrue);
    await enterField(tester, 'kg', '70');
    await enterField(tester, 'to', '66');
    await tapText(tester, 'Next');
    expect(find.text('Start · ${key(start)}'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('weeks')))
          .initialValue,
      '8',
    );
    // Nothing is written until the draft is confirmed.
    expect(repo.plans, isEmpty);
  });

  testWidgets('Resumed draft keeps edits; new answers re-prefill it', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final start = today.add(const Duration(days: 30));
    answerQuestionnaire(db, goal: 'cut', start: start, weeks: 8);
    final repo = WellnessRepository(db);
    // Draft saved under older answers: goal/date/weeks are stale, the
    // rest (kg) must survive the re-prefill.
    db.setPreference(
      'nutrition_draft_v1',
      jsonEncode({
        'goal': 'bulk',
        'date': key(today.add(const Duration(days: 90))),
        'weeks': '4',
        'kg': '70',
        'to': '72',
        '_q': 'bulk|${key(today)}|4',
      }),
    );
    await openEditor(tester, repo);
    expect(chipSelected(tester, 'Cut'), isTrue);
    expect(
      find.textContaining('Prefilled from your latest answers'),
      findsOneWidget,
    );
    await tapText(tester, 'Next');
    expect(find.text('Start · ${key(start)}'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const ValueKey('weeks')))
          .initialValue,
      '8',
    );
    expect(repo.plans, isEmpty);
  });

  testWidgets('Skipping setup enters the app and keeps the active phase', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    db.setPreference(LocalAccount.languageKey, 'en');
    final repo = WellnessRepository(db);
    repo.applyPlan(bulkPhase(), now: today);
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('login-local')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('skip-all')));
    await tester.pumpAndSettle();
    expect(LocalAccount(db).ready, isTrue);
    expect(find.text('Today'), findsOneWidget);
    expect(repo.versions, hasLength(1));
    expect(repo.targetsForDay(today)!.kcal, 2600);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'New answers do not overwrite the active phase; back keeps the draft',
    (tester) async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final repo = WellnessRepository(db);
      repo.applyPlan(bulkPhase(), now: today);
      final start = today.add(const Duration(days: 40));
      answerQuestionnaire(db, goal: 'cut', start: start, weeks: 8);
      await openEditor(tester, repo);
      // Review of the confirmed phase, with the choice made explicit.
      expect(
        find.textContaining('Your current phase stays as-is'),
        findsOneWidget,
      );
      await tapText(tester, 'New phase / resume draft');
      expect(chipSelected(tester, 'Cut'), isTrue);
      await enterField(tester, 'kg', '70');
      await enterField(tester, 'to', '66');
      await tapText(tester, 'Next');
      expect(find.text('Start · ${key(start)}'), findsOneWidget);
      // System back steps back inside the draft, then leaves it saved;
      // the confirmed phase is untouched either way.
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      await navigator.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Nutrition plan'), findsOneWidget);
      await navigator.maybePop();
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect(repo.versions, hasLength(1));
      expect(repo.targetsForDay(today)!.kcal, 2600);
      final draft = jsonDecode(
        db.preference('nutrition_draft_v1')!,
      ) as Map<String, dynamic>;
      expect(draft['goal'], 'cut');
      expect(draft['date'], key(start));
      expect(draft['weeks'], '8');
    },
  );

  test('Historical dates use their own week, never today\'s plan', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    // No phase and no manual targets: unset, not a fabricated zero.
    expect(repo.targetsForDay(today), isNull);
    const baseline = NutritionTargets(2100, 130, 240, 70);
    repo.saveTargets(baseline);
    final start = today.subtract(const Duration(days: 10));
    const week1 = NutritionTargets(2400, 150, 280, 75);
    const week2 = NutritionTargets(2600, 160, 320, 80);
    repo.applyPlan(
      WeeklyPlan(
        PhasePlan(
          goal: PhaseGoal.bulk,
          start: start,
          weeks: 4,
          initialKg: 60,
          finalKg: 62,
        ),
        const [week1, week2, week2, week2],
      ),
      now: today,
    );
    expect(repo.targetsForDay(today)!.kcal, week2.kcal);
    expect(repo.targetsForDay(start)!.kcal, week1.kcal);
    // Before the phase: the manual baseline, not today's week.
    expect(
      repo.targetsForDay(start.subtract(const Duration(days: 1)))!.kcal,
      baseline.kcal,
    );
    // After the phase ends: baseline again.
    expect(
      repo.targetsForDay(start.add(const Duration(days: 28)))!.kcal,
      baseline.kcal,
    );
  });

  testWidgets('Progress shows the unset state with a create entry', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PlanProgress(repo: repo)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No nutrition phase yet'), findsOneWidget);
    await tapText(tester, 'Create nutrition plan');
    expect(find.text('Nutrition plan'), findsOneWidget);
    expect(repo.plans, isEmpty);
  });

  testWidgets('Progress notes manual targets when no phase exists', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    repo.saveTargets(const NutritionTargets(2100, 130, 240, 70));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PlanProgress(repo: repo)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Manual targets set · no phase yet'), findsOneWidget);
    expect(find.text('Create nutrition plan'), findsOneWidget);
  });

  testWidgets('Today shows unset targets, then the phase target', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    Future<void> pumpToday() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TrainingDashboard(
              database: db,
              openSettings: () async {},
              openTraining: () async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpToday();
    expect(find.text('No target set — set one'), findsOneWidget);
    expect(find.textContaining('/ 0 kcal'), findsNothing);
    WellnessRepository(db).applyPlan(bulkPhase(kcal: 2345), now: today);
    await pumpToday();
    expect(find.textContaining('/ 2345 kcal'), findsOneWidget);
    expect(find.text('No target set — set one'), findsNothing);
  });
}
