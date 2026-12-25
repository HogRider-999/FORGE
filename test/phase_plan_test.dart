import 'package:forge/features/wellness/application/phase_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

void main() {
  directionAndBoundsTests();
  derivationTests();
  dateAndScheduleTests();
  test('Phase reference calculations', () {
    final start = DateTime(2026, 12, 28);
    PhasePlan make(PhaseGoal g, double kg, [int n = 2]) =>
        PhasePlan(goal: g, start: start, weeks: n, initialKg: 60, finalKg: kg);
    final p = make(PhaseGoal.bulk, 62);
    final log = {
      start: 60.0,
      DateTime(2026, 12, 28, 15): 60.2,
      DateTime(2026, 12, 30): 60.4,
      DateTime(2027, 1, 7): 61.0,
    };
    final weeks = p.schedule(today: DateTime(2027, 1, 4), dailyKg: log);
    check(
      weeks.first.samples == 2 && (weeks.first.averageKg! - 60.3).abs() < 1e-7,
      'daily average',
    );
    check(
      weeks.last.current &&
          weeks.last.averageKg == null &&
          weeks.last.samples == 0,
      'missing/future',
    );
    check(
      weeks.first.end == DateTime.utc(2027, 1, 3) &&
          p.end == DateTime.utc(2027, 1, 10),
      'dates',
    );
    check(
      p.targetAt(1) == 61 && p.targetAt(2) == 62 && p.targetAt(0) == 60,
      'bulk',
    );
    check(make(PhaseGoal.cut, 58).targetAt(1) == 59, 'cut');
    check(make(PhaseGoal.maintain, 60, 104).targetAt(104) == 60, 'maintain');
    for (final d in [DateTime(2026, 12, 27), DateTime(2027, 1, 11)]) {
      check(
        !p.schedule(today: d, dailyKg: log).any((e) => e.current),
        'outside',
      );
    }
    for (final f in [
      () => make(PhaseGoal.bulk, 58),
      () => make(PhaseGoal.cut, double.nan),
      () => make(PhaseGoal.maintain, 60, 0),
    ]) {
      try {
        f();
        throw StateError('accepted invalid input');
      } on ArgumentError {
        continue;
      }
    }
  });
}

PhasePlan plan(
  PhaseGoal goal,
  double from,
  double to, {
  int weeks = 4,
  double? rate,
  DateTime? start,
}) => PhasePlan(
  goal: goal,
  start: start ?? DateTime(2026, 12, 28),
  weeks: weeks,
  initialKg: from,
  finalKg: to,
  rate: rate,
);

void directionAndBoundsTests() {
  test('Direction: bulk up, cut down, maintain exactly flat', () {
    expect(plan(PhaseGoal.bulk, 60, 62).finalKg, 62);
    expect(plan(PhaseGoal.cut, 62, 60).finalKg, 60);
    expect(plan(PhaseGoal.maintain, 60, 60).finalKg, 60);
    for (final make in [
      () => plan(PhaseGoal.bulk, 60, 60),
      () => plan(PhaseGoal.bulk, 60, 59.9),
      () => plan(PhaseGoal.cut, 60, 60),
      () => plan(PhaseGoal.cut, 60, 60.1),
      () => plan(PhaseGoal.maintain, 60, 60.1),
      () => plan(PhaseGoal.maintain, 60, 59.9),
    ]) {
      expect(make, throwsArgumentError);
    }
    expect(phaseDirectionMatches(PhaseGoal.bulk, 60, 61), isTrue);
    expect(phaseDirectionMatches(PhaseGoal.bulk, 60, 60), isFalse);
    expect(phaseDirectionMatches(PhaseGoal.cut, 60, 59), isTrue);
    expect(phaseDirectionMatches(PhaseGoal.maintain, 60, 60), isTrue);
    expect(phaseDirectionMatches(PhaseGoal.maintain, 60, double.nan), isFalse);
  });

  test('Weeks 1..104 and positive finite weights only', () {
    expect(plan(PhaseGoal.bulk, 60, 61, weeks: 1).weeks, 1);
    expect(plan(PhaseGoal.bulk, 60, 61, weeks: 104).weeks, 104);
    for (final weeks in [0, -1, 105, 1000]) {
      expect(
        () => plan(PhaseGoal.bulk, 60, 61, weeks: weeks),
        throwsArgumentError,
      );
    }
    for (final bad in [0.0, -60.0, double.nan, double.infinity]) {
      expect(() => plan(PhaseGoal.bulk, bad, 61), throwsArgumentError);
      expect(() => plan(PhaseGoal.bulk, 60, bad), throwsArgumentError);
      expect(() => plan(PhaseGoal.maintain, bad, bad), throwsArgumentError);
    }
  });

  test('Zero, non-finite, wrong-sign and inconsistent rates rejected', () {
    for (final rate in [0.0, -0.25, double.nan, double.infinity]) {
      expect(
        () => plan(PhaseGoal.bulk, 60, 61, rate: rate),
        throwsArgumentError,
      );
    }
    expect(() => plan(PhaseGoal.cut, 61, 60, rate: 0.25), throwsArgumentError);
    // Rate implies 4 weeks (ceil(1 / 0.3)); claiming 3 or 5 is inconsistent.
    expect(
      () => plan(PhaseGoal.bulk, 60, 61, weeks: 3, rate: 0.3),
      throwsArgumentError,
    );
    expect(
      () => plan(PhaseGoal.bulk, 60, 61, weeks: 5, rate: 0.3),
      throwsArgumentError,
    );
    // Maintain needs no rate; supplying one (even zero) is rejected.
    expect(
      () => plan(PhaseGoal.maintain, 60, 60, rate: 0),
      throwsArgumentError,
    );
    expect(
      () => plan(PhaseGoal.maintain, 60, 60, rate: 0.1),
      throwsArgumentError,
    );
  });
}

