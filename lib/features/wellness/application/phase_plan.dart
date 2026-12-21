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

class PhasePlan {
  final PhaseGoal goal;
  final DateTime start;
  final int weeks;
  final double initialKg, finalKg;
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
        finalKg <= 0) {
      throw ArgumentError('Invalid phase');
    }
    if (rate != null && weeksAtRate(initialKg, finalKg, rate!) != weeks) {
      throw ArgumentError('Inconsistent weekly rate');
    }
    final change = finalKg - initialKg;
    if (switch (goal) {
      PhaseGoal.bulk => change <= 0,
      PhaseGoal.cut => change >= 0,
      PhaseGoal.maintain => change != 0,
    }) {
      throw ArgumentError('Goal and weight disagree');
    }
  }
  static DateTime _date(DateTime d) => DateTime.utc(d.year, d.month, d.day);
  DateTime get end => start.add(Duration(days: weeks * 7 - 1));
  double targetAt(int week) {
    RangeError.checkValueInInterval(week, 0, weeks);
    if (week == weeks) return finalKg;
    if (rate != null) {
      return initialKg + rate! * week;
    }
    return initialKg + (finalKg - initialKg) * (week / weeks);
  }

  List<PhaseWeek> schedule({
    required DateTime today,
    required Map<DateTime, double> dailyKg,
  }) {
    final now = _date(today);
    final logs = <DateTime, double>{};
    for (final e in dailyKg.entries) {
      final d = _date(e.key);
      if (!d.isBefore(start) &&
          !d.isAfter(now) &&
          !d.isAfter(end) &&
          e.value.isFinite &&
          e.value > 0) {
        logs[d] = e.value;
      }
    }
    return List.generate(weeks, (i) {
      final first = start.add(Duration(days: 7 * i));
      final last = first.add(const Duration(days: 6));
      var count = 0;
      double sum = 0;
      for (var j = 0; j < 7; j++) {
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

int weeksAtRate(double start, double end, double rate) {
  final duration = (end - start) / rate;
  if (!duration.isFinite ||
      !rate.isFinite ||
      duration <= 0 ||
      duration > 104 + 1e-10) {
    throw ArgumentError('Invalid rate');
  }
  return (duration - 1e-10).ceil().clamp(1, 104);
}
