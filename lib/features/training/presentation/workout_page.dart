import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/empty_state.dart';
import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';
import '../../backup/presentation/backup_page.dart';
import '../application/workout_controller.dart';

part 'workout_history_page.dart';
part 'workout_set_table.dart';

enum WorkoutView { table, focus, mixed }

enum _ItemAction { up, down, remove }

class WorkoutPage extends StatefulWidget {
  const WorkoutPage({super.key, required this.database});
  final ForgeDatabase database;
  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> {
  late final WorkoutController controller;
  final note = TextEditingController();
  String? noteSession;
  final previousSets = <(String, ExerciseMeasurement, int), WorkoutSet?>{};
  late WorkoutView view;
  int focusIndex = 0;
  int focusSetIndex = 0;
  Timer? refreshTimer;

  @override
  void initState() {
    super.initState();
    controller = WorkoutController(widget.database);
    view =
        WorkoutView.values
            .where(
              (value) =>
                  value.name == widget.database.preference('workout_view'),
            )
            .firstOrNull ??
        WorkoutView.table;
    _syncNote();
    controller.addListener(_changed);
    refreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && noteSession != null) setState(() {});
    });
  }

  void _syncNote() {
    final session = controller.active;
    if (session?.id != noteSession) {
      previousSets.clear();
      noteSession = session?.id;
      note.text = session?.note ?? '';
      focusIndex = 0;
      focusSetIndex = 0;
    }
  }

  void _changed() {
    _syncNote();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    controller.removeListener(_changed);
    controller.dispose();
    note.dispose();
    super.dispose();
  }

  void _run(VoidCallback action) {
    try {
      action();
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ForgeStrings.of(context).saveError)),
      );
    }
  }

  Future<void> _chooseExercise(WorkoutSession session) async {
    final s = ForgeStrings.of(context);
    List<Exercise> available;
    try {
      available = controller.availableExercises;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.startupError)));
      }
      return;
    }
    if (!mounted) return;
    if (available.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.noAvailableExercises)));
      return;
    }
    var query = '';
    final selected = await showDialog<Exercise>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final needle = query.trim().toLowerCase();
          final matches = available.where(
            (exercise) =>
                exercise.name.toLowerCase().contains(needle) ||
                exercise.equipment.toLowerCase().contains(needle),
          );
          return SimpleDialog(
            title: Text(s.addToWorkout),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: TextField(
                  decoration: InputDecoration(
                    labelText: s.searchExercises,
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (value) => update(() => query = value),
                ),
              ),
              if (matches.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(s.noMatchingExercises),
                ),
              for (final exercise in matches)
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, exercise),
                  child: Text(exercise.name),
                ),
            ],
          );
        },
      ),
    );
    if (mounted && selected != null) {
      _run(() => controller.addExercise(session.id, selected.id));
    }
  }

  Future<void> _editSet(
    WorkoutExercise exercise, [
    WorkoutSet? existing,
  ]) async {
    final currentSets = controller.sets(exercise.id);
    final position = existing == null
        ? currentSets.length
        : currentSets.indexWhere((set) => set.id == existing.id);
    if (position < 0) return;
    final previous = controller.workouts.previousComparable(
      exercise.exerciseId,
      exercise.measurement,
      position,
    );
    final result = await showDialog<WorkoutSet>(
      context: context,
      builder: (_) => _SetDialog(
        exercise: exercise,
        existing: existing,
        initialValues: existing == null ? currentSets.lastOrNull : null,
        previous: previous,
        id: existing?.id ?? controller.newId(),
      ),
    );
    if (!mounted || result == null) return;
    _run(() {
      if (existing == null) {
        controller.addSet(exercise.id, result);
      } else {
        controller.updateSet(result);
      }
    });
  }

  Future<void> _finish(WorkoutSession session) async {
    final s = ForgeStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(s.finishPrompt),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.finishWorkout),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) _run(() => controller.finish(session.id));
  }

  Future<void> _discard(WorkoutSession session) async {
    final s = ForgeStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(s.discardPrompt),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(s.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(s.discardWorkout),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      _run(() => controller.discard(session.id));
    }
  }

  Future<void> _startRest(String sessionId, WorkoutExercise exercise) async {
    final selected = await showDialog<int>(
      context: context,
      builder: (_) => _RestDialog(
        initialSeconds: controller.defaultRestSeconds(exercise.exerciseId),
      ),
    );
    if (mounted && selected != null) {
      _run(
        () => controller.startRest(sessionId, exercise.exerciseId, selected),
      );
    }
  }

  Future<void> _history() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WorkoutHistoryPage(database: controller.database),
      ),
    );
    if (mounted) setState(previousSets.clear);
  }

  void _changeView(WorkoutView? next) {
    if (next == null) return;
    _run(() {
      widget.database.setPreference('workout_view', next.name);
      setState(() => view = next);
    });
  }

  Future<bool> _confirmRemoval(String message) async {
    final s = ForgeStrings.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(s.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(s.remove),
              ),
            ],
          ),
        ) ??
        false;
  }

  Widget _actions(
    ForgeStrings s, {
    required bool canMoveUp,
    required bool canMoveDown,
    required ValueChanged<_ItemAction> onSelected,
  }) => PopupMenuButton<_ItemAction>(
    tooltip: s.itemActions,
    onSelected: onSelected,
    itemBuilder: (context) => [
      PopupMenuItem(
        value: _ItemAction.up,
        enabled: canMoveUp,
        child: Text(s.moveUp),
      ),
      PopupMenuItem(
        value: _ItemAction.down,
        enabled: canMoveDown,
        child: Text(s.moveDown),
      ),
      PopupMenuItem(value: _ItemAction.remove, child: Text(s.remove)),
    ],
  );

  Future<void> _exerciseAction(
    _ItemAction action,
    String sessionId,
    WorkoutExercise exercise,
    int index,
  ) async {
    if (action == _ItemAction.remove) {
      if (!await _confirmRemoval(
            ForgeStrings.of(context).removeExercisePrompt,
          ) ||
          !mounted) {
        return;
      }
      _run(() => controller.removeExercise(sessionId, exercise.id));
      if (mounted) {
        setState(() {
          focusIndex = 0;
          focusSetIndex = 0;
        });
      }
    } else {
      final destination = index + (action == _ItemAction.up ? -1 : 1);
      _run(() => controller.moveExercise(sessionId, exercise.id, destination));
      if (mounted) {
        setState(() {
          focusIndex = destination;
          focusSetIndex = 0;
        });
      }
    }
  }

  Future<void> _setAction(
    _ItemAction action,
    WorkoutExercise exercise,
    WorkoutSet set,
    int index,
  ) async {
    if (action == _ItemAction.remove) {
      if (!await _confirmRemoval(ForgeStrings.of(context).removeSetPrompt) ||
          !mounted) {
        return;
      }
      _run(() => controller.removeSet(exercise.id, set.id));
      if (mounted) setState(() => focusSetIndex = 0);
    } else {
      final destination = index + (action == _ItemAction.up ? -1 : 1);
      _run(() => controller.moveSet(exercise.id, set.id, destination));
      if (mounted) setState(() => focusSetIndex = destination);
    }
  }

  Widget _exerciseCard(
    WorkoutExercise exercise,
    ForgeStrings s,
    String sessionId,
    int exerciseIndex,
    int exerciseCount,
  ) {
    final sets = controller.sets(exercise.id);
    WorkoutSet? previousAt(int index) {
      final key = (exercise.exerciseId, exercise.measurement, index);
      return previousSets.putIfAbsent(
        key,
        () => controller.workouts.previousComparable(key.$1, key.$2, key.$3),
      );
    }

    Widget summary(int index, WorkoutSet entry) {
      final previous = previousAt(index);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _setSummary(s, entry),
            style: view == WorkoutView.focus
                ? Theme.of(context).textTheme.headlineSmall
                : null,
          ),
          Text(
            previous == null
                ? s.noPrevious
                : s.previousResult(_setSummary(s, previous)),
          ),
        ],
      );
    }

    final visible = view == WorkoutView.focus && sets.isNotEmpty
        ? sets.indexed.where(
            (item) => item.$1 == focusSetIndex.clamp(0, sets.length - 1),
          )
        : sets.indexed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                exercise.name,
                style: view == WorkoutView.focus
                    ? Theme.of(context).textTheme.headlineSmall
                    : Theme.of(context).textTheme.titleLarge,
              ),
            ),
            _actions(
              s,
              canMoveUp: exerciseIndex > 0,
              canMoveDown: exerciseIndex < exerciseCount - 1,
              onSelected: (action) =>
                  _exerciseAction(action, sessionId, exercise, exerciseIndex),
            ),
          ],
        ),
        if (sets.isEmpty) Text(s.noSets),
        if (view == WorkoutView.focus && sets.isNotEmpty)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: s.previousSet,
                icon: const Icon(Icons.remove),
                onPressed: focusSetIndex > 0
                    ? () => setState(() => focusSetIndex--)
                    : null,
              ),
              IconButton(
                tooltip: s.nextSet,
                icon: const Icon(Icons.add),
                onPressed: focusSetIndex < sets.length - 1
                    ? () => setState(() => focusSetIndex++)
                    : null,
              ),
            ],
          ),
        if (view == WorkoutView.table && sets.isNotEmpty)
          _WorkoutSetTable(
            sets: sets,
            measurement: exercise.measurement,
            previous: previousAt,
            edit: (set) => _editSet(exercise, set),
            menu: (index, set) => _actions(
              s,
              canMoveUp: index > 0,
              canMoveDown: index < sets.length - 1,
              onSelected: (action) => _setAction(action, exercise, set, index),
            ),
          ),
        if (view != WorkoutView.table)
          for (final (index, entry) in visible)
            if (view == WorkoutView.mixed)
              ExpansionTile(
                title: Text(s.setLabel(index + 1)),
                subtitle: summary(index, entry),
                children: [
                  if (exercise.equipment.isNotEmpty)
                    ListTile(
                      title: Text(s.equipment),
                      subtitle: Text(exercise.equipment),
                    ),
                  ListTile(title: Text(entry.completed ? s.done : s.pending)),
                  TextButton(
                    onPressed: () => _editSet(exercise, entry),
                    child: Text(s.editSet),
                  ),
                  _actions(
                    s,
                    canMoveUp: index > 0,
                    canMoveDown: index < sets.length - 1,
                    onSelected: (action) =>
                        _setAction(action, exercise, entry, index),
                  ),
                ],
              )
            else
              ListTile(
                title: Text(s.setLabel(index + 1)),
                subtitle: summary(index, entry),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      entry.completed
                          ? Icons.check_circle_outline
                          : Icons.circle_outlined,
                      semanticLabel: entry.completed ? s.done : s.pending,
                    ),
                    _actions(
                      s,
                      canMoveUp: index > 0,
                      canMoveDown: index < sets.length - 1,
                      onSelected: (action) =>
                          _setAction(action, exercise, entry, index),
                    ),
                  ],
                ),
                onTap: () => _editSet(exercise, entry),
              ),
        OutlinedButton(
          onPressed: () => _editSet(exercise),
          child: Text(s.addSet),
        ),
        TextButton(
          onPressed: () => _startRest(sessionId, exercise),
          child: Text(s.startRest),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final session = controller.active;
    if (session == null) {
      return EmptyState(
        message: s.noWorkout,
        action: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton(
              onPressed: () => _run(controller.start),
              child: Text(s.startWorkout),
            ),
            TextButton(onPressed: _history, child: Text(s.history)),
          ],
        ),
      );
    }
    final exercises = controller.exercises(session.id);
    final remainingMs = controller.restRemaining(session.id)?.inMilliseconds;
    final remainingSeconds = remainingMs == null
        ? 0
        : (remainingMs.abs() + 999) ~/ 1000;
    final clock =
        '${(remainingSeconds ~/ 60).toString().padLeft(2, '0')}:${(remainingSeconds % 60).toString().padLeft(2, '0')}';
    final elapsedSeconds = DateTime.now()
        .toUtc()
        .difference(session.startedAt)
        .inSeconds
        .clamp(0, 1 << 40);
    final elapsedClock =
        '${(elapsedSeconds ~/ 3600).toString().padLeft(2, '0')}:${((elapsedSeconds ~/ 60) % 60).toString().padLeft(2, '0')}:${(elapsedSeconds % 60).toString().padLeft(2, '0')}';
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(s.elapsed(elapsedClock)),
            if (session.programName != null) Text(session.programName!),
            if (session.templateName != null)
              Text(
                session.templateName!,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            TextField(
              controller: note,
              decoration: InputDecoration(labelText: s.notes),
              maxLines: null,
              onChanged: (value) =>
                  _run(() => controller.saveNote(session.id, value)),
            ),
            TextButton(onPressed: _history, child: Text(s.history)),
            if (remainingMs != null)
              ExpansionTile(
                title: Text(
                  remainingMs < 0
                      ? s.restOvertime(clock)
                      : s.restRemaining(clock),
                ),
                children: [
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      if (controller.restTarget(session.id) != null)
                        TextButton(
                          onPressed: () =>
                              _run(() => controller.resetRest(session.id)),
                          child: Text(s.resetTimer),
                        ),
                      for (final seconds in [-30, -15, 15, 30])
                        TextButton(
                          onPressed: () => _run(
                            () => controller.adjustRest(session.id, seconds),
                          ),
                          child: Text(seconds > 0 ? '+$seconds' : '$seconds'),
                        ),
                      TextButton(
                        onPressed: () => _run(
                          () => controller.restPaused(session.id)
                              ? controller.resumeRest(session.id)
                              : controller.pauseRest(session.id),
                        ),
                        child: Text(
                          controller.restPaused(session.id)
                              ? s.resumeTimer
                              : s.pauseTimer,
                        ),
                      ),
                      TextButton(
                        onPressed: () => _run(controller.dismissRest),
                        child: Text(s.cancelRest),
                      ),
                    ],
                  ),
                ],
              ),
            const SizedBox(height: 16),
            DropdownButtonFormField<WorkoutView>(
              initialValue: view,
              decoration: InputDecoration(labelText: s.viewMode),
              items: [
                DropdownMenuItem(
                  value: WorkoutView.table,
                  child: Text(s.tableView),
                ),
                DropdownMenuItem(
                  value: WorkoutView.focus,
                  child: Text(s.focusView),
                ),
                DropdownMenuItem(
                  value: WorkoutView.mixed,
                  child: Text(s.mixedView),
                ),
              ],
              onChanged: _changeView,
            ),
            const SizedBox(height: 16),
            if (view == WorkoutView.focus && exercises.isNotEmpty) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: s.previousExercise,
                    icon: const Icon(Icons.chevron_left),
                    onPressed: focusIndex > 0
                        ? () => setState(() {
                            focusIndex--;
                            focusSetIndex = 0;
                          })
                        : null,
                  ),
                  IconButton(
                    tooltip: s.nextExercise,
                    icon: const Icon(Icons.chevron_right),
                    onPressed: focusIndex < exercises.length - 1
                        ? () => setState(() {
                            focusIndex++;
                            focusSetIndex = 0;
                          })
                        : null,
                  ),
                ],
              ),
              _exerciseCard(
                exercises[focusIndex.clamp(0, exercises.length - 1)],
                s,
                session.id,
                focusIndex.clamp(0, exercises.length - 1),
                exercises.length,
              ),
            ] else
              for (final (index, exercise) in exercises.indexed)
                _exerciseCard(exercise, s, session.id, index, exercises.length),
            OutlinedButton(
              onPressed: () => _chooseExercise(session),
              child: Text(s.addToWorkout),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => _finish(session),
              child: Text(s.finishWorkout),
            ),
            TextButton(
              onPressed: () => _discard(session),
              child: Text(s.discardWorkout),
            ),
          ],
        ),
      ),
    );
  }
}

