import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/wellness/application/phase_plan.dart';
import 'package:forge/features/wellness/data/weekly_plan.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  boundaryTests();
  test('Corrupt nutrition preferences cannot pass restore validation', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    for (final key in [
      'nutrition_phases_v1',
      'meal_templates_v1',
      'nutrition_draft_v1',
    ]) {
      db.setPreference(key, '[{}]');
      expect(
        () => const BackupValidator().validate(
          BackupExporter(db).export(createdAt: DateTime.now()),
        ),
        throwsFormatException,
      );
      db.setPreference(key, key == 'nutrition_draft_v1' ? '' : '[]');
    }
  });

  const a = NutritionTargets(2000, 100, 220, 70),
      b = NutritionTargets(2200, 115, 250, 75);
  final start = DateTime(2028, 2, 23, 23);
  final plan = WeeklyPlan(
    PhasePlan(
      goal: PhaseGoal.bulk,
      start: start,
      weeks: 2,
      initialKg: 60,
      finalKg: 61,
    ),
    [a, a],
  );
  test('Calendar boundaries, legacy fallback, locked history, revisions, handoff and backup', () async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    expect(repo.targetsForDay(start), isNull);
    repo.saveTargets(b);
    repo.applyPlan(plan, now: start);
    repo.applyPlan(plan, now: start);
    expect(repo.versions, hasLength(1));
    expect(repo.targetsForDay(DateTime(2028, 2, 22))!.kcal, b.kcal);
    db.setPreference('selected_training_program', 'different');
    final leap = DateTime(2028, 2, 29, 23, 59);
    expect(
      () => repo.applyPlan(plan.revise([b, b]), replacing: plan, now: leap),
      throwsStateError,
    );
    repo.applyPlan(plan.revise([a, b]), replacing: plan, now: leap);
    expect(repo.targetsForDay(leap)!.kcal, a.kcal);
    expect(repo.targetsForDay(DateTime(2028, 3))!.kcal, b.kcal);
    WeeklyPlan next(int day) => WeeklyPlan(
      PhasePlan(
        goal: PhaseGoal.maintain,
        start: DateTime(2028, 3, day),
        weeks: 1,
        initialKg: 61,
        finalKg: 61,
      ),
      [a],
    );
    expect(() => repo.applyPlan(next(7)), throwsStateError);
    repo.applyPlan(next(8));
    expect(repo.versions, hasLength(3));
    expect(repo.targetsForDay(DateTime(2028, 3, 14))!.kcal, a.kcal);
    expect(repo.targetsForDay(DateTime(2028, 3, 15))!.kcal, b.kcal);
    final dir = await Directory.systemTemp.createTemp('phase_restore');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/restore.sqlite';
    final restored = ForgeDatabase.open(path);
    await BackupRestorer(restored).replace(
      BackupExporter(db).export(createdAt: start),
      confirmed: true,
      safetyDirectory: dir,
      now: start,
    );
    restored.close();
    final reopened = ForgeDatabase.open(path);
    addTearDown(reopened.close);
    expect(WellnessRepository(reopened).versions, hasLength(3));
    expect(WellnessRepository(reopened).targetsForDay(leap)!.kcal, 2000);
    LocalAccount(
      reopened,
    ).reset(confirmed: true, catalogPath: '${dir.path}/empty.sqlite', zh: true);
    expect(WellnessRepository(reopened).plans, isEmpty);
  });
  test('Signed rate rounds up and clamps final partial change', () {
    expect(weeksAtRate(60, 61, .3), 4);
    final p = PhasePlan(
      goal: PhaseGoal.bulk,
      start: start,
      weeks: 4,
      initialKg: 60,
      finalKg: 61,
      rate: .3,
    );
    expect(p.targetAt(3), closeTo(60.9, .001));
    expect(p.targetAt(4), 61);
    for (final rate in [0.0, -.1, double.nan, double.infinity, .0001]) {
      expect(() => weeksAtRate(60, 61, rate), throwsArgumentError);
    }
  });
  for (final width in [320.0, 360.0, 390.0, 430.0]) {
    testWidgets('Skip and resume, explicit apply at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 740);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final repo = WellnessRepository(db);
      repo.saveTargets(a);
      final date = DateTime.now();
      repo.saveMetrics(dayKey(date), {'weight': 62.0});
      await tester.pumpWidget(
        MaterialApp(
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(1.6)),
            child: child!,
          ),
          home: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  c,
                  MaterialPageRoute<void>(
                    builder: (_) => PlanEditor(repo: repo, day: date),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      Future<void> tap(String label) async {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tap('Open');
      await tap('Next');
      await tap('Skip & save draft');
      expect(repo.plans, isEmpty);
      await tap('Open');
      for (int i = 0; i < 3; i++) {
        await tap('Next');
      }
      expect(repo.plans, isEmpty);
      await tap('Apply plan');
      expect(repo.plans.single.targets.length, 12);
      expect(repo.targetsForDay(date)!.kcal, a.kcal);
      expect(tester.takeException(), isNull);
    });
  }
}

