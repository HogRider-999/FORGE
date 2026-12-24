part of 'workout_page.dart';

class _WorkoutSetTable extends StatelessWidget {
  const _WorkoutSetTable({
    required this.sets,
    required this.measurement,
    required this.previous,
    required this.edit,
    required this.complete,
    required this.changeValue,
    required this.menu,
  });
  final List<WorkoutSet> sets;
  final ExerciseMeasurement measurement;
  final WorkoutSet? Function(int) previous;
  final ValueChanged<WorkoutSet> edit, complete;
  final void Function(WorkoutSet, String, num?) changeValue;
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
        Expanded(flex: 3, child: values[1]),
        for (final field in values.skip(2).take(values.length - 4))
          Expanded(flex: 2, child: field),
        SizedBox(width: 39, child: values[values.length - 2]),
        SizedBox(width: 39, child: values.last),
      ],
    );
    Widget input(
      WorkoutSet set,
      String field,
      num? value,
      String label,
      bool integer,
    ) => set.completed
        ? Text(value?.toString() ?? '—', textAlign: TextAlign.center)
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: _QuickSetInput(
              key: ValueKey('${set.id}:$field'),
              value: value,
              integer: integer,
              label: label,
              onChanged: (v) => changeValue(set, field, v),
            ),
          );
    // The set being worked on gets big +/- steppers (weight 2.5 kg, reps 1,
    // matching focus view) so values can be adjusted without the keyboard.
    final currentIndex = sets.indexWhere((x) => !x.completed);
    List<(String, num?, num, String, String)> fieldsOf(WorkoutSet set) => [
      if (load) ('load', set.loadKg, 2.5, 'kg', 'kg'),
      if (reps) ('reps', set.repetitions, 1, 'rep', '下'),
      if (measurement == ExerciseMeasurement.time)
        ('duration', set.durationSeconds, 5, 's', '秒'),
      if (measurement == ExerciseMeasurement.distance)
        ('distance', set.distanceMeters, 1, 'm', 'm'),
    ];
    String stepLabel(num step) =>
        step == step.roundToDouble() ? '${step.toInt()}' : '$step';
    String plateText(double total, double bar) {
      var side = (total - bar) / 2;
      if (side <= 0) return tr(context, 'bar only', '空槓');
      final parts = <String>[];
      for (final plate in [25.0, 20.0, 15.0, 10.0, 5.0, 2.5, 1.25]) {
        final n = (side / plate).floor();
        if (n > 0) {
          parts.add(
            '${plate == plate.roundToDouble() ? plate.toInt() : plate}×$n',
          );
          side -= plate * n;
        }
      }
      final rest = side > 0.01
          ? ' (+${side.toStringAsFixed(2)} kg ${tr(context, 'short', '不足')})'
          : '';
      return '${parts.join(' + ')}$rest';
    }

    Future<void> showPlates(WorkoutSet set) async {
      var bar = 20.0;
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => AlertDialog(
            title: Text(tr(ctx, 'Plate calculator', '槓片計算')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${tr(ctx, 'Total', '總重')} ${set.loadKg} kg · '
                  '${tr(ctx, 'bar', '槓鈴')} ${bar.toInt()} kg',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final b in [15.0, 20.0, 25.0])
                      ChoiceChip(
                        label: Text('${b.toInt()} kg'),
                        selected: bar == b,
                        onSelected: (_) => setLocal(() => bar = b),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  '${tr(ctx, 'Per side', '每邊')}: ${plateText(set.loadKg!, bar)}',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(tr(ctx, 'Close', '關閉')),
              ),
            ],
          ),
        ),
      );
    }

    Widget setHints(WorkoutSet set) {
      if (!load || set.loadKg == null || set.loadKg! <= 0) {
        return const SizedBox.shrink();
      }
      final repsN = set.repetitions;
      final e1rm = repsN != null && repsN >= 2 && repsN <= 10
          ? set.loadKg! * (1 + repsN / 30)
          : null;
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InkWell(
              onTap: () => showPlates(set),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.fitness_center,
                      size: 16,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${tr(context, 'Plates/side', '每邊槓片')}: ${plateText(set.loadKg!, 20)}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            if (e1rm != null)
              Text(
                '≈ e1RM ${e1rm.toStringAsFixed(1)} kg',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      );
    }

    Widget steppers(WorkoutSet set) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final field in fieldsOf(set))
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Row(
                      children: [
                        for (final sign in [-1, 1])
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                ),
                                onPressed: () => changeValue(
                                  set,
                                  field.$1,
                                  ((field.$2 ?? 0) + sign * field.$3).clamp(
                                    0,
                                    1000000,
                                  ),
                                ),
                                child: Text(
                                  '${sign < 0 ? '−' : '+'} ${stepLabel(field.$3)} ${tr(context, field.$4, field.$5)}',
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          setHints(set),
        ],
      ),
    );
    Widget done(WorkoutSet set) => IconButton(
      tooltip: set.completed ? s.done : s.pending,
      onPressed: () => complete(set),
      icon: Icon(
        set.completed ? Icons.check_circle_outline : Icons.circle_outlined,
        color: set.completed
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant,
        size: 20,
      ),
    );
    Widget field(
      WorkoutSet set,
      String key,
      num? value,
      String label,
      bool integer,
    ) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          input(set, key, value, label, integer),
        ],
      ),
    );
    Widget compact() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, set) in sets.indexed) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => edit(set),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                set.type == TrainingSetType.warmup
                                    ? 'W${sets.take(i + 1).where((x) => x.type == TrainingSetType.warmup).length} · ${tr(context, 'Warm-up', '暖身')}'
                                    : s.setLabel(
                                        sets
                                            .take(i + 1)
                                            .where(
                                              (x) =>
                                                  x.type !=
                                                  TrainingSetType.warmup,
                                            )
                                            .length,
                                      ),
                                style: set.type == TrainingSetType.warmup
                                    ? theme.textTheme.titleSmall?.copyWith(
                                        color: const Color(0xFFFBBF24),
                                      )
                                    : theme.textTheme.titleSmall,
                              ),
                              Text(
                                '${s.previousColumn}: ${previous(i) == null ? '—' : _setSummary(s, previous(i)!)}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 48, child: done(set)),
                    SizedBox(width: 48, child: menu(i, set)),
                  ],
                ),
                Row(
                  children: [
                    if (load) field(set, 'load', set.loadKg, s.loadKg, false),
                    if (reps) field(set, 'reps', set.repetitions, s.reps, true),
                    if (measurement == ExerciseMeasurement.time)
                      field(
                        set,
                        'duration',
                        set.durationSeconds,
                        s.seconds,
                        true,
                      ),
                    if (measurement == ExerciseMeasurement.distance)
                      field(
                        set,
                        'distance',
                        set.distanceMeters,
                        s.meters,
                        false,
                      ),
                  ],
                ),
                if (i == currentIndex) steppers(set),
              ],
            ),
          ),
          const Divider(),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxWidth < 285 ||
            MediaQuery.textScalerOf(context).scale(14) > 19) {
          return compact();
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: Colors.transparent,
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
                child: ColoredBox(
                  color: i == currentIndex
                      ? theme.colorScheme.primary.withValues(alpha: .07)
                      : Colors.transparent,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: row([
                      Text(
                        set.type == TrainingSetType.warmup
                            ? 'W${sets.take(i + 1).where((x) => x.type == TrainingSetType.warmup).length}'
                            : '${sets.take(i + 1).where((x) => x.type != TrainingSetType.warmup).length}',
                        style: set.type == TrainingSetType.warmup
                            ? const TextStyle(
                                color: Color(0xFFFBBF24),
                                fontWeight: FontWeight.w600,
                              )
                            : null,
                        semanticsLabel: set.type == TrainingSetType.warmup
                            ? 'Warm-up ${sets.take(i + 1).where((x) => x.type == TrainingSetType.warmup).length}'
                            : s.setLabel(
                                sets
                                    .take(i + 1)
                                    .where(
                                      (x) => x.type != TrainingSetType.warmup,
                                    )
                                    .length,
                              ),
                      ),
                      if (previous(i) case final WorkoutSet prior)
                        Text(
                          _setSummary(s, prior),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                          ),
                        )
                      else
                        Text('—', semanticsLabel: s.noPrevious),
                      if (load) input(set, 'load', set.loadKg, s.loadKg, false),
                      if (reps)
                        input(set, 'reps', set.repetitions, s.reps, true),
                      if (measurement == ExerciseMeasurement.time)
                        input(
                          set,
                          'duration',
                          set.durationSeconds,
                          s.seconds,
                          true,
                        ),
                      if (measurement == ExerciseMeasurement.distance)
                        input(
                          set,
                          'distance',
                          set.distanceMeters,
                          s.meters,
                          false,
                        ),
                      IconButton(
                        padding: EdgeInsets.zero,
                        tooltip: set.completed ? s.done : s.pending,
                        onPressed: () => complete(set),
                        icon: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 33,
                          height: 35,
                          decoration: BoxDecoration(
                            color: set.completed
                                ? theme.colorScheme.primary
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: set.completed
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.outline,
                            ),
                          ),
                          child: Icon(
                            Icons.check,
                            size: 18,
                            color: set.completed
                                ? theme.colorScheme.onPrimary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      menu(i, set),
                    ]),
                  ),
                ),
              ),
              if (i == currentIndex) steppers(set),
              const Divider(),
            ],
          ],
        );
      },
    );
  }
}

