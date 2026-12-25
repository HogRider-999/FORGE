import '../../../infrastructure/forge_database.dart';

/// Progressive-overload suggestion + personal-record maths.
///
/// Pure functions over already-logged sets: no storage, no schema.
/// A suggestion is exactly that — a starting point the user can ignore
/// or edit — never a prescription, and nothing is applied automatically.

enum ProgressionKind {
  /// Every working set at the top load reached the top of the rep range:
  /// add one load step and drop back to the bottom of the range.
  addLoad,

  /// Same load, aim for one more rep than the weakest set last time.
  addRep,

  /// Last time fell short of the range (or hit failure): repeat the load.
  hold,
}

class ProgressionSuggestion {
  const ProgressionSuggestion({
    required this.kind,
    required this.loadKg,
    required this.repetitions,
    required this.basisLoadKg,
    required this.basisRepetitions,
  });

  final ProgressionKind kind;

  /// Suggested load; null for bodyweight work.
  final double? loadKg;
  final int repetitions;

  /// Heaviest completed load last time and the reps done at that load,
  /// weakest first — the evidence the suggestion is based on.
  final double? basisLoadKg;
  final List<int> basisRepetitions;
}

/// Suggests the next load/reps from the most recent finished session's
/// completed, non-warm-up [lastSets] for one exercise.
///
/// Returns null when there is nothing usable to base a suggestion on
/// (no completed sets, or sets without reps). Assisted work is excluded
/// by the caller: there, more load means *less* effort.
ProgressionSuggestion? suggestNext({
  required List<WorkoutSet> lastSets,
  int? targetRepsMin,
  int? targetRepsMax,
  double loadStepKg = 2.5,
}) {
  final usable = [
    for (final s in lastSets)
      if (s.completed &&
          s.type != TrainingSetType.warmup &&
          s.repetitions != null &&
          s.repetitions! > 0)
        s,
  ];
  if (usable.isEmpty) return null;

  final loads = [
    for (final s in usable)
      if (s.loadKg != null && s.loadKg! > 0) s.loadKg!,
  ];
  final basisLoad = loads.isEmpty
      ? null
      : loads.reduce((a, b) => a > b ? a : b);
  // Only the sets at the top load decide progression; lighter back-off
  // sets hitting high reps should not push the top load up.
  final basis = [
    for (final s in usable)
      if (basisLoad == null || s.loadKg == basisLoad) s,
  ];
  final basisReps = [for (final s in basis) s.repetitions!]..sort();
  final weakest = basisReps.first;
  final strained = basis.any((s) => s.failure || (s.rpe ?? 0) >= 10);

  final top = targetRepsMax ?? targetRepsMin;
  final bottom = targetRepsMin ?? targetRepsMax;

  ProgressionSuggestion make(ProgressionKind kind, double? load, int reps) =>
      ProgressionSuggestion(
        kind: kind,
        loadKg: load,
        repetitions: reps,
        basisLoadKg: basisLoad,
        basisRepetitions: basisReps,
      );

  if (strained) {
    // Hit failure / RPE 10 last time: repeat, don't pile on.
    return make(ProgressionKind.hold, basisLoad, bottom ?? weakest);
  }
  if (top == null) {
    // No rep target to judge against: the smallest honest step is
    // one more rep at the same load.
    return make(ProgressionKind.addRep, basisLoad, weakest + 1);
  }
  if (weakest >= top) {
    if (basisLoad == null) {
      // Bodyweight at the top of the range: keep adding reps.
      return make(ProgressionKind.addRep, null, weakest + 1);
    }
    return make(ProgressionKind.addLoad, basisLoad + loadStepKg, bottom ?? top);
  }
  if (bottom != null && weakest < bottom) {
    return make(ProgressionKind.hold, basisLoad, bottom);
  }
  final aim = weakest + 1 > top ? top : weakest + 1;
  return make(ProgressionKind.addRep, basisLoad, aim);
}

/// One completed weighted set, as PR maths sees it.
class PrEvent {
  const PrEvent(this.at, this.loadKg, this.repetitions);
  final DateTime at;
  final double loadKg;
  final int repetitions;

  /// Heavier wins; at the same load, more reps wins.
  bool beats(PrEvent other) =>
      loadKg > other.loadKg ||
      (loadKg == other.loadKg && repetitions > other.repetitions);

  bool sameAs(PrEvent other) =>
      loadKg == other.loadKg && repetitions == other.repetitions;
}

enum PrProximity {
  /// Not close, or no record to compare against yet.
  none,

  /// Within one load step of the record (or same load, fewer reps).
  near,

  /// Exactly the record load and reps.
  matched,

  /// Beats the record.
  newRecord,
}

PrProximity prProximity({
  required double? loadKg,
  required int? repetitions,
  required PrEvent? record,
  double loadStepKg = 2.5,
}) {
  if (record == null ||
      loadKg == null ||
      loadKg <= 0 ||
      repetitions == null ||
      repetitions <= 0) {
    return PrProximity.none;
  }
  final candidate = PrEvent(record.at, loadKg, repetitions);
  if (candidate.beats(record)) return PrProximity.newRecord;
  if (candidate.sameAs(record)) return PrProximity.matched;
  if (loadKg >= record.loadKg - loadStepKg) return PrProximity.near;
  return PrProximity.none;
}

/// The record-breaking sets from [events] (any order), oldest first.
/// The first-ever set is included as the initial record.
List<PrEvent> prHistory(List<PrEvent> events) {
  final sorted = [...events]..sort((a, b) => a.at.compareTo(b.at));
  final breaks = <PrEvent>[];
  PrEvent? best;
  for (final e in sorted) {
    if (best == null || e.beats(best)) {
      breaks.add(e);
      best = e;
    }
  }
  return breaks;
}

PrEvent? bestRecord(List<PrEvent> events) {
  PrEvent? best;
  for (final e in events) {
    if (best == null || e.beats(best)) best = e;
  }
  return best;
}

/// What the workout / program screens need about one exercise's past:
/// the last finished session's completed working sets (for the
/// suggestion) and the all-time best weighted set (for PR marking).
class ExerciseHistory {
  const ExerciseHistory({required this.lastSets, required this.record});
  final List<WorkoutSet> lastSets;
  final PrEvent? record;
}

ExerciseHistory exerciseHistory(WorkoutRepository workouts, String exerciseId) {
  List<WorkoutSet>? lastSets;
  final events = <PrEvent>[];
  // history() is newest first, so the first session containing the
  // exercise with completed working sets is the basis for "last time".
  for (final session in workouts.history()) {
    for (final e in workouts.exercises(session.id)) {
      if (e.exerciseId != exerciseId) continue;
      final sets = workouts.sets(e.id);
      final working = [
        for (final s in sets)
          if (s.completed && s.type != TrainingSetType.warmup) s,
      ];
      if (lastSets == null && working.isNotEmpty) lastSets = working;
      if (e.measurement != ExerciseMeasurement.loadReps) continue;
      for (final s in working) {
        if (s.loadKg != null &&
            s.loadKg! > 0 &&
            s.repetitions != null &&
            s.repetitions! > 0) {
          events.add(PrEvent(session.startedAt, s.loadKg!, s.repetitions!));
        }
      }
    }
  }
  return ExerciseHistory(
    lastSets: lastSets ?? const [],
    record: bestRecord(events),
  );
}