void derivationTests() {
  test('End + rate derives weeks, final week truncated exactly to end', () {
    expect(weeksAtRate(60, 63, 0.3), 10); // exact division
    expect(weeksAtRate(60, 61, 0.3), 4); // ceil(3.33..)
    expect(weeksAtRate(70, 68, -0.3), 7); // ceil(6.66..)
    expect(weeksAtRate(60, 61, 2), 1); // rate larger than the change
    expect(weeksAtRate(60, 70.4, 0.1), 104); // upper bound inclusive
    final bulk = plan(PhaseGoal.bulk, 60, 61, weeks: 4, rate: 0.3);
    expect(bulk.targetAt(1), closeTo(60.3, 1e-9));
    expect(bulk.targetAt(3), closeTo(60.9, 1e-9));
    expect(bulk.targetAt(4), 61); // not 61.2: truncated onto the end
    final cut = plan(PhaseGoal.cut, 70, 68, weeks: 7, rate: -0.3);
    expect(cut.targetAt(6), closeTo(68.2, 1e-9));
    expect(cut.targetAt(7), 68);
  });

  test('weeksAtRate rejects invalid weights, rates and durations', () {
    for (final args in [
      (0.0, 61.0, 0.3),
      (-60.0, 61.0, 0.3),
      (double.nan, 61.0, 0.3),
      (60.0, 0.0, 0.3),
      (60.0, double.nan, 0.3),
      (60.0, double.infinity, 0.3),
      (60.0, 61.0, 0.0),
      (60.0, 61.0, double.nan),
      (60.0, 61.0, double.infinity),
      (60.0, 61.0, -0.3), // wrong sign
      (61.0, 60.0, 0.3), // wrong sign
      (60.0, 60.0, 0.3), // maintain: weeks, not rate
      (60.0, 60.0, 0.0),
      (60.0, 70.5, 0.1), // 105 weeks
      (60.0, 61.0, 0.001), // 1000 weeks
    ]) {
      expect(
        () => weeksAtRate(args.$1, args.$2, args.$3),
        throwsArgumentError,
        reason: '$args',
      );
    }
  });

  test('Weeks + rate derives the end weight', () {
    expect(finalKgAtRate(60, 12, 0.25), 63);
    expect(finalKgAtRate(70, 10, -0.4), closeTo(66, 1e-9));
    expect(finalKgAtRate(60, 1, 0.5), 60.5);
    expect(finalKgAtRate(60, 104, 0.1), closeTo(70.4, 1e-9));
    // Round trip: the derived end constructs a consistent rated plan.
    final end = finalKgAtRate(60, 12, 0.3);
    final p = plan(PhaseGoal.bulk, 60, end, weeks: 12, rate: 0.3);
    expect(p.targetAt(12), end);
    expect(weeksAtRate(60, end, 0.3), 12);
    for (final make in [
      () => finalKgAtRate(60, 0, 0.3),
      () => finalKgAtRate(60, 105, 0.3),
      () => finalKgAtRate(60, 12, 0),
      () => finalKgAtRate(60, 12, double.nan),
      () => finalKgAtRate(60, 12, double.infinity),
      () => finalKgAtRate(0, 12, 0.3),
      () => finalKgAtRate(double.nan, 12, 0.3),
      () => finalKgAtRate(60, 12, -5), // derived end exactly 0
      () => finalKgAtRate(60, 12, -6), // derived end negative
      () => finalKgAtRate(60, 104, 1e308), // derived end overflows
    ]) {
      expect(make, throwsArgumentError);
    }
  });

  test('End + weeks target line T(k) = S + (E - S) * k / N, exact ends', () {
    final bulk = plan(PhaseGoal.bulk, 60, 67, weeks: 7);
    for (var k = 0; k <= 7; k++) {
      expect(bulk.targetAt(k), closeTo(60 + k, 1e-9));
    }
    final cut = plan(PhaseGoal.cut, 70, 63, weeks: 7);
    expect(cut.targetAt(0), 70);
    expect(cut.targetAt(3), closeTo(67, 1e-9));
    expect(cut.targetAt(7), 63);
    final flat = plan(PhaseGoal.maintain, 60.5, 60.5, weeks: 104);
    expect(flat.targetAt(0), 60.5);
    expect(flat.targetAt(52), 60.5);
    expect(flat.targetAt(104), 60.5);
    // Awkward decimals: endpoints are returned exactly, not recomputed.
    final odd = plan(PhaseGoal.bulk, 60.1, 63.7, weeks: 7);
    expect(odd.targetAt(0), 60.1);
    expect(odd.targetAt(7), 63.7);
    expect(() => bulk.targetAt(-1), throwsRangeError);
    expect(() => bulk.targetAt(8), throwsRangeError);
  });
}