void boundaryTests() {
  const a = NutritionTargets(2000, 100, 220, 70);
  WeeklyPlan make(DateTime start, int weeks, {DateTime? through}) => WeeklyPlan(
    PhasePlan(
      goal: PhaseGoal.maintain,
      start: start,
      weeks: weeks,
      initialKg: 60,
      finalKg: 60,
    ),
    List.filled(weeks, a),
    through: through,
  );

  test('Through is a calendar day; index floors before the start', () {
    final p = make(
      DateTime(2028, 2, 23),
      2,
      through: DateTime(2028, 3, 1, 1), // early morning still counts Mar 1
    );
    expect(p.end, DateTime.utc(2028, 3, 1));
    expect(p.contains(DateTime(2028, 3, 1, 23, 59)), isTrue);
    expect(p.contains(DateTime(2028, 3, 2)), isFalse);
    expect(p.toJson()['end'], '2028-03-01');
    final late = make(
      DateTime(2028, 2, 23),
      2,
      through: DateTime(2028, 3, 1, 23, 59),
    );
    expect(late.end, p.end);

    expect(p.index(DateTime(2028, 2, 22)), -1);
    expect(p.index(DateTime(2028, 2, 16)), -1);
    expect(p.index(DateTime(2028, 2, 15)), -2);
    expect(p.index(DateTime(2028, 2, 23)), 0);
    expect(p.index(DateTime(2028, 2, 29)), 0);
    expect(p.index(DateTime(2028, 3, 1)), 1);

    // Invalid termination / target rows are rejected.
    expect(
      () => make(DateTime(2028, 2, 23), 2, through: DateTime(2028, 2, 22)),
      throwsArgumentError,
    );
    expect(
      () => make(DateTime(2028, 2, 23), 2, through: DateTime(2028, 3, 8)),
      throwsArgumentError, // nominal end is Mar 7
    );
    expect(
      () => WeeklyPlan(
        PhasePlan(
          goal: PhaseGoal.maintain,
          start: DateTime(2028, 2, 23),
          weeks: 2,
          initialKg: 60,
          finalKg: 60,
        ),
        [a],
      ),
      throwsArgumentError,
    );
  });

  test('Overlap uses the terminated end, freeing later days', () {
    final terminated = make(
      DateTime(2028, 2, 23),
      4, // nominal end Mar 21
      through: DateTime(2028, 3, 1),
    );
    expect(terminated.phase.end, DateTime.utc(2028, 3, 21));
    expect(terminated.overlaps(make(DateTime(2028, 3, 1), 1)), isTrue);
    expect(terminated.overlaps(make(DateTime(2028, 3, 2), 1)), isFalse);
    expect(
      make(
        DateTime(2028, 3, 2),
        1,
      ).overlapsAny([make(DateTime(2028, 1, 1), 1), terminated]),
      isFalse,
    );
    expect(make(DateTime(2028, 2, 29), 1).overlapsAny([terminated]), isTrue);

    // applyPlan enforces the same rule and leaves versions untouched on
    // rejection; the freed day after termination accepts the next phase.
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    repo.applyPlan(terminated, now: DateTime(2028, 2, 23));
    expect(
      () => repo.applyPlan(
        make(DateTime(2028, 3, 1), 1),
        now: DateTime(2028, 2, 23),
      ),
      throwsStateError,
    );
    expect(repo.versions, hasLength(1));
    repo.applyPlan(make(DateTime(2028, 3, 2), 1), now: DateTime(2028, 2, 23));
    expect(repo.plans, hasLength(2));
    expect(repo.targetsForDay(DateTime(2028, 3, 2))!.kcal, a.kcal);
  });

  test('WeeklyPlan.schedule truncates graph data at termination', () {
    final p = make(DateTime(2026, 12, 28), 4, through: DateTime(2027, 1, 6));
    final rows = p.schedule(
      today: DateTime(2027, 2, 1),
      dailyKg: {
        DateTime(2027, 1, 4): 60.0,
        DateTime(2027, 1, 5): 61.0,
        DateTime(2027, 1, 6): 62.0,
        DateTime(2027, 1, 7): 99.0, // after termination: excluded
        DateTime(2027, 1, 20): 99.0,
      },
    );
    expect(rows, hasLength(2));
    expect(rows.first.averageKg, isNull); // missing week stays a gap
    expect(rows.first.deltaKg, isNull);
    expect(rows.last.end, DateTime.utc(2027, 1, 6));
    expect(rows.last.samples, 3);
    expect(rows.last.averageKg, closeTo(61, 1e-9));
    expect(rows.last.deltaKg, closeTo(1, 1e-9)); // maintain target 60
  });
}
