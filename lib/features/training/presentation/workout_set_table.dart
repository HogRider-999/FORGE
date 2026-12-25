part of 'workout_page.dart';

/// Subtle press feedback for set-completion controls: scales its child down
/// while a finger is held on it. A [Listener] is used so taps still reach
/// the wrapped button untouched.
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child});
  final Widget child;
  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _pressed = false;
  void _set(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _set(true),
    onPointerUp: (_) => _set(false),
    onPointerCancel: (_) => _set(false),
    child: AnimatedScale(
      scale: _pressed ? 0.88 : 1,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 90),
      curve: Curves.easeOut,
      child: widget.child,
    ),
  );
}

/// One-tap RPE for the set being worked on (the model already stores
/// `rpe`/`set_note`; full editing stays in Set details). Tapping the
/// selected value again clears it.
Widget _rpeChips(
  BuildContext context,
  WorkoutSet set,
  ValueChanged<num?> onChanged,
) {
  final theme = Theme.of(context);
  return Row(
    children: [
      Text(
        'RPE',
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final value in const [6, 7, 8, 9, 10])
              ChoiceChip(
                label: Text(
                  '$value',
                  semanticsLabel: tr(
                    context,
                    'RPE $value — how hard this set felt',
                    'RPE $value — 這組的吃力程度',
                  ),
                ),
                selected: set.rpe == value,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                onSelected: (selected) => onChanged(selected ? value : null),
              ),
          ],
        ),
      ),
    ],
  );
}

/// Small, quiet PR marker for one set. A completed record-breaking set
/// keeps a lime PR pill (one gentle pop, none under Reduce animation);
/// a pending set near the record gets a muted hint, nothing more.
Widget _prMark(
  BuildContext context,
  PrProximity state, {
  required bool completed,
}) {
  final theme = Theme.of(context);
  if (completed && state == PrProximity.newRecord) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'PR',
        semanticsLabel: tr(context, 'New personal record', '新個人紀錄'),
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onPrimary,
          fontWeight: FontWeight.w800,
          letterSpacing: .6,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: MediaQuery.disableAnimationsOf(context)
            ? pill
            : TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.7, end: 1),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutBack,
                builder: (_, scale, child) =>
                    Transform.scale(scale: scale, child: child),
                child: pill,
              ),
      ),
    );
  }
  if (!completed && state != PrProximity.none) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          switch (state) {
            PrProximity.newRecord => tr(
              context,
              'Above PR — complete it to break it',
              '高於 PR，完成即破紀錄',
            ),
            PrProximity.matched => tr(context, 'At your PR', '已達 PR'),
            _ => tr(context, 'Near PR', '接近 PR'),
          },
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
  return const SizedBox.shrink();
}

class _WorkoutSetTable extends StatelessWidget {
  const _WorkoutSetTable({
    required this.sets,
    required this.measurement,
    required this.previous,
    required this.edit,
    required this.complete,
    required this.changeValue,
    required this.menu,
    required this.fillPrevious,
    required this.removeSet,
    required this.prState,
  });
  final List<WorkoutSet> sets;
  final ExerciseMeasurement measurement;
  final WorkoutSet? Function(int) previous;
  final ValueChanged<WorkoutSet> edit, complete;
  final void Function(WorkoutSet, String, num?) changeValue;
  final Widget Function(int, WorkoutSet) menu;

  /// Tap the previous result to copy it into this set (Strong-style).
  final void Function(int, WorkoutSet) fillPrevious;

  /// Swipe-to-delete; the caller offers Undo.
  final void Function(int, WorkoutSet) removeSet;