class _RestDialog extends StatefulWidget {
  const _RestDialog({required this.initialSeconds});
  final int initialSeconds;
  @override
  State<_RestDialog> createState() => _RestDialogState();
}

class _RestDialogState extends State<_RestDialog> {
  final form = GlobalKey<FormState>();
  late final TextEditingController seconds;
  @override
  void initState() {
    super.initState();
    seconds = TextEditingController(text: widget.initialSeconds.toString());
  }

  @override
  void dispose() {
    seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    return AlertDialog(
      title: Text(s.startRest),
      content: Form(
        key: form,
        child: TextFormField(
          controller: seconds,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: s.restSeconds),
          validator: (value) {
            final n = int.tryParse(value?.trim() ?? '');
            return n == null || n < 1 || n > 86400 ? s.invalidRest : null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, int.parse(seconds.text.trim()));
            }
          },
          child: Text(s.startRest),
        ),
      ],
    );
  }
}

String _setSummary(ForgeStrings s, WorkoutSet set) {
  final values = <String>[
    if (set.loadKg != null) s.loadValue(set.loadKg.toString()),
    if (set.repetitions != null) s.repValue(set.repetitions.toString()),
    if (set.durationSeconds != null)
      s.timeValue(set.durationSeconds.toString()),
    if (set.distanceMeters != null)
      s.distanceValue(set.distanceMeters.toString()),
  ];
  return values.isEmpty ? s.noRecordedValues : values.join(' · ');
}