void dateAndScheduleTests() {
  test('Date contract: 1 week, 104 weeks, across the new year', () {
    final one = plan(PhaseGoal.bulk, 60, 61, weeks: 1);
    expect(one.end, DateTime.utc(2027, 1, 3)); // 2026-12-28 + 6 days
    final rows = one.schedule(today: DateTime(2026, 12, 28), dailyKg: {});
    expect(rows.single.start, DateTime.utc(2026, 12, 28));
    expect(rows.single.end, DateTime.utc(2027, 1, 3));
    expect(rows.single.current, isTrue);

    final longest = plan(PhaseGoal.maintain, 60, 60, weeks: 104);
    expect(longest.end, DateTime.utc(2028, 12, 24)); // start + 104*7 - 1

    final crossYear = plan(
      PhaseGoal.cut,
      70,
      68,
      weeks: 2,
      start: DateTime(2026, 12, 30, 23, 59),
    );
    expect(crossYear.start, DateTime.utc(2026, 12, 30));
    expect(crossYear.end, DateTime.utc(2027, 1, 12));
    final weeks = crossYear.schedule(today: DateTime(2027, 1, 20), dailyKg: {});
    expect(weeks[0].start, DateTime.utc(2026, 12, 30));
    expect(weeks[0].end, DateTime.utc(2027, 1, 5));
    expect(weeks[1].start, DateTime.utc(2027, 1, 6));
    expect(weeks[1].end, DateTime.utc(2027, 1, 12));
    expect(weeks.any((w) => w.current), isFalse);
  });

  test('Weekly average: distinct days, null gaps, delta, provisional n/7', () {
    final p = plan(PhaseGoal.bulk, 60, 62, weeks: 3);
    final rows = p.schedule(
      today: DateTime(2027, 1, 6), // Wednesday of week 2
      dailyKg: {
        DateTime(2026, 12, 28, 8): 60.0,
        DateTime(2026, 12, 28, 21): 60.7, // same day: last valid wins, n=1
        DateTime(2026, 12, 30): 61.3,
        DateTime(2026, 12, 31): double.nan, // invalid days never count
        DateTime(2027, 1, 1): 0,
        DateTime(2027, 1, 2): -61,
        DateTime(2027, 1, 3): double.infinity,
        // Week 2 (Jan 4-10): two days so far; Jan 9 is still future.
        DateTime(2027, 1, 4): 61.0,
        DateTime(2027, 1, 6): 61.6,
        DateTime(2027, 1, 9): 99.0,
        // Week 3 is entirely future relative to today.
        DateTime(2027, 1, 12): 62.0,
        DateTime(2026, 12, 20): 55.0, // before the phase
      },
    );
    expect(rows[0].samples, 2);
    expect(rows[0].averageKg, closeTo(61.0, 1e-9)); // (60.7 + 61.3) / 2
    expect(rows[0].targetKg, closeTo(60 + 2 / 3, 1e-9));
    expect(rows[0].deltaKg, closeTo(61.0 - (60 + 2 / 3), 1e-9));
    expect(rows[0].provisional, isFalse);
    expect(rows[0].coverage, closeTo(2 / 7, 1e-9));

    expect(rows[1].current, isTrue);
    expect(rows[1].provisional, isTrue);
    expect(rows[1].samples, 2);
    expect(rows[1].averageKg, closeTo(61.3, 1e-9));
    expect(rows[1].deltaKg, closeTo(61.3 - (60 + 4 / 3), 1e-9));

    // Missing/future week: null average and delta (line breaks), n = 0.
    expect(rows[2].averageKg, isNull);
    expect(rows[2].deltaKg, isNull);
    expect(rows[2].samples, 0);
    expect(rows[2].coverage, 0);
  });

  test('Early termination through truncates rows and the weekly average', () {
    final p = plan(PhaseGoal.bulk, 60, 64, weeks: 4);
    final logs = {
      for (var d = 0; d < 28; d++)
        DateTime(2026, 12, 28).add(Duration(days: d)): 60.0 + d,
    };
    // Terminate on day 10 (2027-01-06), inside week 2; today is later.
    final rows = p.schedule(
      today: DateTime(2027, 2, 1),
      dailyKg: logs,
      through: DateTime(2027, 1, 6, 23, 59),
    );
    expect(rows, hasLength(2));
    expect(rows[0].end, DateTime.utc(2027, 1, 3));
    expect(rows[0].samples, 7);
    expect(rows[1].start, DateTime.utc(2027, 1, 4));
    expect(rows[1].end, DateTime.utc(2027, 1, 6)); // truncated, not Jan 10
    expect(rows[1].samples, 3); // Jan 4, 5, 6 only
    expect(rows[1].averageKg, closeTo((67 + 68 + 69) / 3, 1e-9));
    expect(rows[1].current, isFalse); // today is past termination

    // Today on the termination day: the partial week is current/provisional.
    final onDay = p.schedule(
      today: DateTime(2027, 1, 6),
      dailyKg: logs,
      through: DateTime(2027, 1, 6),
    );
    expect(onDay[1].current, isTrue);
    expect(onDay[1].provisional, isTrue);
    expect(onDay[1].samples, 3);

    // Boundaries: through == start, == end of week 1, before start, and
    // after the nominal end (clamped to the full schedule).
    expect(
      p
          .schedule(
            today: DateTime(2027, 2, 1),
            dailyKg: logs,
            through: DateTime(2026, 12, 28),
          )
          .single
          .samples,
      1,
    );
    expect(
      p.schedule(
        today: DateTime(2027, 2, 1),
        dailyKg: logs,
        through: DateTime(2027, 1, 3),
      ),
      hasLength(1),
    );
    expect(
      p.schedule(
        today: DateTime(2027, 2, 1),
        dailyKg: logs,
        through: DateTime(2026, 12, 27),
      ),
      isEmpty,
    );
    final clamped = p.schedule(
      today: DateTime(2027, 2, 1),
      dailyKg: logs,
      through: DateTime(2027, 3, 1),
    );
    expect(clamped, hasLength(4));
    expect(clamped.last.end, p.end);
  });

  test('Overlap: inclusive days, adjacency is free, times ignored', () {
    DateTime d(int day, [int hour = 0]) => DateTime(2027, 3, day, hour);
    expect(phaseDateRangesOverlap(d(1), d(7), d(8), d(14)), isFalse);
    expect(phaseDateRangesOverlap(d(8), d(14), d(1), d(7)), isFalse);
    expect(phaseDateRangesOverlap(d(1), d(7), d(7), d(14)), isTrue);
    expect(phaseDateRangesOverlap(d(1), d(14), d(4), d(10)), isTrue);
    expect(phaseDateRangesOverlap(d(4), d(10), d(1), d(14)), isTrue);
    expect(phaseDateRangesOverlap(d(1), d(7), d(15), d(21)), isFalse);
    expect(phaseDateRangesOverlap(d(1), d(7, 23), d(8), d(14)), isFalse);
    expect(phaseDateRangesOverlap(d(1), d(7, 1), d(7, 23), d(14)), isTrue);
    expect(
      () => phaseDateRangesOverlap(d(7), d(1), d(8), d(14)),
      throwsArgumentError,
    );
    expect(
      () => phaseDateRangesOverlap(d(1), d(7), d(14), d(8)),
      throwsArgumentError,
    );
  });
}
