/// Body-weight trend from daily readings, oldest first.
///
/// A single morning reading swings with water and food, so the trend
/// compares the average of the most recent 7 days with the 7 days
/// before them. Only logged days count — a missing day is never a 0 —
/// and an average needs at least 2 readings, so one weigh-in is never
/// dressed up as an "average".
typedef WeightTrend = ({
  double? recentAverage,
  int recentCount,
  double? priorAverage,
  int priorCount,
  double? change,
});

WeightTrend computeWeightTrend(List<double?> last14Days) {
  assert(last14Days.length <= 14);
  final split = last14Days.length > 7 ? last14Days.length - 7 : 0;
  (double?, int) average(List<double?> rows) {
    final logged = [for (final w in rows) ?w];
    if (logged.length < 2) return (null, logged.length);
    return (logged.fold(0.0, (a, b) => a + b) / logged.length, logged.length);
  }

  final (recent, recentCount) = average(last14Days.sublist(split));
  final (prior, priorCount) = average(last14Days.sublist(0, split));
  return (
    recentAverage: recent,
    recentCount: recentCount,
    priorAverage: prior,
    priorCount: priorCount,
    change: recent != null && prior != null ? recent - prior : null,
  );
}
