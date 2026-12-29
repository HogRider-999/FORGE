part of 'workout_page.dart';

class WorkoutHistoryPage extends StatefulWidget {
  const WorkoutHistoryPage({super.key, required this.database});
  final ForgeDatabase database;

  @override
  State<WorkoutHistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<WorkoutHistoryPage> {
  late final workouts = WorkoutRepository(widget.database);
  DateTime? selected;
  final search = TextEditingController();
  String query = '';

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  /// Find a past workout by what was in it, not only by date: workout
  /// or program name, note, or any exercise name in English or Chinese.
  bool _matches(WorkoutSession session) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    bool hit(String? value) => value != null && value.toLowerCase().contains(q);
    if (hit(session.templateName) ||
        hit(session.programName) ||
        hit(session.note)) {
      return true;
    }
    return workouts.exercises(session.id).any((e) {
      final pair = ExerciseRepository.namesFor(e.exerciseId);
      return hit(e.name) || hit(pair?.$1) || hit(pair?.$2);
    });
  }

  Widget _searchField(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: const ValueKey('history_search'),
      controller: search,
      textInputAction: TextInputAction.search,
      onChanged: (value) => setState(() => query = value),
      decoration: InputDecoration(
        isDense: true,
        prefixIcon: const Icon(Icons.search, size: 20),
        hintText: tr(
          context,
          'Search workout or exercise, e.g. squat',
          '搜尋訓練或動作，例如：深蹲',
        ),
        suffixIcon: query.isEmpty
            ? null
            : IconButton(
                tooltip: tr(context, 'Clear search', '清除搜尋'),
                icon: const Icon(Icons.clear, size: 20),
                onPressed: () => setState(() {
                  search.clear();
                  query = '';
                }),
              ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
  );

  static String _key(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// This week's Mon–Sun strip: logged (lime dot), skipped (grey
  /// minus disc), empty (hollow ring). Tapping a logged day filters
  /// the list to it; a skipped/empty day opens undo/skip.
  Widget _weekStrip(BuildContext context, List<WorkoutSession> history) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final loggedDays = {for (final h in history) _key(h.startedAt.toLocal())};
    final skipLog = SkipLog(widget.database);
    final local = MaterialLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Builder(
                  builder: (context) {
                    final day = DateTime(
                      monday.year,
                      monday.month,
                      monday.day + i,
                    );
                    final key = _key(day);
                    final state = skipLog.stateFor(
                      SkipKind.workout,
                      key,
                      logged: loggedDays.contains(key),
                    );
                    final future = day.isAfter(today);
                    final isSelected =
                        selected != null && DateUtils.isSameDay(selected, day);
                    return Semantics(
                      button: !future,
                      selected: isSelected,
                      label:
                          '${local.formatMediumDate(day)} ${dayStateLabel(context, state)}',
                      child: InkWell(
                        splashColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        onTap: future
                            ? null
                            : () {
                                if (state == DayLogState.logged) {
                                  setState(() => selected = day);
                                } else {
                                  showSkipDaySheet(
                                    context,
                                    db: widget.database,
                                    kind: SkipKind.workout,
                                    day: key,
                                    onChanged: () {
                                      if (mounted) setState(() {});
                                    },
                                    onOpenDay: DateUtils.isSameDay(day, today)
                                        ? () async {
                                            await Navigator.of(context).push(
                                              MaterialPageRoute<void>(
                                                builder: (_) => WorkoutPage(
                                                  database: widget.database,
                                                ),
                                              ),
                                            );
                                            if (mounted) setState(() {});
                                          }
                                        : null,
                                  );
                                }
                              },
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 56),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                local.narrowWeekdays[day.weekday % 7],
                                maxLines: 1,
                                softWrap: false,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Container(
                                width: 28,
                                height: 28,
                                alignment: Alignment.center,
                                decoration: isSelected
                                    ? BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: colors.primary,
                                          width: 1.6,
                                        ),
                                      )
                                    : null,
                                child: Text(
                                  '${day.day}',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color:
                                        future || state == DayLogState.skipped
                                        ? colors.onSurfaceVariant
                                        : null,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 3),
                              if (!future) DayStateMarker(state: state),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        const DayStateLegend(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final history = workouts.history();
    final week = workouts.weekTotals(DateTime.now());
    final sessions = history
        .where(
          (item) =>
              (selected == null ||
                  DateUtils.isSameDay(selected, item.startedAt.toLocal())) &&
              _matches(item),
        )
        .toList();
    // Skipped days stay visible even before the first workout exists.
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    final skippedThisWeek = SkipLog(widget.database)
        .skippedDays(SkipKind.workout)
        .any((d) {
          final day = DateTime.tryParse(d);
          return day != null &&
              !day.isBefore(monday) &&
              day.isBefore(DateTime(monday.year, monday.month, monday.day + 7));
        });
    // Flat item list for the builder: the week card, then a month
    // header (count + minutes) before each month's sessions, so a
    // long history scans by month instead of one undated stream.
    // A single selected day needs no header.
    final items = <Object>['search'];
    if (selected == null) {
      // While searching, results lead; the week card would only push
      // them down.
      if (query.trim().isEmpty) items.add('week');
      var i = 0;
      while (i < sessions.length) {
        final first = sessions[i].startedAt.toLocal();
        var j = i, minutes = 0;
        while (j < sessions.length) {
          final at = sessions[j].startedAt.toLocal();
          if (at.year != first.year || at.month != first.month) break;
          final span = sessions[j].finishedAt
              ?.difference(sessions[j].startedAt)
              .inMinutes;
          if (span != null && span > 0) minutes += span;
          j++;
        }
        items.add((
          month: DateTime(first.year, first.month),
          count: j - i,
          minutes: minutes,
        ));
        items.addAll(sessions.sublist(i, j));
        i = j;
      }
    } else {
      items.addAll(sessions);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(
          selected == null
              ? s.history
              : MaterialLocalizations.of(context).formatMediumDate(selected!),
        ),
        actions: [
          if (selected != null)
            IconButton(
              tooltip: s.allDates,
              icon: const Icon(Icons.clear),
              onPressed: () => setState(() => selected = null),
            ),
          if (history.isNotEmpty)
            IconButton(
              tooltip: s.calendar,
              icon: const Icon(Icons.calendar_month),
              onPressed: () async {
                final day = await showDatePicker(
                  context: context,
                  initialDate: selected ?? history.first.startedAt.toLocal(),
                  firstDate: history.last.startedAt.toLocal(),
                  lastDate: history.first.startedAt.toLocal(),
                  selectableDayPredicate: (date) => history.any(
                    (item) =>
                        DateUtils.isSameDay(date, item.startedAt.toLocal()),
                  ),
                );
                if (mounted && day != null) setState(() => selected = day);
              },
            ),
        ],
      ),
      body: sessions.isEmpty
          ? Column(
              children: [
                if (history.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _searchField(context),
                  ),
                if (skippedThisWeek && query.trim().isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.thisWeek,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _weekStrip(context, history),
                        ],
                      ),
                    ),
                  ),
                Expanded(
                  child: EmptyState(
                    message: history.isEmpty
                        ? tr(
                            context,
                            'No completed workouts yet. Your first one will show up here.',
                            '尚無已完成的訓練，完成第一次訓練後會顯示在這裡。',
                          )
                        : query.trim().isNotEmpty
                        ? tr(
                            context,
                            'No workout matches “${query.trim()}”. Try an exercise name.',
                            '沒有符合「${query.trim()}」的訓練，試試動作名稱。',
                          )
                        : s.noHistory,
                    icon: query.trim().isNotEmpty
                        ? Icons.search_off
                        : Icons.history,
                    action: history.isEmpty
                        ? FilledButton.icon(
                            onPressed: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      WorkoutPage(database: widget.database),
                                ),
                              );
                              if (mounted) setState(() {});
                            },
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text(
                              tr(
                                context,
                                'Start your first workout',
                                '開始第一次訓練',
                              ),
                            ),
                          )
                        : TextButton(
                            onPressed: () => setState(() {
                              selected = null;
                              search.clear();
                              query = '';
                            }),
                            child: Text(
                              query.trim().isNotEmpty
                                  ? tr(context, 'Clear search', '清除搜尋')
                                  : s.allDates,
                            ),
                          ),
                  ),
                ),
              ],
            )
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final theme = Theme.of(context);
                final colors = theme.colorScheme;
                if (items[index] == 'search') return _searchField(context);
                if (items[index] == 'week') {
                  Widget stat(String value, String label) => Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          value,
                          style: const TextStyle(
                            fontSize: 26,
                            height: 1.1,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        Text(label, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  );
                  return Semantics(
                    label: s.weeklySummary(week.sessions, week.minutes),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.thisWeek,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              stat(
                                '${week.sessions}',
                                tr(context, 'workouts', '次訓練'),
                              ),
                              stat(
                                '${week.minutes}',
                                tr(context, 'minutes', '分鐘'),
                              ),
                              stat(
                                '${week.sets}',
                                tr(context, 'sets done', '完成組數'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _weekStrip(context, history),
                        ],
                      ),
                    ),
                  );
                }
                final item = items[index];
                if (item is! WorkoutSession) {
                  final group =
                      item as ({DateTime month, int count, int minutes});
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(
                          child: Text(
                            // The year only earns its place once it is
                            // not this year; cards already carry dates.
                            group.month.year == DateTime.now().year
                                ? tr(
                                    context,
                                    const [
                                      'January',
                                      'February',
                                      'March',
                                      'April',
                                      'May',
                                      'June',
                                      'July',
                                      'August',
                                      'September',
                                      'October',
                                      'November',
                                      'December',
                                    ][group.month.month - 1],
                                    '${group.month.month}月',
                                  )
                                : MaterialLocalizations.of(context)
                                      .formatMonthYear(group.month),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            [
                              tr(
                                context,
                                group.count == 1
                                    ? '1 workout'
                                    : '${group.count} workouts',
                                '${group.count} 次訓練',
                              ),
                              if (group.minutes > 0)
                                tr(
                                  context,
                                  '${group.minutes} min',
                                  '${group.minutes} 分鐘',
                                ),
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                final session = item;
                final minutes = session.finishedAt
                    ?.difference(session.startedAt)
                    .inMinutes;
                final sessionExercises = workouts.exercises(session.id);
                final doneSets = sessionExercises.fold<int>(
                  0,
                  (n, e) =>
                      n +
                      workouts.sets(e.id).where((set) => set.completed).length,
                );
                final startedLocal = session.startedAt.toLocal();
                final meta = [
                  if (startedLocal.year == DateTime.now().year)
                    MaterialLocalizations.of(context)
                        .formatTimeOfDay(TimeOfDay.fromDateTime(startedLocal))
                  else
                    _localDate(context, session.startedAt),
                  if (minutes != null && minutes > 0)
                    tr(context, '$minutes min', '$minutes 分鐘'),
                  tr(
                    context,
                    '${sessionExercises.length} exercises · $doneSets sets',
                    '${sessionExercises.length} 個動作 · $doneSets 組',
                  ),
                  if (session.programName != null) session.programName!,
                ].join('  ·  ');
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      leading: SizedBox(
                        width: 52,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            MaterialLocalizations.of(
                              context,
                            ).formatShortMonthDay(session.startedAt.toLocal()),
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: colors.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                      title: Text(
                        session.templateName ?? tr(context, 'Workout', '訓練'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                        ),
                      ),
                      subtitle: Text(
                        session.note.isEmpty ? meta : '$meta\n${session.note}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      trailing: Icon(
                        Icons.chevron_right,
                        color: colors.onSurfaceVariant,
                      ),
                      onTap: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => WorkoutRecordPage(
                              workouts: workouts,
                              session: session,
                            ),
                          ),
                        );
                        if (mounted) {
                          setState(() {
                            if (!workouts.history().any(
                              (item) => DateUtils.isSameDay(
                                selected,
                                item.startedAt.toLocal(),
                              ),
                            )) {
                              selected = null;
                            }
                          });
                        }
                      },
                    ),
                  ),
                );
              },
            ),
    );
  }
}