class _QuickSetInput extends StatefulWidget {
  const _QuickSetInput({
    super.key,
    required this.value,
    required this.integer,
    required this.label,
    required this.onChanged,
    this.large = false,
  });
  final num? value;
  final bool integer, large;
  final String label;
  final ValueChanged<num?> onChanged;
  @override
  State<_QuickSetInput> createState() => _QuickSetInputState();
}

class _QuickSetInputState extends State<_QuickSetInput> {
  late final TextEditingController text;
  final focus = FocusNode();
  String format(num? n) => n == null
      ? ''
      : n == n.roundToDouble()
      ? n.toStringAsFixed(0)
      : n.toString();
  @override
  void initState() {
    super.initState();
    text = TextEditingController(text: format(widget.value));
    focus.addListener(_sync);
  }

  void _sync() {
    if (!focus.hasFocus && text.text != format(widget.value)) {
      text.text = format(widget.value);
    }
  }

  @override
  void didUpdateWidget(covariant _QuickSetInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!focus.hasFocus && oldWidget.value != widget.value) _sync();
  }

  @override
  void dispose() {
    focus.removeListener(_sync);
    focus.dispose();
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.label,
    child: TextField(
      controller: text,
      focusNode: focus,
      onTapOutside: (_) => focus.unfocus(),
      textAlign: TextAlign.center,
      keyboardType: TextInputType.numberWithOptions(decimal: !widget.integer),
      textInputAction: TextInputAction.done,
      inputFormatters: [
        TextInputFormatter.withFunction((old, next) {
          final raw = next.text;
          if (raw.isEmpty) return next;
          final pattern = widget.integer
              ? RegExp(r'^\d{1,7}$')
              : RegExp(r'^\d{0,7}(\.\d{0,3})?$');
          if (!pattern.hasMatch(raw)) return old;
          final n = num.tryParse(raw);
          return n != null && n.isFinite && n >= 0 && n <= 1000000 ? next : old;
        }),
      ],
      style: widget.large
          ? Theme.of(context).textTheme.headlineMedium
          : Theme.of(context).textTheme.bodyMedium,
      decoration: InputDecoration(
        filled: true,
        fillColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xff242925)
            : null,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        isDense: true,
        hintText: '—',
        contentPadding: EdgeInsets.symmetric(
          horizontal: 2,
          vertical: widget.large ? 14 : 10,
        ),
      ),
      onTap: () => text.selection = TextSelection(
        baseOffset: 0,
        extentOffset: text.text.length,
      ),
      onChanged: (v) {
        if (v.isEmpty) {
          widget.onChanged(null);
          return;
        }
        final n = widget.integer ? int.tryParse(v) : double.tryParse(v);
        if (n != null && n.isFinite && n >= 0 && n <= 1000000) {
          widget.onChanged(n);
        }
      },
      onSubmitted: (_) => focus.unfocus(),
    ),
  );
}
