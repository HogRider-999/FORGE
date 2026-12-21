import 'package:forge/features/wellness/application/phase_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void check(bool ok, String message) {
  if (!ok) throw StateError(message);
}

void main() {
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
