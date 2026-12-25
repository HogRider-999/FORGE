enum PhaseGoal { bulk, cut, maintain }

typedef PhaseWeek = ({
  int number,
  DateTime start,
  DateTime end,
  double targetKg,
  double? averageKg,
  int samples,
  bool current,
});

/// Derived readings for one scheduled week. Kept as an extension so the
/// [PhaseWeek] record shape (and every existing reader) is unchanged.
extension PhaseWeekStats on PhaseWeek {
  /// Actual(k) - T(k). Null when the week has no measured day: a missing
  /// week has no delta, it is never treated as 0 or interpolated.
  double? get deltaKg => averageKg == null ? null : averageKg! - targetKg;

  /// The current week is still accumulating days, so its average (n/7) is
  /// provisional until the week ends.
  bool get provisional => current;

  /// Fraction of the week's 7 days that have a measurement (n/7).
  double get coverage => samples / 7;
}

DateTime _date(DateTime d) => DateTime.utc(d.year, d.month, d.day);

/// Direction contract for the three modes, on positive finite weights:
/// bulk ends above the start, cut below it, maintain exactly at it.
bool phaseDirectionMatches(PhaseGoal goal, double initialKg, double finalKg) {
  if (!initialKg.isFinite ||
      !finalKg.isFinite ||
      initialKg <= 0 ||
      finalKg <= 0) {
    return false;
  }
  final change = finalKg - initialKg;
  return switch (goal) {
    PhaseGoal.bulk => change > 0,
    PhaseGoal.cut => change < 0,
    PhaseGoal.maintain => change == 0,
  };
}

/// Whether two inclusive calendar-date ranges share at least one day.
/// Adjacent ranges (one ends the day before the other starts) do not
/// overlap; sharing a single day does. Time-of-day is ignored.
bool phaseDateRangesOverlap(
  DateTime aStart,
  DateTime aEnd,
  DateTime bStart,
  DateTime bEnd,
) {
  final as = _date(aStart), ae = _date(aEnd);
  final bs = _date(bStart), be = _date(bEnd);
  if (ae.isBefore(as) || be.isBefore(bs)) {
    throw ArgumentError('Range ends before it starts');
  }
  return !ae.isBefore(bs) && !be.isBefore(as);
}

class PhasePlan {
  final PhaseGoal goal;
  final DateTime start;
  final int weeks;
  final double initialKg, finalKg;

  /// Signed weekly change (kg/week) when the plan was derived from a rate.
  /// Null for end+weeks plans and for maintain, which needs no rate; a
  /// zero or wrongly signed rate is rejected, never silently accepted.
  final double? rate;
  PhasePlan({
    required this.goal,
    required DateTime start,
    required this.weeks,
    required this.initialKg,
    required this.finalKg,
    this.rate,
  }) : start = _date(start) {
    if (weeks < 1 ||
        weeks > 104 ||
        !initialKg.isFinite ||
        !finalKg.isFinite ||
        initialKg <= 0 ||
        finalKg <= 0 ||
        !(finalKg - initialKg).isFinite) {
      throw ArgumentError('Invalid phase');
    }
    if (rate != null && weeksAtRate(initialKg, finalKg, rate!) != weeks) {
      throw ArgumentError('Inconsistent weekly rate');
    }
    if (!phaseDirectionMatches(goal, initialKg, finalKg)) {
      throw ArgumentError('Goal and weight disagree');
    }
  }

  /// Inclusive last day: start + weeks*7 - 1.
  DateTime get end => start.add(Duration(days: weeks * 7 - 1));

  /// Target line T(k) for k in 0..weeks. T(0) is exactly [initialKg] and
  /// T(weeks) exactly [finalKg]. Without a rate the line is the straight
  /// interpolation initial + (final - initial) * k / weeks; with a rate it
  /// steps by [rate] each week and the final partial week is truncated
  /// exactly onto [finalKg] instead of overshooting it.
  double targetAt(int week) {
    RangeError.checkValueInInterval(week, 0, weeks);
    if (week == weeks) return finalKg;
    if (rate != null) {
      return initialKg + rate! * week;
    }
    return initialKg + (finalKg - initialKg) * (week / weeks);
  }