String _localDate(BuildContext context, DateTime instant) {
  final local = instant.toLocal();
  final l = MaterialLocalizations.of(context);
  return '${l.formatMediumDate(local)} ${l.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}

class WorkoutRecordPage extends StatefulWidget {
  const WorkoutRecordPage({
    super.key,
    required this.workouts,
    required this.session,
  });
  final WorkoutRepository workouts;
  final WorkoutSession session;
  @override
  State<WorkoutRecordPage> createState() => _HistoryDetailState();
}

class _HistoryDetailState extends State<WorkoutRecordPage> {
  bool busy = false;
  late String note = widget.session.note;

  Future<void> apply({
    WorkoutSet? set,
    String? newNote,
    bool delete = false,
  }) async {
    if (busy) return;
    final s = ForgeStrings.of(context);
    final action = delete ? s.deleteWorkout : s.save;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(delete ? s.deleteWorkout : s.historyChange),
        content: Text(s.historyBackupNotice),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.workouts.changeHistory(
        widget.session.id,
        confirmed: true,
        safetyStore: await SystemBackupFileAccess().safetyStore(),
        set: set,
        note: newNote,
        delete: delete,
      );
      if (!mounted) return;
      if (delete) {
        Navigator.pop(context);
        return;
      }
      if (newNote != null) note = newNote;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.historyFailure)));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editNote() async {
    final s = ForgeStrings.of(context);
    var draft = note;
    final value = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(s.notes),
        content: TextFormField(
          initialValue: note,
          minLines: 1,
          maxLines: 5,
          onChanged: (v) => draft = v,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, draft),
            child: Text(s.save),
          ),
        ],
      ),
    );
    if (mounted && value != null && value != note) await apply(newNote: value);
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final workouts = widget.workouts;
    final session = widget.session;
    final exercises = workouts.exercises(session.id);
    final entries = [
      for (final exercise in exercises) (exercise, workouts.sets(exercise.id)),
    ];
    final completedRows = [
      for (final (exercise, sets) in entries)
        for (final set in sets)
          if (set.completed) (exercise, set),
    ];
    final durationMinutes =
        session.finishedAt?.difference(session.startedAt).inMinutes ?? 0;
    final volumeKg = completedRows
        .where(
          (r) =>
              r.$1.measurement == ExerciseMeasurement.loadReps &&
              r.$2.type != TrainingSetType.warmup,
        )
        .fold<double>(
          0,
          (n, r) => n + (r.$2.loadKg ?? 0) * (r.$2.repetitions ?? 0),
        );
    final copyText = _workoutCopyText(
      context,
      strings: s,
      name: session.templateName ?? tr(context, 'Workout', '訓練'),
      startedAt: session.startedAt,
      durationMinutes: durationMinutes,
      totalSets: completedRows.length,
      volumeKg: volumeKg,
      entries: entries,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(s.history),
        actions: [
          IconButton(
            tooltip: s.deleteWorkout,
            onPressed: busy ? null : () => apply(delete: true),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            session.templateName ?? tr(context, 'Workout', '訓練'),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 4),
          Text(
            [
              _localDate(context, session.startedAt),
              if (durationMinutes > 0)
                tr(context, '$durationMinutes min', '$durationMinutes 分鐘'),
              tr(
                context,
                '${completedRows.length} ${completedRows.length == 1 ? 'set' : 'sets'}',
                '${completedRows.length} 組',
              ),
              if (volumeKg > 0)
                '${volumeKg == volumeKg.roundToDouble() ? volumeKg.toStringAsFixed(0) : volumeKg.toStringAsFixed(1)} kg',
              if (session.programName != null) session.programName!,
            ].join('  ·  '),
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                key: const ValueKey('repeat_workout'),
                onPressed: busy
                    ? null
                    : () async {
                        final controller = WorkoutController(
                          widget.workouts.database,
                        );
                        if (controller.active != null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                tr(
                                  context,
                                  'Finish or discard the workout in progress first.',
                                  '先完成或捨棄正在進行的訓練。',
                                ),
                              ),
                            ),
                          );
                          return;
                        }
                        final result = controller.repeatFinished(session.id);
                        if (!mounted) return;
                        if (result == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                tr(
                                  context,
                                  'Nothing in this workout can be repeated.',
                                  '這次訓練沒有可以重做的動作。',
                                ),
                              ),
                            ),
                          );
                          return;
                        }
                        if (result.skipped > 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                tr(
                                  context,
                                  result.skipped == 1
                                      ? '1 archived exercise was skipped.'
                                      : '${result.skipped} archived exercises were skipped.',
                                  '已略過 ${result.skipped} 個已封存的動作。',
                                ),
                              ),
                            ),
                          );
                        }
                        await Navigator.of(context).pushReplacement(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                WorkoutPage(database: widget.workouts.database),
                          ),
                        );
                      },
                icon: const Icon(Icons.replay, size: 18),
                label: Text(tr(context, 'Do this workout again', '照這次再練一次')),
              ),
              _CopySummaryButton(text: copyText),
              _SaveAsTemplateButton(
                database: widget.workouts.database,
                defaultName: session.templateName == null
                    ? tr(context, 'Workout', '訓練')
                    : s.copyName(session.templateName!),
                entries: entries,
                preferredProgramId: session.programId,
              ),
            ],
          ),
          if (busy) const LinearProgressIndicator(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 48,
            title: Text(s.notes),
            subtitle: note.isEmpty
                ? Text(
                    tr(context, 'Add a note', '新增備註'),
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                : Text(note),
            trailing: const Icon(Icons.edit_outlined, size: 20),
            onTap: busy ? null : editNote,
          ),
          const Divider(height: 1),
          for (final (exerciseIndex, exercise) in exercises.indexed) ...[
            if (exerciseIndex > 0) const Divider(height: 1),
            const SizedBox(height: 16),
            Row(
              children: [
                ExerciseIcon(
                  exercise.equipment,
                  exerciseId: exercise.exerciseId,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    movementLabel(context, exercise.exerciseId, exercise.name),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            if (workouts.sets(exercise.id).isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 12),
                child: Text(
                  s.noSets,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            for (final (index, entry) in workouts.sets(exercise.id).indexed)
              ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 48,
                onTap: busy
                    ? null
                    : () async {
                        final value = await showDialog<WorkoutSet>(
                          context: context,
                          builder: (_) => _SetDialog(
                            exercise: exercise,
                            id: entry.id,
                            existing: entry,
                            showPrevious: false,
                          ),
                        );
                        if (mounted && value != null) await apply(set: value);
                      },
                title: Text(
                  s.setLabel(index + 1),
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                subtitle: Text(
                  [
                    _setSummary(s, entry),
                    setTypeLabel(context, entry.type),
                    if (entry.rir != null) 'RIR ${entry.rir}',
                    if (entry.rpe != null) 'RPE ${entry.rpe}',
                    if (entry.failure) tr(context, 'Failure', '力竭'),
                    if (entry.technique.isNotEmpty) entry.technique,
                    if (entry.note.isNotEmpty) entry.note,
                  ].join(' · '),
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                trailing: Icon(
                  entry.completed ? Icons.check_circle : Icons.circle_outlined,
                  color: entry.completed
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  semanticLabel: entry.completed ? s.done : s.pending,
                ),
              ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
