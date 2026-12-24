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
  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final history = workouts.history();
    final week = workouts.weekTotals(DateTime.now());
    final sessions = history
        .where(
          (item) =>
              selected == null ||
              DateUtils.isSameDay(selected, item.startedAt.toLocal()),
        )
        .toList();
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
          ? EmptyState(
              message: history.isEmpty
                  ? tr(
                      context,
                      'No completed workouts yet. Your first one will show up here.',
                      '尚無已完成的訓練，完成第一次訓練後會顯示在這裡。',
                    )
                  : s.noHistory,
              icon: Icons.history,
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
                        tr(context, 'Start your first workout', '開始第一次訓練'),
                      ),
                    )
                  : TextButton(
                      onPressed: () => setState(() => selected = null),
                      child: Text(s.allDates),
                    ),
            )
          : ListView.builder(
              itemCount: sessions.length + (selected == null ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == 0 && selected == null) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(s.weeklySummary(week.sessions, week.minutes)),
                  );
                }
                final session = sessions[index - (selected == null ? 1 : 0)];
                return ListTile(
                  title: Text(_localDate(context, session.startedAt)),
                  subtitle: session.note.isEmpty
                      ? null
                      : Text(
                          session.note,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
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
    final copyText = _workoutCopyText(
      context,
      strings: s,
      name: session.templateName ?? tr(context, 'Workout', '訓練'),
      startedAt: session.startedAt,
      durationMinutes:
          session.finishedAt?.difference(session.startedAt).inMinutes ?? 0,
      totalSets: completedRows.length,
      volumeKg: completedRows
          .where(
            (r) =>
                r.$1.measurement == ExerciseMeasurement.loadReps &&
                r.$2.type != TrainingSetType.warmup,
          )
          .fold<double>(
            0,
            (n, r) => n + (r.$2.loadKg ?? 0) * (r.$2.repetitions ?? 0),
          ),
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
        padding: const EdgeInsets.all(16),
        children: [
          Text('${s.started}: ${_localDate(context, session.startedAt)}'),
          if (session.programName != null) Text(session.programName!),
          if (session.templateName != null)
            Text(
              session.templateName!,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: _CopySummaryButton(text: copyText),
          ),
          if (busy) const LinearProgressIndicator(),
          ListTile(
            title: Text(s.notes),
            subtitle: note.isEmpty ? null : Text(note),
            trailing: const Icon(Icons.edit_outlined),
            onTap: busy ? null : editNote,
          ),
          for (final exercise in exercises) ...[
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
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ],
            ),
            if (workouts.sets(exercise.id).isEmpty) Text(s.noSets),
            for (final (index, entry) in workouts.sets(exercise.id).indexed)
              ListTile(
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
                title: Text(s.setLabel(index + 1)),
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
                ),
                trailing: Icon(
                  entry.completed
                      ? Icons.check_circle_outline
                      : Icons.circle_outlined,
                  semanticLabel: entry.completed ? s.done : s.pending,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
