import 'dart:convert';

import '../../../infrastructure/forge_database.dart';
import '../application/phase_plan.dart';

DateTime calendarDay(DateTime d) => DateTime.utc(d.year, d.month, d.day);
String dayKey(DateTime d) => WellnessRepository.dateKey(d);
List<double> valuesOf(NutritionTargets n) => [
  n.kcal,
  n.protein,
  n.carbs,
  n.fat,
];
NutritionTargets decodeTargets(List<dynamic> row) {
  final v = row.cast<num>().map((x) => x.toDouble()).toList();
  if (v.length != 4 ||
      v.any((e) => !e.isFinite || e < 0) ||
      v.first <= 0 ||
      v.first > 20000 ||
      v.skip(1).any((e) => e > 2000)) {
    throw const FormatException('Invalid targets');
  }
  return NutritionTargets(v[0], v[1], v[2], v[3]);
}

class WeeklyPlan {
  WeeklyPlan(
    this.phase,
    this.targets, {
    DateTime? through,
    this.inputs = const {},
    this.maintenance = const [],
  }) // [through] is an early-termination calendar day; normalize away any
    // time-of-day so contains()/overlap compare whole days, exactly as
    // phase.start is normalized. Targets keep all phase.weeks rows.
    : end = calendarDay(through ?? phase.end) {
    if (targets.length != phase.weeks ||
        end.isAfter(phase.end) ||
        end.isBefore(phase.start)) {
      throw ArgumentError('Invalid weeks');
    }
    for (final t in targets) {
      decodeTargets(valuesOf(t));
    }
  }
  final PhasePlan phase;

  /// Inclusive last day: phase.end, or the early-termination day.
  final DateTime end;
  final List<NutritionTargets> targets;
  final Map<String, String> inputs;
  final List<double> maintenance;

  /// Zero-based week index of [day] (floor division, so the day before
  /// the phase starts is -1, not 0). Callers gate on [contains] first.
  int index(DateTime day) {
    final days = calendarDay(day).difference(phase.start).inDays;
    return days >= 0 ? days ~/ 7 : -((-days + 6) ~/ 7);
  }

  bool contains(DateTime day) =>
      !calendarDay(day).isBefore(phase.start) && !calendarDay(day).isAfter(end);

  /// Inclusive-day overlap against another plan. Uses the (possibly
  /// early-terminated) [end], so days freed by terminating early can host
  /// the next phase; starting the day after [end] does not overlap.
  bool overlaps(WeeklyPlan other) =>
      phaseDateRangesOverlap(phase.start, end, other.phase.start, other.end);
  bool overlapsAny(Iterable<WeeklyPlan> existing) => existing.any(overlaps);

  /// Weekly target/actual rows truncated at [end], so an early-terminated
  /// plan's graph data never includes days after termination.
  List<PhaseWeek> schedule({
    required DateTime today,
    required Map<DateTime, double> dailyKg,
  }) => phase.schedule(today: today, dailyKg: dailyKg, through: end);
  Map<String, Object> toJson() => {
    'start': dayKey(phase.start),
    'end': dayKey(end),
    'goal': phase.goal.name,
    'weeks': phase.weeks,
    'from': phase.initialKg,
    'to': phase.finalKg,
    if (phase.rate != null) 'rate': phase.rate!,
    'targets': targets.map(valuesOf).toList(),
    'inputs': inputs,
    'maintenance': maintenance,
  };
  factory WeeklyPlan.read(Map<String, dynamic> json) => WeeklyPlan(
    PhasePlan(
      rate: (json['rate'] as num?)?.toDouble(),
      goal: PhaseGoal.values.byName(json['goal'] as String),
      start: DateTime.parse(json['start'] as String),
      weeks: json['weeks'] as int,
      initialKg: (json['from'] as num).toDouble(),
      finalKg: (json['to'] as num).toDouble(),
    ),
    (json['targets'] as List).map((e) => decodeTargets(e as List)).toList(),
    through: calendarDay(DateTime.parse(json['end'] as String)),
    inputs: Map<String, String>.from(json['inputs'] as Map),
    maintenance: (json['maintenance'] as List)
        .cast<num>()
        .map((e) => e.toDouble())
        .toList(),
  );
  WeeklyPlan revise(List<NutritionTargets> rows, {DateTime? until}) =>
      WeeklyPlan(
        phase,
        rows,
        through: until ?? end,
        inputs: inputs,
        maintenance: maintenance,
      );
}

extension Plans on WellnessRepository {
  static const key = 'nutrition_phases_v1';
  List<WeeklyPlan> get versions =>
      (jsonDecode(database.preference(key) ?? '[]') as List)
          .map((e) => WeeklyPlan.read(e as Map<String, dynamic>))
          .toList();
  List<WeeklyPlan> get plans =>
      ({for (final p in versions) p.phase.start: p}.values.toList()
        ..sort((a, b) => a.phase.start.compareTo(b.phase.start)));
  WeeklyPlan? planForDay(DateTime date) =>
      plans.where((p) => p.contains(date)).firstOrNull;
  NutritionTargets? targetsForDay(DateTime date) {
    final p = planForDay(date);
    return p == null ? targets : p.targets[p.index(date)];
  }

  void applyPlan(WeeklyPlan next, {WeeklyPlan? replacing, DateTime? now}) {
    final today = calendarDay(now ?? DateTime.now());
    final old = versions;
    final existing = plans
        .where((p) => p.phase.start == next.phase.start)
        .firstOrNull;
    if (existing != null && jsonEncode(existing) == jsonEncode(next)) {
      return;
    }
    if (replacing != null) {
      if (existing == null ||
          jsonEncode(existing) != jsonEncode(replacing) ||
          next.end.isBefore(today) ||
          next.end.isAfter(existing.end) ||
          next.phase.rate != existing.phase.rate ||
          next.phase.goal != existing.phase.goal ||
          next.phase.initialKg != existing.phase.initialKg ||
          next.phase.finalKg != existing.phase.finalKg ||
          next.phase.weeks != existing.phase.weeks) {
        throw StateError('Invalid revision');
      }
      for (var i = 0; i < existing.targets.length; i++) {
        if (existing.phase.start.add(Duration(days: i * 7)).isBefore(today) &&
            jsonEncode(valuesOf(existing.targets[i])) !=
                jsonEncode(valuesOf(next.targets[i]))) {
          throw StateError('Past week');
        }
      }
    } else if (next.overlapsAny(plans)) {
      throw StateError('Overlapping phases');
    }
    database.setPreferences({
      key: jsonEncode([...old, next]),
      'nutrition_draft_v1': '',
    });
  }

  Map<DateTime, double> weights(DateTime until) => {
    for (final r in history(limit: 100000))
      if (r['weight'] is num &&
          (r['weight'] as num) > 0 &&
          (r['day'] as String).compareTo(dayKey(until)) <= 0)
        DateTime.parse(r['day'] as String): (r['weight'] as num).toDouble(),
  };
}
