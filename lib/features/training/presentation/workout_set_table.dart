part of 'workout_page.dart';

class _WorkoutSetTable extends StatelessWidget {
  const _WorkoutSetTable({
    required this.sets,
    required this.measurement,
    required this.previous,
    required this.edit,
    required this.menu,
  });
  final List<WorkoutSet> sets;
  final ExerciseMeasurement measurement;
  final WorkoutSet? Function(int) previous;
  final ValueChanged<WorkoutSet> edit;
  final Widget Function(int, WorkoutSet) menu;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ForgeStrings.of(context);
    final load =
        measurement == ExerciseMeasurement.loadReps ||
        measurement == ExerciseMeasurement.assisted;
    final reps = load || measurement == ExerciseMeasurement.bodyweight;
    Widget row(List<Widget> values) => Row(
      children: [
        SizedBox(width: 28, child: values[0]),
        Expanded(flex: 2, child: values[1]),
        for (final field in values.skip(2).take(values.length - 4))
          Expanded(child: field),
        SizedBox(width: 24, child: values[values.length - 2]),
        SizedBox(width: 48, child: values.last),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: theme.colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: DefaultTextStyle(
              style: theme.textTheme.labelMedium!.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              child: row([
                const Text('#'),
                Text(s.previousColumn),
                if (load) Text(s.kgUnit),
                if (reps) Text(s.repsColumn),
                if (measurement == ExerciseMeasurement.time)
                  Text(s.secondsUnit),
                if (measurement == ExerciseMeasurement.distance)
                  Text(s.metersUnit),
                const SizedBox(),
                const SizedBox(),
              ]),
            ),
          ),
        ),
        for (final (i, set) in sets.indexed) ...[
          InkWell(
            onTap: () => edit(set),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: row([
                Text('${i + 1}', semanticsLabel: s.setLabel(i + 1)),
                if (previous(i) case final WorkoutSet prior)
                  Text(_setSummary(s, prior), style: theme.textTheme.bodySmall)
                else
                  Text('—', semanticsLabel: s.noPrevious),
                if (load) Text(set.loadKg?.toString() ?? '—'),
                if (reps) Text(set.repetitions?.toString() ?? '—'),
                if (measurement == ExerciseMeasurement.time)
                  Text(set.durationSeconds?.toString() ?? '—'),
                if (measurement == ExerciseMeasurement.distance)
                  Text(set.distanceMeters?.toString() ?? '—'),
                Icon(
                  set.completed
                      ? Icons.check_circle_outline
                      : Icons.circle_outlined,
                  color: set.completed
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                  semanticLabel: set.completed ? s.done : s.pending,
                  size: 20,
                ),
                menu(i, set),
              ]),
            ),
          ),
          const Divider(),
        ],
      ],
    );
  }
}