  /// How a set stands against the all-time record (PR marking).
  final PrProximity Function(WorkoutSet) prState;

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
        SizedBox(width: 44, child: values[values.length - 2]),
        SizedBox(width: 44, child: values.last),
      ],
    );
    Widget input(
      WorkoutSet set,
      String field,
      num? value,
      String label,
      bool integer,
    ) => set.completed
        ? Text(
            value?.toString() ?? '—',
            textAlign: TextAlign.center,
            // Done values recede so the eye lands on the set still to do.
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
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
    // Spoken name of a set ("Set 2" / "第 2 組" / warm-up), shared by the
    // row number and the complete button so screen readers hear which
    // set an action belongs to instead of a bare "Completed".
    String ordinal(int i, WorkoutSet set) {
      final n = sets
          .take(i + 1)
          .where(
            (x) =>
                (x.type == TrainingSetType.warmup) ==
                (set.type == TrainingSetType.warmup),
          )
          .length;
      return set.type == TrainingSetType.warmup
          ? tr(context, 'Warm-up set $n', '暖身組 $n')
          : s.setLabel(n);
    }

    String completeLabel(int i, WorkoutSet set) => set.completed
        ? tr(
            context,
            '${ordinal(i, set)} completed — tap to undo',
            '${ordinal(i, set)}已完成，點按取消完成',
          )
        : tr(
            context,
            'Mark ${ordinal(i, set)} complete',
            '標記${ordinal(i, set)}完成',
          );
    // Recorded RPE / set note stay visible on the row; editing them is
    // in Set details, quick RPE entry is under the current set.
    Widget setMeta(WorkoutSet set) {
      final parts = [
        if (set.rpe != null)
          'RPE ${set.rpe == set.rpe!.roundToDouble() ? set.rpe!.toInt() : set.rpe}',
        if (set.note.trim().isNotEmpty) set.note.trim(),
      ];
      final mark = _prMark(context, prState(set), completed: set.completed);
      if (parts.isEmpty) return mark;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              parts.join(' · '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          mark,
        ],
      );
    }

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
    Widget setHints(WorkoutSet set) {
      final repsN = set.repetitions;
      if (!load ||
          set.loadKg == null ||
          set.loadKg! <= 0 ||
          repsN == null ||
          repsN < 2 ||
          repsN > 10) {
        return const SizedBox.shrink();
      }
      final e1rm = set.loadKg! * (1 + repsN / 30);
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '≈ e1RM ${e1rm.toStringAsFixed(1)} kg',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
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
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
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
          const SizedBox(height: 8),
          _rpeChips(context, set, (v) => changeValue(set, 'rpe', v)),
        ],
      ),
    );
    Widget done(int i, WorkoutSet set) => _PressScale(
      child: IconButton(
        style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
        tooltip: completeLabel(i, set),
        onPressed: () => complete(set),
        icon: Icon(
          set.completed ? Icons.check_circle_outline : Icons.circle_outlined,
          color: set.completed
              ? theme.colorScheme.primary
              : theme.colorScheme.onSurfaceVariant,
          size: 20,
        ),
      ),
    );
    // Previous result doubles as a one-tap fill for pending sets: dotted
    // underline + primary tint signal it without extra words.
    Widget previousCell(int i, WorkoutSet set) {
      final prior = previous(i);
      if (prior == null) {
        return Text(
          '—',
          semanticsLabel: s.noPrevious,
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        );
      }
      final summary = _setSummary(s, prior);
      final style = theme.textTheme.bodySmall?.copyWith(
        fontSize: 11,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: set.completed
            ? theme.colorScheme.onSurfaceVariant
            : theme.colorScheme.primary,
        decoration: set.completed ? null : TextDecoration.underline,
        decorationStyle: TextDecorationStyle.dotted,
        decorationColor: theme.colorScheme.primary.withValues(alpha: .55),
      );
      if (set.completed) return Text(summary, style: style);
      return Tooltip(
        message: tr(context, 'Use previous values', '帶入上次數值'),
        child: Semantics(
          button: true,
          label: '${tr(context, 'Use previous values', '帶入上次數值')}: $summary',
          child: InkWell(
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            onTap: () => fillPrevious(i, set),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  summary,
                  style: style,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget swipeToDelete(int i, WorkoutSet set, Widget child) => Dismissible(
      key: ValueKey('set-row-${set.id}'),
      direction: DismissDirection.endToStart,
      movementDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
      resizeDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        decoration: BoxDecoration(
          color: theme.colorScheme.error.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.delete_outline, color: theme.colorScheme.error),
      ),
      onDismissed: (_) => removeSet(i, set),
      child: child,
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
          swipeToDelete(
            i,
            set,
            Container(
              margin: const EdgeInsets.symmetric(vertical: 2),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: i == currentIndex
                  ? BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: .08),
                      border: Border.all(
                        color: theme.colorScheme.primary.withValues(alpha: .45),
                      ),
                      borderRadius: BorderRadius.circular(12),
                    )
                  : null,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          splashColor: Colors.transparent,
                          highlightColor: Colors.transparent,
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
                                Row(
                                  children: [
                                    Icon(
                                      Icons.history,
                                      size: 15,
                                      color: theme.colorScheme.onSurfaceVariant,
                                      semanticLabel: s.previousColumn,
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(child: previousCell(i, set)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 48, child: done(i, set)),
                      SizedBox(width: 48, child: menu(i, set)),
                    ],
                  ),
                  Row(
                    children: [
                      if (load) field(set, 'load', set.loadKg, s.loadKg, false),
                      if (reps)
                        field(set, 'reps', set.repetitions, s.reps, true),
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
                  setMeta(set),
                  if (i == currentIndex) steppers(set),
                ],
              ),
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
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .8,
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
              swipeToDelete(
                i,
                set,
                InkWell(
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => edit(set),
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: i == currentIndex
                        ? BoxDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: .08,
                            ),
                            border: Border.all(
                              color: theme.colorScheme.primary.withValues(
                                alpha: .45,
                              ),
                            ),
                            borderRadius: BorderRadius.circular(12),
                          )
                        : null,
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
                              : TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                  color: i == currentIndex
                                      ? theme.colorScheme.primary
                                      : set.completed
                                      ? theme.colorScheme.onSurfaceVariant
                                      : null,
                                ),
                          semanticsLabel: ordinal(i, set),
                        ),
                        previousCell(i, set),
                        if (load)
                          input(set, 'load', set.loadKg, s.loadKg, false),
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
                        _PressScale(
                          child: IconButton(
                            padding: EdgeInsets.zero,
                            style: IconButton.styleFrom(
                              minimumSize: const Size(44, 44),
                            ),
                            tooltip: completeLabel(i, set),
                            onPressed: () => complete(set),
                            icon: AnimatedContainer(
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 150),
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
                        ),
                        menu(i, set),
                      ]),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 34),
                child: setMeta(set),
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
      // Keep the field (and the check button beside it) clear of the keyboard.
      scrollPadding: const EdgeInsets.only(bottom: 140),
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
      style:
          (widget.large
                  ? Theme.of(context).textTheme.headlineMedium
                  : Theme.of(context).textTheme.bodyMedium)
              ?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
      decoration: InputDecoration(
        constraints: const BoxConstraints(minHeight: 44),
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
          vertical: widget.large ? 14 : 11,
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