class _SetDialog extends StatefulWidget {
  const _SetDialog({
    required this.exercise,
    required this.id,
    this.existing,
    this.initialValues,
    this.previous,
    this.showPrevious = true,
  });
  final WorkoutExercise exercise;
  final WorkoutSet? existing;
  final WorkoutSet? initialValues;
  final WorkoutSet? previous;
  final bool showPrevious;
  final String id;
  @override
  State<_SetDialog> createState() => _SetDialogState();
}

class _SetDialogState extends State<_SetDialog> {
  final form = GlobalKey<FormState>();
  late final TextEditingController load, reps, duration, distance;
  late bool completed;
  @override
  void initState() {
    super.initState();
    load = TextEditingController(
      text: (widget.existing ?? widget.initialValues)?.loadKg?.toString() ?? '',
    );
    reps = TextEditingController(
      text:
          (widget.existing ?? widget.initialValues)?.repetitions?.toString() ??
          '',
    );
    duration = TextEditingController(
      text:
          (widget.existing ?? widget.initialValues)?.durationSeconds
              ?.toString() ??
          '',
    );
    distance = TextEditingController(
      text:
          (widget.existing ?? widget.initialValues)?.distanceMeters
              ?.toString() ??
          '',
    );
    completed = widget.existing?.completed ?? false;
  }

