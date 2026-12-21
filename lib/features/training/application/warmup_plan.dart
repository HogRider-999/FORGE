class WarmupStep {
  const WarmupStep(this.percent, this.reps);
  final int percent, reps;
}

class WarmupLoad {
  const WarmupLoad(this.percent, this.kg, this.reps);
  final int percent, reps;
  final double kg;
}

const warmupProfiles = <String, List<WarmupStep>>{
  'Quick': [WarmupStep(50, 8), WarmupStep(75, 4)],
  'Standard': [WarmupStep(25, 10), WarmupStep(50, 6), WarmupStep(75, 3)],
  'Heavy ramp': [
    WarmupStep(25, 8),
    WarmupStep(50, 5),
    WarmupStep(75, 3),
    WarmupStep(95, 2),
  ],
  'HIT': [WarmupStep(50, 8), WarmupStep(75, 5)],
};
List<WarmupStep> parseWarmupSteps(String text) {
  final result = <WarmupStep>[];
  for (final line in text.trim().split(RegExp(r'[\n;]+'))) {
    final m = RegExp(r'^\s*(\d+)\s*%?\s*[xX×,:]\s*(\d+)\s*$').firstMatch(line);
    if (m == null) {
      throw const FormatException('Use percent x reps, one step per line.');
    }
    result.add(WarmupStep(int.parse(m.group(1)!), int.parse(m.group(2)!)));
  }
  return result;
}

List<WarmupLoad> calculateWarmup({
  required double workingKg,
  required double incrementKg,
  required double minimumKg,
  required List<WarmupStep> steps,
}) {
  if (!workingKg.isFinite ||
      workingKg <= 0 ||
      workingKg > 100000 ||
      !incrementKg.isFinite ||
      incrementKg < .01 ||
      incrementKg > 1000 ||
      !minimumKg.isFinite ||
      minimumKg < 0 ||
      minimumKg >= workingKg ||
      steps.isEmpty ||
      steps.length > 8) {
    throw ArgumentError(
      'Invalid weight, increment, minimum or number of steps',
    );
  }
  final output = <WarmupLoad>[];
  int lastPercent = 0;
  for (final step in steps) {
    if (step.percent <= lastPercent ||
        step.percent >= 100 ||
        step.reps < 1 ||
        step.reps > 30) {
      throw ArgumentError('Use increasing percentages 1–99 and 1–30 reps');
    }
    lastPercent = step.percent;
    final raw = workingKg * step.percent / 100;
    // Round downward on the actual equipment's minimum + increment grid.
    final kg = double.parse(
      (minimumKg +
              ((raw - minimumKg) / incrementKg + 1e-9).floor().clamp(
                    0,
                    10000000,
                  ) *
                  incrementKg)
          .toStringAsFixed(6),
    );
    if (kg >= workingKg || output.any((x) => (x.kg - kg).abs() < 1e-6)) {
      continue;
    }
    output.add(WarmupLoad(step.percent, kg, step.reps));
  }
  return output;
}