  /// Weekly rows: week k covers start + 7(k-1) .. start + 7(k-1) + 6.
  ///
  /// Actual(k) is the mean of the distinct logged days inside the week
  /// (n = [PhaseWeek.samples]); a week with no logged day has a null
  /// average (never 0, never interpolated). Days after [today] never
  /// count, so future weeks stay null.
  ///
  /// [through] is an early-termination day: rows starting after it are
  /// dropped, the row containing it ends on it, and logged days after it
  /// are excluded from that row's average. A [through] before [start]
  /// yields no rows; one after [end] is clamped to [end].
  List<PhaseWeek> schedule({
    required DateTime today,
    required Map<DateTime, double> dailyKg,
    DateTime? through,
  }) {
    final now = _date(today);
    var limit = end;
    if (through != null) {
      final t = _date(through);
      if (t.isBefore(start)) return const [];
      if (t.isBefore(limit)) limit = t;
    }
    final logs = <DateTime, double>{};
    for (final e in dailyKg.entries) {
      final d = _date(e.key);
      if (!d.isBefore(start) &&
          !d.isAfter(now) &&
          !d.isAfter(limit) &&
          e.value.isFinite &&
          e.value > 0) {
        logs[d] = e.value;
      }
    }
    final rowCount = limit.difference(start).inDays ~/ 7 + 1;
    return List.generate(rowCount, (i) {
      final first = start.add(Duration(days: 7 * i));
      final nominalLast = first.add(const Duration(days: 6));
      final last = nominalLast.isAfter(limit) ? limit : nominalLast;
      var count = 0;
      double sum = 0;
      for (var j = 0; j <= last.difference(first).inDays; j++) {
        final kg = logs[first.add(Duration(days: j))];
        if (kg != null) {
          sum += kg;
          count++;
        }
      }
      return (
        number: i + 1,
        start: first,
        end: last,
        targetKg: targetAt(i + 1),
        averageKg: count == 0 ? null : sum / count,
        samples: count,
        current: !now.isBefore(first) && !now.isAfter(last),
      );
    }, growable: false);
  }
}

/// Weeks needed to go from [start] to [end] kg at signed [rate] kg/week:
/// N = ceil((end - start) / rate), so the last week is a partial step that
/// lands exactly on [end]. Rejects non-positive/non-finite weights, a zero,
/// non-finite or wrongly signed rate, end == start (maintain is specified
/// by weeks, not by a rate), and durations outside 1..104 weeks.
int weeksAtRate(double start, double end, double rate) {
  if (!start.isFinite ||
      !end.isFinite ||
      !rate.isFinite ||
      start <= 0 ||
      end <= 0 ||
      rate == 0) {
    throw ArgumentError('Invalid rate');
  }
  final change = end - start;
  final duration = change / rate;
  if (change == 0 ||
      !duration.isFinite ||
      duration <= 0 ||
      duration > 104 + 1e-10) {
    throw ArgumentError('Invalid rate');
  }
  return (duration - 1e-10).ceil().clamp(1, 104);
}

/// End weight derived from [weeks] at signed [rate] kg/week:
/// end = start + rate * weeks. Rejects weeks outside 1..104, a
/// non-positive/non-finite start, a zero or non-finite rate, and a derived
/// end that is not a positive finite weight. Maintain needs no rate: its
/// end is the start weight itself.
double finalKgAtRate(double start, int weeks, double rate) {
  if (weeks < 1 ||
      weeks > 104 ||
      !start.isFinite ||
      start <= 0 ||
      !rate.isFinite ||
      rate == 0) {
    throw ArgumentError('Invalid rate');
  }
  final result = start + rate * weeks;
  if (!result.isFinite || result <= 0) {
    throw ArgumentError('Invalid rate');
  }
  return result;
}