  @override
  void dispose() {
    load.dispose();
    reps.dispose();
    duration.dispose();
    distance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final mode = widget.exercise.measurement;
    String? validate(String? value, {bool integer = false}) {
      if (value == null || value.trim().isEmpty) return null;
      final number = integer
          ? int.tryParse(value.trim())
          : double.tryParse(value.trim());
      return number == null || !number.isFinite || number < 0
          ? s.invalidNumber
          : null;
    }

    Widget field(
      TextEditingController controller,
      String label, {
      bool integer = false,
    }) => Row(
      children: [
        Expanded(
          child: TextFormField(
            controller: controller,
            decoration: InputDecoration(labelText: label),
            keyboardType: TextInputType.numberWithOptions(decimal: !integer),
            validator: (value) => validate(value, integer: integer),
          ),
        ),
        for (final direction in [-1, 1])
          IconButton(
            tooltip: direction < 0
                ? s.decreaseValue(label)
                : s.increaseValue(label),
            icon: Icon(direction < 0 ? Icons.remove : Icons.add),
            onPressed: () {
              final current = double.tryParse(controller.text.trim());
              if (controller.text.trim().isNotEmpty &&
                  (current == null ||
                      !current.isFinite ||
                      current < 0 ||
                      (integer && current != current.truncateToDouble()))) {
                return;
              }
              final adjusted = (current ?? 0) + direction * (integer ? 1 : 0.5);
              final value = adjusted < 0 ? 0 : adjusted;
              controller.text = integer
                  ? value.toInt().toString()
                  : value.toString();
            },
          ),
      ],
    );
    return AlertDialog(
      title: Text(widget.existing == null ? s.addSet : s.editSet),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.showPrevious) Text(s.previousPerformance),
              if (widget.showPrevious)
                Text(
                  widget.previous == null
                      ? s.noPrevious
                      : _setSummary(s, widget.previous!),
                ),
              if (mode == ExerciseMeasurement.loadReps ||
                  mode == ExerciseMeasurement.assisted)
                field(load, s.loadKg),
              if (mode == ExerciseMeasurement.loadReps ||
                  mode == ExerciseMeasurement.assisted ||
                  mode == ExerciseMeasurement.bodyweight)
                field(reps, s.reps, integer: true),
              if (mode == ExerciseMeasurement.time)
                field(duration, s.seconds, integer: true),
              if (mode == ExerciseMeasurement.distance)
                field(distance, s.meters),
              SwitchListTile(
                title: Text(s.completed),
                value: completed,
                onChanged: (value) => setState(() => completed = value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        FilledButton(
          onPressed: () {
            if (!form.currentState!.validate()) return;
            final missing = switch (mode) {
              ExerciseMeasurement.loadReps || ExerciseMeasurement.assisted =>
                load.text.trim().isEmpty || reps.text.trim().isEmpty,
              ExerciseMeasurement.bodyweight => reps.text.trim().isEmpty,
              ExerciseMeasurement.time => duration.text.trim().isEmpty,
              ExerciseMeasurement.distance => distance.text.trim().isEmpty,
            };
            if (completed && missing) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(s.missingMeasurement)));
              return;
            }
            Navigator.pop(
              context,
              WorkoutSet(
                id: widget.id,
                loadKg: double.tryParse(load.text.trim()),
                repetitions: int.tryParse(reps.text.trim()),
                durationSeconds: int.tryParse(duration.text.trim()),
                distanceMeters: double.tryParse(distance.text.trim()),
                completed: completed,
              ),
            );
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}
