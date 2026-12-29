import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/empty_state.dart';
import '../../../core/forge_components.dart';

import 'package:flutter/services.dart'
    show
        Clipboard,
        ClipboardData,
        FilteringTextInputFormatter,
        HapticFeedback,
        TextInputFormatter;

import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';
import '../../backup/presentation/backup_page.dart';
import '../application/now_playing.dart';
import '../application/progression.dart';
import '../application/workout_controller.dart';
import 'exercise_page.dart';
import 'exercise_picker.dart';
import 'vinyl_disc.dart';
import 'warmup_sheet.dart';
import 'equipment_icon.dart';

part 'workout_history_page.dart';
part 'workout_set_table.dart';

String setTypeLabel(BuildContext c, TrainingSetType type) => switch (type) {
  TrainingSetType.working => tr(c, 'Working set', '正式組'),
  TrainingSetType.warmup => tr(c, 'Warm-up set', '暖身組'),
  TrainingSetType.top => tr(c, 'Top set', '頂組'),
  TrainingSetType.backoff => tr(c, 'Back-off set', '回退組'),
  TrainingSetType.drop => tr(c, 'Drop set', '遞減組'),
  TrainingSetType.restPause => tr(c, 'Rest-pause set', '休息暫停組'),
  TrainingSetType.cluster => tr(c, 'Cluster set', '叢集組'),
};

/// Elapsed workout time, always derived from the persisted [startedAt]
/// timestamp so backgrounding or reloading never drifts. Ticks on its own
/// timer, independent of the rest-timer refresh.
class _ElapsedClock extends StatefulWidget {
  const _ElapsedClock({required this.startedAt, this.style});
  final DateTime startedAt;
  final TextStyle? style;
  @override
  State<_ElapsedClock> createState() => _ElapsedClockState();
}

class _ElapsedClockState extends State<_ElapsedClock>
    with WidgetsBindingObserver {
  Timer? _timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = DateTime.now()
        .toUtc()
        .difference(widget.startedAt)
        .inSeconds
        .clamp(0, 1 << 40);
    String two(int n) => n.toString().padLeft(2, '0');
    return Text(
      '${two(seconds ~/ 3600)}:${two((seconds ~/ 60) % 60)}:${two(seconds % 60)}',
      style: widget.style?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

enum WorkoutView { table, focus, mixed }

enum _ItemAction { up, down, duplicate, remove }

class WorkoutPage extends StatefulWidget {
  const WorkoutPage({super.key, required this.database, this.nowPlaying});
  final ForgeDatabase database;

  /// Injectable for tests; defaults to the Android media bridge.
  final NowPlayingService? nowPlaying;
  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> with WidgetsBindingObserver {
  late final WorkoutController controller;
  late final NowPlayingService music = widget.nowPlaying ?? NowPlayingService();
  NowPlayingState nowPlaying = const NowPlayingState();
  StreamSubscription<NowPlayingState>? musicSub;

  bool get musicDiscOn =>
      music.supported && widget.database.preference('music_disc') != 'false';

  void _watchMusic() {
    if (!musicDiscOn || musicSub != null) return;
    musicSub = music.watch().listen((state) {
      if (mounted && state != nowPlaying) {
        setState(() => nowPlaying = state);
      }
    });
    music.current().then((state) {
      if (mounted && state != nowPlaying) {
        setState(() => nowPlaying = state);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from the notification-access settings page: pick up
    // the grant (and whatever is playing) right away.
    if (state == AppLifecycleState.resumed) {
      musicSub?.cancel();
      musicSub = null;
      _watchMusic();
    }
  }

  final note = TextEditingController();
  String? noteSession;
  final previousSets =
      <(String, ExerciseMeasurement, int, bool), WorkoutSet?>{};

  /// Last-session sets + all-time record per exercise, for the
  /// progression suggestion and PR marking. Finished history only, so
  /// it cannot change mid-workout; cleared with the session.
  final historyCache = <String, ExerciseHistory>{};
  late WorkoutView view;
  int focusIndex = 0;
  int focusSetIndex = 0;

  /// Rest timer shows as a slim pill; full controls expand on tap.
  /// Collapses again once the timer ends or is dismissed.
  bool restExpanded = false;
  Timer? refreshTimer;
  Timer? expiry;
  DateTime? tracked;
  void watchRest() {
    final id = noteSession;
    final end = id == null ? null : controller.restDeadline(id);
    if (end == tracked && (end == null || end.isAfter(DateTime.now()))) return;
    expiry?.cancel();
    tracked = end;
    if (end == null || id == null) return;
    final wait = end.difference(DateTime.now().toUtc());
    expiry = Timer(wait, () {
      if (!mounted || noteSession != id) return;
      tracked = null;
      if (controller.restDeadline(id) != end) {
        watchRest();
        return;
      }
      if ((controller.restRemaining(id)?.inMilliseconds ?? 1) > 0) {
        watchRest();
        return;
      }
      _run(controller.dismissRest);
      if (wait > Duration.zero &&
          widget.database.preference('haptic_enabled') != 'false') {
        HapticFeedback.mediumImpact();
      }
    });
  }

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
        WorkoutView.mixed;
    _syncNote();
    controller.addListener(_changed);
    WidgetsBinding.instance.addObserver(this);
    _watchMusic();
    watchRest();
    refreshTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || noteSession == null) return;
      // Only the rest countdown needs a per-second rebuild (elapsed time
      // has its own clock); rebuilding the whole page — and re-running its
      // database reads — every second of a workout is wasted work. Rest
      // starting/pausing/resuming notifies through the controller.
      final remaining = controller.restRemaining(noteSession!);
      if (remaining == null) return;
      watchRest();
      if (remaining.inMilliseconds <= 0 &&
          controller.restPaused(noteSession!)) {
        _run(controller.dismissRest);
        return;
      }
      if (!controller.restPaused(noteSession!)) setState(() {});
    });
  }

  void _syncNote() {
    final session = controller.active;
    if (session?.id != noteSession) {
      previousSets.clear();
      historyCache.clear();
      noteSession = session?.id;
      note.text = session?.note ?? '';
      focusIndex = 0;
      focusSetIndex = 0;
    }
  }

  void _changed() {
    _syncNote();
    _watchMusic();
    watchRest();
    if (noteSession == null || controller.restRemaining(noteSession!) == null) {
      restExpanded = false;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    expiry?.cancel();
    musicSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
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
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(s.exercises)),
            body: ExercisePage(database: widget.database),
          ),
        ),
      );
      if (!mounted) return;
      available = controller.availableExercises;
      if (available.isEmpty) return;
    }
    final selected = await pickExercises(
      context,
      exercises: available,
      recent: controller.workouts.recentExerciseIds(),
      multiple: false,
    );
    if (mounted && selected != null && selected.isNotEmpty) {
      _run(() => controller.addExercise(session.id, selected.first.id));
      final added = controller.exercises(session.id).lastOrNull;
      if (added != null && controller.sets(added.id).isEmpty) {
        _appendSet(added);
      }
      setState(() {
        focusIndex = controller.exercises(session.id).length - 1;
        focusSetIndex = 0;
      });
    }
  }

  /// Swap this exercise for a same-muscle alternative, keeping planned sets.
  /// Only offered before any set is completed (enforced again in the repo).
  Future<void> _swapExercise(String sessionId, WorkoutExercise exercise) async {
    final available = controller.availableExercises;
    final muscle = available
        .where((x) => x.id == exercise.exerciseId)
        .firstOrNull
        ?.muscle;
    final inSession = {
      for (final x in controller.exercises(sessionId)) x.exerciseId,
    };
    final candidates = [
      for (final x in available)
        if (!inSession.contains(x.id) &&
            (muscle == null || muscle.isEmpty || x.muscle == muscle))
          x,
    ];
    if (candidates.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(context, 'No same-muscle alternative available', '沒有同肌群的替代動作'),
            ),
          ),
        );
      }
      return;
    }
    final selected = await pickExercises(
      context,
      exercises: candidates,
      recent: controller.workouts.recentExerciseIds(),
      multiple: false,
    );
    if (!mounted || selected == null || selected.isEmpty) return;
    _run(
      () => controller.workouts.replaceExercise(
        sessionId,
        exercise.id,
        selected.first.id,
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _warmup(WorkoutExercise exercise) async {
    final sets = controller.sets(exercise.id);
    if (sets.isEmpty ||
        sets.any((s) => s.completed || s.type == TrainingSetType.warmup)) {
      return;
    }
    final working = sets
        .where((s) => s.type != TrainingSetType.warmup)
        .firstOrNull;
    final prior = controller.workouts.previousComparable(
      exercise.exerciseId,
      exercise.measurement,
      0,
    );
    final initial = working?.loadKg ?? prior?.loadKg;
    final bar = exercise.equipment.toLowerCase() == 'barbell';
    final rows = await showWarmupPlanner(
      context,
      exerciseName: exercise.name,
      workingKg: initial,
      minimumKg: bar ? 20 : 0,
      incrementKg: 2.5,
    );
    if (!mounted || rows == null || rows.isEmpty) return;
    _run(
      () => controller.insertWarmups(exercise.id, [
        for (final r in rows)
          WorkoutSet(
            id: controller.newId(),
            loadKg: r.kg,
            repetitions: r.reps,
            type: TrainingSetType.warmup,
            note: '${r.percent}% of working weight (rounded)',
          ),
      ]),
    );
    if (mounted && view == WorkoutView.focus) setState(() => focusSetIndex = 0);
  }

  WorkoutSet? _comparable(
    WorkoutExercise exercise,
    List<WorkoutSet> sets,
    int index, {
    bool? warmup,
  }) {
    final isWarmup =
        warmup ??
        (index < sets.length && sets[index].type == TrainingSetType.warmup);
    final ordinal = sets
        .take(index)
        .where((s) => (s.type == TrainingSetType.warmup) == isWarmup)
        .length;
    final key = (exercise.exerciseId, exercise.measurement, ordinal, isWarmup);
    return previousSets.putIfAbsent(
      key,
      () => controller.workouts.previousComparable(
        key.$1,
        key.$2,
        key.$3,
        warmup: key.$4,
      ),
    );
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
    final previous = _comparable(exercise, currentSets, position);
    final result = await showDialog<WorkoutSet>(
      context: context,
      builder: (_) => _SetDialog(
        exercise: exercise,
        existing: existing,
        initialValues: existing == null
            ? (currentSets
                      .where((s) => s.type != TrainingSetType.warmup)
                      .lastOrNull ??
                  previous)
            : null,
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
      if (result.completed && existing?.completed != true) {
        _afterComplete(exercise);
        _maybeCelebratePr(exercise, result);
      }
    });
  }

  bool _hasMeasurements(WorkoutExercise exercise, WorkoutSet set) =>
      switch (exercise.measurement) {
        ExerciseMeasurement.loadReps || ExerciseMeasurement.assisted =>
          set.loadKg != null && set.repetitions != null,
        ExerciseMeasurement.bodyweight => set.repetitions != null,
        ExerciseMeasurement.time => set.durationSeconds != null,
        ExerciseMeasurement.distance =>
          set.durationSeconds != null || set.distanceMeters != null,
      };
  void _afterComplete(WorkoutExercise exercise) {
    final session = controller.active;
    if (session == null) return;
    if (widget.database.preference('haptic_enabled') != 'false') {
      HapticFeedback.selectionClick();
    }
    if (widget.database.preference('auto_rest') != 'false') {
      controller.startRest(
        session.id,
        exercise.exerciseId,
        controller.defaultRestSeconds(exercise.exerciseId),
      );
    }
  }

  void _quickValue(
    WorkoutExercise exercise,
    WorkoutSet set,
    String field,
    num? value,
  ) {
    final latest = controller
        .sets(exercise.id)
        .where((v) => v.id == set.id)
        .firstOrNull;
    if (latest == null || latest.completed) return;
    _run(
      () => controller.updateSet(
        WorkoutSet(
          id: latest.id,
          loadKg: field == 'load' ? value?.toDouble() : latest.loadKg,
          repetitions: field == 'reps' ? value?.toInt() : latest.repetitions,
          durationSeconds: field == 'duration'
              ? value?.toInt()
              : latest.durationSeconds,
          distanceMeters: field == 'distance'
              ? value?.toDouble()
              : latest.distanceMeters,
          type: latest.type,
          rir: latest.rir,
          rpe: field == 'rpe' ? value?.toDouble() : latest.rpe,
          failure: latest.failure,
          technique: latest.technique,
          note: latest.note,
        ),
      ),
    );
  }

  void _appendSet(WorkoutExercise exercise) {
    final sets = controller.sets(exercise.id);
    final prior =
        sets.where((s) => s.type != TrainingSetType.warmup).lastOrNull ??
        _comparable(exercise, sets, sets.length, warmup: false);
    _run(
      () => controller.addSet(
        exercise.id,
        WorkoutSet(
          id: controller.newId(),
          loadKg: prior?.loadKg,
          repetitions: prior?.repetitions,
          durationSeconds: prior?.durationSeconds,
          distanceMeters: prior?.distanceMeters,
        ),
      ),
    );
    if (view == WorkoutView.focus && mounted) {
      setState(() => focusSetIndex = controller.sets(exercise.id).length - 1);
    }
  }

  WorkoutSet _withPrevious(
    WorkoutSet set,
    WorkoutSet prior, {
    required bool overwrite,
  }) => WorkoutSet(
    id: set.id,
    loadKg: overwrite ? prior.loadKg : set.loadKg ?? prior.loadKg,
    repetitions: overwrite
        ? prior.repetitions
        : set.repetitions ?? prior.repetitions,
    durationSeconds: overwrite
        ? prior.durationSeconds
        : set.durationSeconds ?? prior.durationSeconds,
    distanceMeters: overwrite
        ? prior.distanceMeters
        : set.distanceMeters ?? prior.distanceMeters,
    completed: set.completed,
    type: set.type,
    rir: set.rir,
    rpe: set.rpe,
    failure: set.failure,
    technique: set.technique,
    note: set.note,
  );

  /// Copy last time's result into this set in one tap.
  void _fillPrevious(WorkoutExercise exercise, int index, WorkoutSet set) {
    final sets = controller.sets(exercise.id);
    final latest = sets.where((v) => v.id == set.id).firstOrNull;
    if (latest == null || latest.completed) return;
    final prior = _comparable(exercise, sets, index);
    if (prior == null) return;
    if (widget.database.preference('haptic_enabled') != 'false') {
      HapticFeedback.selectionClick();
    }
    _run(
      () => controller.updateSet(_withPrevious(latest, prior, overwrite: true)),
    );
  }

  ExerciseHistory _historyFor(WorkoutExercise exercise) =>
      historyCache.putIfAbsent(
        exercise.exerciseId,
        () => exerciseHistory(controller.workouts, exercise.exerciseId),
      );

  /// Next-load suggestion from last time; load/reps and bodyweight only
  /// (assisted load works the other way, time/distance have no load step).
  ProgressionSuggestion? _suggestionFor(WorkoutExercise exercise) {
    if (exercise.measurement != ExerciseMeasurement.loadReps &&
        exercise.measurement != ExerciseMeasurement.bodyweight) {
      return null;
    }
    return suggestNext(
      lastSets: _historyFor(exercise).lastSets,
      targetRepsMin: exercise.targetRepsMin,
      targetRepsMax: exercise.targetRepsMax,
    );
  }

  /// One tap: put the suggested load/reps into every pending working
  /// set. Completed and warm-up sets are never touched.
  void _applySuggestion(
    WorkoutExercise exercise,
    ProgressionSuggestion suggestion,
  ) {
    if (widget.database.preference('haptic_enabled') != 'false') {
      HapticFeedback.selectionClick();
    }
    _run(() {
      for (final set in controller.sets(exercise.id)) {
        if (set.completed || set.type == TrainingSetType.warmup) continue;
        controller.updateSet(
          WorkoutSet(
            id: set.id,
            loadKg: suggestion.loadKg ?? set.loadKg,
            repetitions: suggestion.repetitions,
            durationSeconds: set.durationSeconds,
            distanceMeters: set.distanceMeters,
            type: set.type,
            rir: set.rir,
            rpe: set.rpe,
            failure: set.failure,
            technique: set.technique,
            note: set.note,
          ),
        );
      }
    });
  }

  /// How [set] stands against the record: the all-time best, raised by
  /// any better set already completed in this workout, so only the best
  /// set of the day carries the PR mark.
  PrProximity _prStateFor(
    WorkoutExercise exercise,
    List<WorkoutSet> sets,
    WorkoutSet set,
  ) {
    if (exercise.measurement != ExerciseMeasurement.loadReps ||
        set.type == TrainingSetType.warmup) {
      return PrProximity.none;
    }
    var record = _historyFor(exercise).record;
    for (final other in sets) {
      if (other.id == set.id ||
          !other.completed ||
          other.type == TrainingSetType.warmup ||
          other.loadKg == null ||
          other.loadKg! <= 0 ||
          other.repetitions == null ||
          other.repetitions! <= 0) {
        continue;
      }
      final event = PrEvent(DateTime.now(), other.loadKg!, other.repetitions!);
      if (record == null || event.beats(record)) record = event;
    }
    return prProximity(
      loadKg: set.loadKg,
      repetitions: set.repetitions,
      record: record,
    );
  }

  /// Restrained PR moment: one short line, no confetti. The set row
  /// keeps a small PR mark afterwards (see the set table).
  void _maybeCelebratePr(WorkoutExercise exercise, WorkoutSet set) {
    if (!mounted ||
        exercise.measurement != ExerciseMeasurement.loadReps ||
        set.type == TrainingSetType.warmup) {
      return;
    }
    final record = _historyFor(exercise).record;
    if (record == null) return; // first-ever record needs no fanfare
    final state = prProximity(
      loadKg: set.loadKg,
      repetitions: set.repetitions,
      record: record,
    );
    if (state != PrProximity.newRecord) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 3),
          content: Text(
            '${tr(context, 'New PR', '新 PR')} · '
            '${movementLabel(context, exercise.exerciseId, exercise.name)} '
            '${_trimNum(set.loadKg!)} kg × ${set.repetitions}',
          ),
        ),
      );
  }

  /// Delete now, offer Undo — no confirmation dialog in the way.
  void _removeSetWithUndo(WorkoutExercise exercise, WorkoutSet set, int index) {
    final latest = controller
        .sets(exercise.id)
        .where((v) => v.id == set.id)
        .firstOrNull;
    if (latest == null) return;
    _run(() => controller.removeSet(exercise.id, latest.id));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 4),
          content: Text(tr(context, 'Set deleted', '已刪除組別')),
          action: SnackBarAction(
            label: tr(context, 'Undo', '復原'),
            onPressed: () => _run(() {
              controller.addSet(exercise.id, latest);
              final count = controller.sets(exercise.id).length;
              controller.moveSet(
                exercise.id,
                latest.id,
                index.clamp(0, count - 1),
              );
            }),
          ),
        ),
      );
  }

  void _toggleComplete(WorkoutExercise exercise, WorkoutSet set) {
    set =
        controller.sets(exercise.id).where((v) => v.id == set.id).firstOrNull ??
        set;
    var effective = set;
    if (!set.completed && !_hasMeasurements(exercise, set)) {
      // Checking an empty set means "same as last time": fill the gaps from
      // the previous result and complete in the same tap. Only fall back to
      // the editor when there is nothing to copy.
      final sets = controller.sets(exercise.id);
      final index = sets.indexWhere((v) => v.id == set.id);
      final prior = index < 0 ? null : _comparable(exercise, sets, index);
      if (prior != null) {
        effective = _withPrevious(set, prior, overwrite: false);
      }
      if (!_hasMeasurements(exercise, effective)) {
        _editSet(exercise, set);
        return;
      }
    }
    _run(() {
      controller.updateSet(effective.withCompletion(!set.completed));
      if (!set.completed) {
        _afterComplete(exercise);
        _maybeCelebratePr(exercise, effective);
        if (view == WorkoutView.focus &&
            widget.database.preference('auto_advance_focus') != 'false') {
          final session = controller.active;
          if (session != null) {
            final list = controller.exercises(session.id);
            final current = list.indexWhere((e) => e.id == exercise.id);
            for (var i = current; i >= 0 && i < list.length; i++) {
              final pending = controller.sets(list[i].id);
              final start = i == current
                  ? pending.indexWhere((v) => v.id == set.id) + 1
                  : 0;
              final next = pending.indexWhere((v) => !v.completed, start);
              if (next >= 0) {
                setState(() {
                  focusIndex = i;
                  focusSetIndex = next;
                });
                break;
              }
            }
          }
        }
      }
    });
  }

  Future<void> _finish(WorkoutSession session) async {
    final s = ForgeStrings.of(context);
    final exercises = controller.exercises(session.id);
    final rows = [
      for (final e in exercises)
        for (final (i, set) in controller.sets(e.id).indexed)
          if (set.completed) (e, i, set),
    ];
    final completed = rows.length,
        working = rows.where((r) => r.$3.type != TrainingSetType.warmup).length;
    // Sets still unchecked (and exercises with no sets at all) are easy to
    // lose by tapping Finish out of habit, so the summary names them and
    // the confirm button says what it really does.
    final pending = <(WorkoutExercise, int)>[];
    for (final e in exercises) {
      final sets = controller.sets(e.id);
      final left = sets.where((v) => !v.completed).length;
      if (left > 0 || sets.isEmpty) pending.add((e, left));
    }
    final pendingSets = pending.fold<int>(0, (n, r) => n + r.$2);
    final volume = rows
        .where(
          (r) =>
              r.$1.measurement == ExerciseMeasurement.loadReps &&
              r.$3.type != TrainingSetType.warmup,
        )
        .fold<double>(
          0,
          (n, r) => n + (r.$3.loadKg ?? 0) * (r.$3.repetitions ?? 0),
        );
    final duration = DateTime.now()
        .toUtc()
        .difference(session.startedAt)
        .inMinutes;
    final same = controller.workouts
        .history()
        .where(
          (h) =>
              session.templateId != null && h.templateId == session.templateId,
        )
        .firstOrNull;
    final previousRows = same == null
        ? <WorkoutSet>[]
        : [
            for (final e in controller.workouts.exercises(same.id))
              ...controller.workouts.sets(e.id).where((v) => v.completed),
          ];
    final priorRecords = <String, (double, int)>{};
    for (final h in controller.workouts.history()) {
      for (final e in controller.workouts.exercises(h.id)) {
        if (e.measurement != ExerciseMeasurement.loadReps) continue;
        for (final v
            in controller.workouts
                .sets(e.id)
                .where(
                  (x) =>
                      x.completed &&
                      x.type != TrainingSetType.warmup &&
                      x.loadKg != null &&
                      x.repetitions != null,
                )) {
          final old = priorRecords[e.exerciseId];
          if (old == null ||
              v.loadKg! > old.$1 ||
              v.loadKg == old.$1 && v.repetitions! > old.$2) {
            priorRecords[e.exerciseId] = (v.loadKg!, v.repetitions!);
          }
        }
      }
    }
    final best = <String, (WorkoutExercise, WorkoutSet)>{};
    for (final r in rows) {
      final e = r.$1, v = r.$3;
      if (e.measurement != ExerciseMeasurement.loadReps ||
          v.type == TrainingSetType.warmup ||
          v.loadKg == null ||
          v.repetitions == null) {
        continue;
      }
      final prior = best[e.exerciseId]?.$2;
      if (prior == null ||
          v.loadKg! > prior.loadKg! ||
          v.loadKg == prior.loadKg && v.repetitions! > prior.repetitions!) {
        best[e.exerciseId] = (e, v);
      }
    }
    final prs = best.values.where((r) {
      final prior = priorRecords[r.$1.exerciseId];
      return prior == null ||
          r.$2.loadKg! > prior.$1 ||
          r.$2.loadKg == prior.$1 && r.$2.repetitions! > prior.$2;
    }).toList();
    final copyText = _workoutCopyText(
      context,
      strings: s,
      name: session.templateName ?? tr(context, 'Workout', '訓練'),
      startedAt: session.startedAt,
      durationMinutes: duration,
      totalSets: completed,
      volumeKg: volume,
      entries: [for (final e in exercises) (e, controller.sets(e.id))],
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Workout summary', '訓練摘要')),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  session.templateName ?? tr(ctx, 'Workout', '訓練'),
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                if (pending.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 18,
                        color: Theme.of(ctx).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          pendingSets > 0
                              ? tr(
                                  ctx,
                                  pendingSets == 1
                                      ? '1 set not done yet: '
                                      : '$pendingSets sets not done yet: ',
                                  '還有 $pendingSets 組未完成：',
                                )
                              : tr(ctx, 'No sets logged for: ', '這些動作還沒有組別：'),
                          style: Theme.of(ctx).textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 26, top: 2),
                    child: Text(
                      [
                        for (final r in pending)
                          r.$2 > 0
                              ? '${movementLabel(ctx, r.$1.exerciseId, r.$1.name)} (${r.$2})'
                              : movementLabel(ctx, r.$1.exerciseId, r.$1.name),
                      ].join(' · '),
                      style: Theme.of(ctx).textTheme.bodySmall,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: [
                    Text('$duration min'),
                    Text(
                      '$completed ${tr(ctx, completed == 1 ? 'completed set' : 'completed sets', '完成組數')}',
                    ),
                    Text(
                      '$working ${tr(ctx, working == 1 ? 'non-warmup set' : 'non-warmup sets', '非暖身組')}',
                    ),
                    Text(
                      '${volume.toStringAsFixed(1)} kg ${tr(ctx, 'working volume', '正式組訓練量')}',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  tr(ctx, 'Intensity', '強度'),
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                Text(
                  '${rows.where((r) => r.$3.failure).length} ${tr(ctx, rows.where((r) => r.$3.failure).length == 1 ? 'failure set' : 'failure sets', '力竭組')}',
                ),
                if (rows.any((r) => r.$3.rir != null))
                  Text(
                    'RIR avg ${(rows.where((r) => r.$3.rir != null).fold<int>(0, (n, r) => n + r.$3.rir!) / rows.where((r) => r.$3.rir != null).length).toStringAsFixed(1)}',
                  ),
                if (rows.any((r) => r.$3.rpe != null)) ...[
                  Text(
                    'RPE avg ${(rows.where((r) => r.$3.rpe != null).fold<double>(0, (n, r) => n + r.$3.rpe!) / rows.where((r) => r.$3.rpe != null).length).toStringAsFixed(1)}',
                  ),
                  Text(
                    tr(
                      ctx,
                      'RPE = how hard sets felt (10 = max effort)',
                      'RPE = 每組的吃力程度（10 = 極限）',
                    ),
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  tr(ctx, 'Previous same template', '上次相同課表'),
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                Text(
                  same == null
                      ? tr(ctx, 'No comparable workout yet', '尚無可比較紀錄')
                      : '${previousRows.length} → $completed ${tr(ctx, completed == 1 ? 'completed set' : 'completed sets', '完成組數')}',
                ),
                if (prs.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    tr(ctx, 'New weight / rep records', '新重量／次數紀錄'),
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  for (final r in prs)
                    Text(
                      '${movementLabel(ctx, r.$1.exerciseId, r.$1.name)}: ${_setSummary(s, r.$2)}',
                    ),
                ],
                const SizedBox(height: 12),
                Text(
                  tr(ctx, 'Completed sets', '完成組別'),
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                for (final r in rows) ...[
                  const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${movementLabel(ctx, r.$1.exerciseId, r.$1.name)} · ${s.setLabel(r.$2 + 1)}',
                        ),
                        Text(_setSummary(s, r.$3)),
                        if (_comparable(r.$1, controller.sets(r.$1.id), r.$2)
                            case final WorkoutSet prev)
                          Text(
                            s.previousResult(_setSummary(s, prev)),
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ],
                if (rows.isEmpty)
                  Text(
                    tr(
                      ctx,
                      'No sets are marked complete. You can go back and finish logging.',
                      '沒有已完成組別，可返回繼續紀錄。',
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  tr(
                    ctx,
                    'Notes are saved from the workout screen.',
                    '備註取自訓練畫面。',
                  ),
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _SaveAsTemplateButton(
                    database: widget.database,
                    defaultName: session.templateName == null
                        ? tr(ctx, 'Workout', '訓練')
                        : s.copyName(session.templateName!),
                    entries: [
                      for (final e in exercises) (e, controller.sets(e.id)),
                    ],
                    preferredProgramId: session.programId,
                  ),
                ),
                Text(s.finishPrompt),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              pending.isEmpty
                  ? tr(ctx, 'Edit workout', '返回編輯')
                  : tr(ctx, 'Keep training', '繼續訓練'),
            ),
          ),
          _CopySummaryButton(text: copyText),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              pending.isEmpty
                  ? tr(ctx, 'Save & finish', '儲存並結束')
                  : tr(ctx, 'Finish anyway', '仍要結束'),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    _run(() => controller.finish(session.id));
    if (mounted && controller.active == null) Navigator.of(context).maybePop();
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
      if (controller.active == null && mounted) Navigator.maybePop(context);
    }
  }

  Future<void> _startRest(String sessionId, WorkoutExercise exercise) async {
    FocusManager.instance.primaryFocus?.unfocus();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) {
      return;
    }
    final selected = await showDialog<int>(
      context: context,
      builder: (_) => _RestDialog(
        initialSeconds: controller.defaultRestSeconds(exercise.exerciseId),
      ),
    );
    if (mounted && selected != null) {
      FocusScope.of(context).focusedChild?.unfocus();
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
    if (mounted) {
      setState(() {
        previousSets.clear();
        historyCache.clear();
      });
    }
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
    bool allowDuplicate = false,
    required ValueChanged<_ItemAction> onSelected,
  }) => PopupMenuButton<_ItemAction>(
    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
    tooltip: s.itemActions,
    onSelected: onSelected,
    itemBuilder: (context) => [
      if (allowDuplicate)
        PopupMenuItem(
          value: _ItemAction.duplicate,
          child: Text(tr(context, 'Duplicate this set', '複製這一組')),
        ),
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

  /// Copy one specific set right below itself (same load/reps/type) as a
  /// fresh pending set. "Add set" only copies the last working set, so
  /// repeating an earlier top/drop/warm-up set meant retyping it. Effort
  /// marks (RPE/RIR/failure/note) belong to the done set, not the copy.
  void _duplicateSet(WorkoutExercise exercise, WorkoutSet set, int index) {
    final latest = controller
        .sets(exercise.id)
        .where((v) => v.id == set.id)
        .firstOrNull;
    if (latest == null) return;
    final copy = WorkoutSet(
      id: controller.newId(),
      loadKg: latest.loadKg,
      repetitions: latest.repetitions,
      durationSeconds: latest.durationSeconds,
      distanceMeters: latest.distanceMeters,
      type: latest.type,
      technique: latest.technique,
    );
    _run(() {
      controller.addSet(exercise.id, copy);
      final count = controller.sets(exercise.id).length;
      controller.moveSet(exercise.id, copy.id, (index + 1).clamp(0, count - 1));
    });
    if (!mounted) return;
    if (view == WorkoutView.focus) {
      setState(() => focusSetIndex = index + 1);
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 4),
          content: Text(tr(context, 'Set copied below', '已複製到下一組')),
          action: SnackBarAction(
            label: tr(context, 'Undo', '復原'),
            onPressed: () =>
                _run(() => controller.removeSet(exercise.id, copy.id)),
          ),
        ),
      );
  }

  Future<void> _setAction(
    _ItemAction action,
    WorkoutExercise exercise,
    WorkoutSet set,
    int index,
  ) async {
    if (action == _ItemAction.duplicate) {
      _duplicateSet(exercise, set, index);
    } else if (action == _ItemAction.remove) {
      _removeSetWithUndo(exercise, set, index);
      if (mounted) setState(() => focusSetIndex = 0);
    } else {
      final destination = index + (action == _ItemAction.up ? -1 : 1);
      _run(() => controller.moveSet(exercise.id, set.id, destination));
      if (mounted) setState(() => focusSetIndex = destination);
    }
  }

  /// Last time → suggested next, one flat line. Labelled a suggestion
  /// (not a prescription); applying only fills pending working sets.
  Widget _suggestionRow(
    WorkoutExercise exercise,
    List<WorkoutSet> sets,
    ProgressionSuggestion suggestion,
  ) {
    final colors = Theme.of(context).colorScheme;
    String loadReps(double? load, int reps) =>
        load == null ? '× $reps' : '${_trimNum(load)} kg × $reps';
    final basis = suggestion.basisLoadKg == null
        ? '× ${suggestion.basisRepetitions.join(',')}'
        : '${_trimNum(suggestion.basisLoadKg!)} kg × '
              '${suggestion.basisRepetitions.join(',')}';
    final reason = switch (suggestion.kind) {
      ProgressionKind.addLoad => tr(
        context,
        'all sets hit target last time',
        '上次全組達標',
      ),
      ProgressionKind.addRep => tr(context, 'same load, +1 rep', '同重量多一下'),
      ProgressionKind.hold => tr(context, 'hold the load', '維持重量'),
    };
    final pending = [
      for (final x in sets)
        if (!x.completed && x.type != TrainingSetType.warmup) x,
    ];
    final applied = pending.every(
      (x) =>
          x.repetitions == suggestion.repetitions &&
          (suggestion.loadKg == null || x.loadKg == suggestion.loadKg),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(Icons.trending_up, size: 16, color: colors.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Tooltip(
              message: tr(
                context,
                'Suggestion only — adjust to how you feel today',
                '僅供參考，依當下狀況調整',
              ),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${tr(context, 'Last', '上次')} $basis → ',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                    TextSpan(
                      text:
                          '${tr(context, 'Suggested', '建議')} '
                          '${loadReps(suggestion.loadKg, suggestion.repetitions)}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text: ' · $reason',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: applied
                ? null
                : () => _applySuggestion(exercise, suggestion),
            child: Text(
              applied
                  ? tr(context, 'Applied', '已套用')
                  : tr(context, 'Apply', '套用'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _exerciseCard(
    WorkoutExercise exercise,
    ForgeStrings s,
    String sessionId,
    int exerciseIndex,
    int exerciseCount, {
    bool isCurrent = false,
  }) {
    final sets = controller.sets(exercise.id);
    WorkoutSet? previousAt(int index) => _comparable(exercise, sets, index);
    String setName(int i, WorkoutSet entry) =>
        entry.type == TrainingSetType.warmup
        ? 'W${sets.take(i + 1).where((v) => v.type == TrainingSetType.warmup).length} · ${tr(context, 'Warm-up', '暖身')}'
        : s.setLabel(
            sets
                .take(i + 1)
                .where((v) => v.type != TrainingSetType.warmup)
                .length,
          );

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
          _prMark(
            context,
            _prStateFor(exercise, sets, entry),
            completed: entry.completed,
          ),
        ],
      );
    }

    final visible = view == WorkoutView.focus && sets.isNotEmpty
        ? sets.indexed.where(
            (item) => item.$1 == focusSetIndex.clamp(0, sets.length - 1),
          )
        : sets.indexed;
    final open = view == WorkoutView.table || exerciseIndex == focusIndex;
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final canWarm =
        exercise.measurement == ExerciseMeasurement.loadReps &&
        sets.isNotEmpty &&
        !sets.any((x) => x.completed || x.type == TrainingSetType.warmup);
    return AnimatedSize(
      key: ValueKey(exercise.id),
      alignment: Alignment.topCenter,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: dark ? const Color(0xff151815) : colors.surface,
          border: Border.all(
            color: isCurrent
                ? colors.primary
                : open
                ? colors.primary.withValues(alpha: .33)
                : colors.outlineVariant,
            width: isCurrent ? 1.6 : 1,
          ),
          borderRadius: BorderRadius.circular(18),
          boxShadow: isCurrent && dark
              ? [
                  BoxShadow(
                    color: colors.primary.withValues(alpha: .12),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              onTap: view == WorkoutView.table
                  ? null
                  : () => setState(() {
                      focusIndex = open && view == WorkoutView.mixed
                          ? -1
                          : exerciseIndex;
                      focusSetIndex = 0;
                    }),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(
                  children: [
                    Container(
                      width: 35,
                      height: 35,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(
                          alpha: open ? 0.12 : 0.04,
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: EquipmentIcon(
                        exercise.equipment,
                        exerciseId: exercise.exerciseId,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  movementLabel(
                                    context,
                                    exercise.exerciseId,
                                    exercise.name,
                                  ),
                                  style: const TextStyle(
                                    fontSize: 17,
                                    letterSpacing: -.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (isCurrent) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.primary.withValues(
                                      alpha: .16,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    tr(context, 'Current', '目前動作'),
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: colors.primary,
                                    ),
                                  ),
                                ),
                              ] else if (sets.isNotEmpty &&
                                  sets.every((x) => x.completed)) ...[
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.check_circle,
                                  size: 17,
                                  color: colors.primary,
                                ),
                              ],
                            ],
                          ),
                          Text(
                            [
                              gearLabel(context, exercise.equipment),
                              exercise.targetLabel,
                            ].where((t) => t.isNotEmpty).join(' · '),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (!open) ...[
                      Text(
                        '${sets.where((x) => x.completed).length}/${sets.length}',
                      ),
                      const Icon(Icons.expand_more),
                    ] else
                      _actions(
                        s,
                        canMoveUp: exerciseIndex > 0,
                        canMoveDown: exerciseIndex < exerciseCount - 1,
                        onSelected: (a) => _exerciseAction(
                          a,
                          sessionId,
                          exercise,
                          exerciseIndex,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (open) ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (canWarm)
                    Flexible(
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: dark
                              ? const Color(0xffefc079)
                              : const Color(0xff854700),
                          backgroundColor: const Color(0x19efb350),
                          textStyle: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: () => _warmup(exercise),
                        icon: const Icon(
                          Icons.local_fire_department_outlined,
                          size: 16,
                        ),
                        label: Text(tr(context, 'Warm-up', '暖身')),
                      ),
                    ),
                  if (!canWarm) const Spacer(),
                  if (!sets.any((x) => x.completed))
                    Flexible(
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => _swapExercise(sessionId, exercise),
                        icon: const Icon(Icons.swap_horiz, size: 16),
                        label: Text(
                          tr(context, 'Swap', '換動作'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  Flexible(
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 44),
                      ),
                      onPressed: _history,
                      icon: const Icon(Icons.history, size: 16),
                      label: Text(
                        tr(context, 'History', '歷史'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
              if (_suggestionFor(exercise) case final suggestion?)
                if (sets.any(
                  (x) => !x.completed && x.type != TrainingSetType.warmup,
                ))
                  _suggestionRow(exercise, sets, suggestion),
              if (sets.isEmpty)
                Text(
                  tr(
                    context,
                    'No sets yet — add your first set below.',
                    '尚無組別 — 在下方新增第一組。',
                  ),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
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
              if (view != WorkoutView.focus && sets.isNotEmpty)
                _WorkoutSetTable(
                  sets: sets,
                  measurement: exercise.measurement,
                  previous: previousAt,
                  edit: (set) => _editSet(exercise, set),
                  complete: (set) => _toggleComplete(exercise, set),
                  changeValue: (set, field, value) =>
                      _quickValue(exercise, set, field, value),
                  fillPrevious: (index, set) =>
                      _fillPrevious(exercise, index, set),
                  prState: (set) => _prStateFor(exercise, sets, set),
                  removeSet: (index, set) =>
                      _removeSetWithUndo(exercise, set, index),
                  menu: (index, set) => _actions(
                    s,
                    canMoveUp: index > 0,
                    canMoveDown: index < sets.length - 1,
                    allowDuplicate: true,
                    onSelected: (action) =>
                        _setAction(action, exercise, set, index),
                  ),
                ),
              if (view == WorkoutView.focus)
                for (final (index, entry) in visible)
                  ForgePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          setName(index, entry),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: entry.type == TrainingSetType.warmup
                                    ? const Color(0xFFFBBF24)
                                    : null,
                              ),
                        ),
                        const SizedBox(height: 10),
                        summary(index, entry),
                        const SizedBox(height: 12),
                        if (!entry.completed)
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              for (final field in [
                                if (exercise.measurement ==
                                        ExerciseMeasurement.loadReps ||
                                    exercise.measurement ==
                                        ExerciseMeasurement.assisted)
                                  ('load', s.loadKg, entry.loadKg, 2.5, false),
                                if (exercise.measurement ==
                                        ExerciseMeasurement.loadReps ||
                                    exercise.measurement ==
                                        ExerciseMeasurement.assisted ||
                                    exercise.measurement ==
                                        ExerciseMeasurement.bodyweight)
                                  (
                                    'reps',
                                    s.reps,
                                    entry.repetitions,
                                    1.0,
                                    true,
                                  ),
                                if (exercise.measurement ==
                                    ExerciseMeasurement.time)
                                  (
                                    'duration',
                                    s.timeMinSec,
                                    entry.durationSeconds,
                                    5.0,
                                    true,
                                  ),
                                if (exercise.measurement ==
                                    ExerciseMeasurement.distance) ...[
                                  (
                                    'duration',
                                    s.timeMinSec,
                                    entry.durationSeconds,
                                    60.0,
                                    true,
                                  ),
                                  (
                                    'distance',
                                    s.distanceKm,
                                    entry.distanceMeters,
                                    100.0,
                                    false,
                                  ),
                                ],
                              ])
                                SizedBox(
                                  width: 140,
                                  child: Column(
                                    children: [
                                      Text(
                                        field.$2,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                      if (field.$1 == 'duration')
                                        _DurationInput(
                                          key: ValueKey(
                                            'focus:${entry.id}:${field.$1}',
                                          ),
                                          seconds: field.$3?.toInt(),
                                          plainMinutes:
                                              exercise.measurement ==
                                              ExerciseMeasurement.distance,
                                          label: field.$2,
                                          onChanged: (value) => _quickValue(
                                            exercise,
                                            entry,
                                            field.$1,
                                            value,
                                          ),
                                          large: true,
                                        )
                                      else if (field.$1 == 'distance')
                                        _DistanceInput(
                                          key: ValueKey(
                                            'focus:${entry.id}:${field.$1}',
                                          ),
                                          meters: field.$3?.toDouble(),
                                          label: field.$2,
                                          onChanged: (value) => _quickValue(
                                            exercise,
                                            entry,
                                            field.$1,
                                            value,
                                          ),
                                          large: true,
                                        )
                                      else
                                        _QuickSetInput(
                                          key: ValueKey(
                                            'focus:${entry.id}:${field.$1}',
                                          ),
                                          value: field.$3,
                                          integer: field.$5,
                                          label: field.$2,
                                          onChanged: (value) => _quickValue(
                                            exercise,
                                            entry,
                                            field.$1,
                                            value,
                                          ),
                                          large: true,
                                        ),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          IconButton(
                                            tooltip: tr(
                                              context,
                                              'Decrease ${field.$2} by ${field.$4}',
                                              '${field.$2} 減少 ${field.$4}',
                                            ),
                                            onPressed: () {
                                              FocusScope.of(context).unfocus();
                                              _quickValue(
                                                exercise,
                                                entry,
                                                field.$1,
                                                ((field.$3 ?? 0) - field.$4)
                                                    .clamp(0, 1000000),
                                              );
                                            },
                                            icon: const Icon(Icons.remove),
                                          ),
                                          IconButton(
                                            tooltip: tr(
                                              context,
                                              'Increase ${field.$2} by ${field.$4}',
                                              '${field.$2} 增加 ${field.$4}',
                                            ),
                                            onPressed: () {
                                              FocusScope.of(context).unfocus();
                                              _quickValue(
                                                exercise,
                                                entry,
                                                field.$1,
                                                ((field.$3 ?? 0) + field.$4)
                                                    .clamp(0, 1000000),
                                              );
                                            },
                                            icon: const Icon(Icons.add),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        Wrap(
                          spacing: 4,
                          children: [
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 44),
                              ),
                              onPressed: () => _editSet(exercise, entry),
                              icon: const Icon(Icons.tune, size: 18),
                              label: Text(tr(context, 'Set details', '組別細節')),
                            ),
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 44),
                              ),
                              onPressed: () =>
                                  _duplicateSet(exercise, entry, index),
                              icon: const Icon(Icons.copy_outlined, size: 18),
                              label: Text(
                                tr(context, 'Duplicate set', '複製這一組'),
                              ),
                            ),
                          ],
                        ),
                        if (!entry.completed) ...[
                          _rpeChips(
                            context,
                            entry,
                            (v) => _quickValue(exercise, entry, 'rpe', v),
                          ),
                          const SizedBox(height: 8),
                        ],
                        _PressScale(
                          child: FilledButton.icon(
                            onPressed: () => _toggleComplete(exercise, entry),
                            icon: Icon(
                              entry.completed ? Icons.undo : Icons.check,
                            ),
                            label: Text(
                              entry.completed
                                  ? tr(context, 'Mark pending', '取消完成')
                                  : tr(context, 'Complete set', '完成組別'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  style: TextButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: () => _appendSet(exercise),
                  icon: const Icon(Icons.add, size: 17),
                  label: Text(s.addSet),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _tools(WorkoutSession session, ForgeStrings s) async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.notes),
              title: Text(s.notes),
              onTap: () => Navigator.pop(c, 1),
            ),
            ListTile(
              leading: const Icon(Icons.history),
              title: Text(s.history),
              onTap: () => Navigator.pop(c, 2),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              textColor: Theme.of(c).colorScheme.error,
              title: Text(s.discardWorkout),
              onTap: () => Navigator.pop(c, 3),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 2) await _history();
    if (choice == 3) await _discard(session);
    if (choice == 1 && mounted) {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              MediaQuery.viewInsetsOf(c).bottom + 18,
            ),
            child: TextField(
              controller: note,
              autofocus: true,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(labelText: s.notes),
              onChanged: (v) => _run(() => controller.saveNote(session.id, v)),
            ),
          ),
        ),
      );
    }
  }

  /// One quiet line under the expanded rest controls: what is
  /// playing, or the one-time prompt to allow notification access.
  Widget _musicLine(ColorScheme colors) {
    if (!nowPlaying.accessGranted) {
      return Row(
        children: [
          Icon(Icons.album_outlined, size: 16, color: colors.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              tr(context, 'Show what is playing on the disc', '在碟面上顯示正在播的歌'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
          ),
          TextButton(
            key: const ValueKey('music_access'),
            onPressed: music.openAccessSettings,
            child: Text(tr(context, 'Allow', '開啟權限')),
          ),
        ],
      );
    }
    return Row(
      children: [
        Icon(
          nowPlaying.playing ? Icons.music_note : Icons.music_off_outlined,
          size: 16,
          color: colors.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            nowPlaying.hasTrack
                ? nowPlaying.label
                : tr(context, 'Nothing playing', '目前沒有播放音樂'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
          ),
        ),
        if (MediaQuery.sizeOf(context).width >= 400)
          Text(
            tr(context, 'Tap disc: play/pause · hold: next', '點碟播放/暫停 · 長按下一首'),
            style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
          ),
      ],
    );
  }

  Widget _restBar(String id, String clock, int ms, int target) {
    final paused = controller.restPaused(id);
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    void act(VoidCallback change) {
      if (noteSession == id &&
          (controller.restRemaining(id)?.inMilliseconds ?? 0) > 0) {
        _run(change);
      }
    }

    // Notification-style pill: one slim row (time, progress, pause,
    // +10s, dismiss) so the exercise list stays visible between sets.
    // Full controls (presets, -10s, reset, vibrate) expand on tap.
    final radius = BorderRadius.circular(restExpanded ? 20 : 999);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
      child: Container(
        key: const ValueKey('rest_pill'),
        decoration: BoxDecoration(
          color: Color.alphaBlend(
            colors.primary.withValues(alpha: dark ? .14 : .10),
            colors.surface,
          ),
          border: Border.all(color: colors.primary.withValues(alpha: .35)),
          borderRadius: radius,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            color: Colors.transparent,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (musicDiscOn)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: VinylDisc(
                          state: nowPlaying,
                          // Turns while resting and music plays; before
                          // notification access is granted it turns as
                          // decoration and tapping offers the setting.
                          spinning:
                              !paused &&
                              (nowPlaying.playing || !nowPlaying.accessGranted),
                          onTap: () => nowPlaying.accessGranted
                              ? music.toggle()
                              : music.openAccessSettings(),
                          onLongPress: () => nowPlaying.accessGranted
                              ? music.next()
                              : music.openAccessSettings(),
                          semanticLabel: nowPlaying.accessGranted
                              ? tr(
                                  context,
                                  'Music disc. Tap to play or pause, hold for next track.',
                                  '音樂碟。點按播放或暫停，長按下一首。',
                                )
                              : tr(
                                  context,
                                  'Music disc. Tap to allow notification access and show what is playing.',
                                  '音樂碟。點按開啟通知存取，顯示正在播的歌。',
                                ),
                        ),
                      ),
                    Expanded(
                      child: InkWell(
                        key: const ValueKey('rest_expand'),
                        splashColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        onTap: () =>
                            setState(() => restExpanded = !restExpanded),
                        child: Semantics(
                          button: true,
                          label: tr(context, 'Rest timer options', '休息計時選項'),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              musicDiscOn ? 2 : 14,
                              6,
                              4,
                              6,
                            ),
                            child: Row(
                              children: [
                                if (!musicDiscOn) ...[
                                  Icon(
                                    Icons.timer_outlined,
                                    color: colors.primary,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 6),
                                ],
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          clock,
                                          style: TextStyle(
                                            fontSize: 22,
                                            height: 1.1,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -.5,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                            color: colors.primary,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          paused
                                              ? tr(context, 'PAUSED', '已暫停')
                                              : tr(context, 'RESTING', '休息中'),
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 1.4,
                                            color: colors.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                // Song name only when the pill is wide
                                // enough not to squeeze the countdown.
                                if (musicDiscOn &&
                                    nowPlaying.hasTrack &&
                                    MediaQuery.sizeOf(context).width >=
                                        400) ...[
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      nowPlaying.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                                AnimatedRotation(
                                  turns: restExpanded ? .5 : 0,
                                  duration: const Duration(milliseconds: 200),
                                  child: Icon(
                                    Icons.expand_more,
                                    size: 18,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      key: const ValueKey('rest_extend'),
                      splashColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => act(() => controller.adjustRest(id, 10)),
                      onLongPress: () =>
                          act(() => controller.adjustRest(id, 60)),
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 52,
                          minHeight: 44,
                        ),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: .16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '+10s',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: paused
                          ? tr(context, 'Resume', '繼續')
                          : tr(context, 'Pause', '暫停'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => act(
                        () => paused
                            ? controller.resumeRest(id)
                            : controller.pauseRest(id),
                      ),
                      icon: Icon(
                        paused ? Icons.play_arrow_rounded : Icons.pause,
                        size: 22,
                      ),
                    ),
                    IconButton(
                      tooltip: ForgeStrings.of(context).cancelRest,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => act(controller.dismissRest),
                      icon: const Icon(Icons.close, size: 20),
                    ),
                    const SizedBox(width: 2),
                  ],
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: restExpanded
                      ? ConstrainedBox(
                          // Small screens / large text: the expanded
                          // controls scroll instead of overflowing.
                          constraints: const BoxConstraints(maxHeight: 240),
                          child: SingleChildScrollView(
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (musicDiscOn) ...[
                                    _musicLine(colors),
                                    const SizedBox(height: 8),
                                  ],
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      for (final preset in const [
                                        60,
                                        90,
                                        120,
                                        180,
                                      ])
                                        ActionChip(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 11,
                                          ),
                                          label: Text(
                                            preset < 120
                                                ? '${preset}s'
                                                : '${preset ~/ 60} min',
                                          ),
                                          onPressed: () => act(
                                            () => controller.adjustRest(
                                              id,
                                              preset - (ms + 999) ~/ 1000,
                                            ),
                                          ),
                                        ),
                                      ActionChip(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 11,
                                        ),
                                        label: const Text('−10s'),
                                        onPressed: () => act(
                                          () => controller.adjustRest(id, -10),
                                        ),
                                      ),
                                      ActionChip(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 11,
                                        ),
                                        avatar: const Icon(
                                          Icons.replay,
                                          size: 16,
                                        ),
                                        label: Text(tr(context, 'Reset', '重設')),
                                        onPressed: () =>
                                            act(() => controller.resetRest(id)),
                                      ),
                                      // The end-of-rest buzz toggle lives with the
                                      // timer controls, not only buried in Settings.
                                      FilterChip(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 11,
                                        ),
                                        avatar: const Icon(
                                          Icons.vibration,
                                          size: 16,
                                        ),
                                        label: Text(
                                          tr(context, 'Vibrate', '震動提醒'),
                                        ),
                                        selected:
                                            widget.database.preference(
                                              'haptic_enabled',
                                            ) !=
                                            'false',
                                        onSelected: (on) => setState(
                                          () => widget.database.setPreference(
                                            'haptic_enabled',
                                            on ? 'true' : 'false',
                                          ),
                                        ),
                                      ),
                                      Text(
                                        tr(
                                          context,
                                          'Hold +10s for +1 min',
                                          '長按 +10s 加 1 分鐘',
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                if (target > 0)
                  LinearProgressIndicator(
                    value: (ms / target).clamp(0.0, 1.0).toDouble(),
                    minHeight: 3,
                    backgroundColor: colors.primary.withValues(alpha: .15),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final session = controller.active;
    if (session == null) {
      return EmptyState(
        message: s.noWorkout,
        icon: Icons.directions_run_outlined,
        action: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton(
              onPressed: () => _run(controller.start),
              child: Text(s.startWorkout),
            ),
            TextButton(onPressed: _history, child: Text(s.history)),
            TextButton(
              onPressed: () => Navigator.maybePop(context),
              child: Text(MaterialLocalizations.of(context).backButtonTooltip),
            ),
          ],
        ),
      );
    }
    final exercises = controller.exercises(session.id);
    final rawMs = controller.restRemaining(session.id)?.inMilliseconds;
    final remainingMs = rawMs != null && rawMs > 0 ? rawMs : null;
    final restTargetMs = (controller.restTarget(session.id) ?? 0) * 1000;
    final remainingSeconds = remainingMs == null
        ? 0
        : (remainingMs + 999) ~/ 1000;
    final clock =
        '${(remainingSeconds ~/ 60).toString().padLeft(2, '0')}:${(remainingSeconds % 60).toString().padLeft(2, '0')}';
    final all = [for (final ex in exercises) ...controller.sets(ex.id)];
    final count = all.where((x) => x.completed).length;
    final setsLeft = all.length - count;
    // The exercise being worked on: first with an incomplete set.
    final currentIndex = exercises.indexWhere(
      (ex) => controller.sets(ex.id).any((x) => !x.completed),
    );
    final fraction = all.isEmpty ? 0.0 : count / all.length;
    final c = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final views = {
      WorkoutView.table: s.tableView,
      WorkoutView.focus: s.focusView,
      WorkoutView.mixed: s.mixedView,
    };
    final current = exercises.isEmpty
        ? null
        : exercises[focusIndex.clamp(0, exercises.length - 1)];
    final small = Theme.of(context).textTheme.bodySmall;
    if (focusIndex >= exercises.length ||
        (view == WorkoutView.focus && focusIndex < 0)) {
      focusIndex = 0;
    }
    return Material(
      color: dark ? const Color(0xff0c0e0d) : c.surface,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 16, 6),
                  child: Row(
                    children: [
                      const BackButton(),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              session.templateName ?? s.training,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 23,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -1,
                              ),
                            ),
                            Row(
                              children: [
                                const Icon(Icons.access_time, size: 14),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: _ElapsedClock(
                                    startedAt: session.startedAt,
                                    style: small,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (remainingMs == null && current != null)
                        IconButton(
                          tooltip: s.startRest,
                          onPressed: () => _startRest(session.id, current),
                          icon: const Icon(Icons.timer_outlined),
                        ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => _finish(session),
                        child: Text(tr(context, 'Finish', '結束')),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$count / ${all.length} ${tr(context, "sets completed", "完成組數")}',
                              style: small,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (all.isNotEmpty) ...[
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: c.primary.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  setsLeft == 0
                                      ? tr(context, 'All sets done', '全部完成')
                                      : tr(
                                          context,
                                          setsLeft == 1
                                              ? '1 set left'
                                              : '$setsLeft sets left',
                                          '還剩 $setsLeft 組',
                                        ),
                                  style: small?.copyWith(
                                    color: c.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text('${(fraction * 100).round()}%', style: small),
                        ],
                      ),
                      const SizedBox(height: 7),
                      TweenAnimationBuilder<double>(
                        tween: Tween<double>(end: fraction),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        builder: (_, v, child) => LinearProgressIndicator(
                          value: v,
                          minHeight: 5,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
                if (remainingMs != null)
                  _restBar(session.id, clock, remainingMs, restTargetMs),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    // Host Scaffold resize already lifts the body above
                    // the keyboard; no extra viewInsets scroll space.
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
                    children: [
                      if (widget.database.preference(
                                'first_workout_hint_dismissed',
                              ) !=
                              'true' &&
                          controller.workouts.history().isEmpty)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                          decoration: BoxDecoration(
                            color: c.primary.withValues(alpha: .10),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: c.primary.withValues(alpha: .35),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.lightbulb_outline,
                                color: c.primary,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  tr(
                                    context,
                                    'First workout? Add an exercise, enter weight and reps, then check the set off.',
                                    '第一次訓練？新增動作、輸入重量與次數，再打勾完成這一組。',
                                  ),
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ),
                              IconButton(
                                tooltip: tr(context, 'Got it', '知道了'),
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => setState(
                                  () => widget.database.setPreference(
                                    'first_workout_hint_dismissed',
                                    'true',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (session.programName != null)
                        Text(session.programName!, style: small),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${s.exercises} (${exercises.length})',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          PopupMenuButton<WorkoutView>(
                            initialValue: view,
                            onSelected: _changeView,
                            itemBuilder: (_) => [
                              for (final v in views.entries)
                                CheckedPopupMenuItem(
                                  value: v.key,
                                  checked: view == v.key,
                                  child: Text(v.value),
                                ),
                            ],
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 13,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.view_agenda_outlined,
                                    size: 16,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(views[view]!, style: small),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () => _tools(session, s),
                            tooltip: s.itemActions,
                            icon: const Icon(Icons.more_vert),
                          ),
                        ],
                      ),
                      for (final (i, e) in exercises.indexed)
                        _exerciseCard(
                          e,
                          s,
                          session.id,
                          i,
                          exercises.length,
                          isCurrent: i == currentIndex,
                        ),
                    ],
                  ),
                ),
                if (MediaQuery.viewInsetsOf(context).bottom == 0) ...[
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 13,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => _chooseExercise(session),
                        icon: const Icon(Icons.add, size: 18),
                        label: Text(tr(context, 'Add exercise', '新增動作')),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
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
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in const [60, 90, 120, 180, 300])
                  ActionChip(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 11,
                    ),
                    label: Text(
                      preset < 120 ? '${preset}s' : '${preset ~/ 60} min',
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    onPressed: () {
                      FocusScope.of(context).unfocus();
                      Navigator.pop(context, preset);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: seconds,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(labelText: s.restSeconds),
              validator: (value) {
                final n = int.tryParse(value?.trim() ?? '');
                return n == null || n < 1 || n > 86400 ? s.invalidRest : null;
              },
            ),
          ],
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
              FocusScope.of(context).unfocus();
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
    if (set.loadKg != null) s.loadValue(_trimNum(set.loadKg!)),
    if (set.repetitions != null) s.repValue(set.repetitions.toString()),
    if (set.durationSeconds != null) s.durationValue(set.durationSeconds!),
    if (set.distanceMeters != null) s.smartDistanceValue(set.distanceMeters!),
    if (s.paceValue(set.durationSeconds, set.distanceMeters) != null)
      s.paceValue(set.durationSeconds, set.distanceMeters)!,
  ];
  return values.isEmpty ? s.noRecordedValues : values.join(' · ');
}

String _trimNum(double value) =>
    value == value.roundToDouble() ? '${value.toInt()}' : '$value';

/// Like [_setSummary] but with trimmed numbers for plain-text sharing.
String _copySetSummary(ForgeStrings s, WorkoutSet set) {
  final values = <String>[
    if (set.loadKg != null) s.loadValue(_trimNum(set.loadKg!)),
    if (set.repetitions != null) s.repValue(set.repetitions.toString()),
    if (set.durationSeconds != null) s.durationValue(set.durationSeconds!),
    if (set.distanceMeters != null) s.smartDistanceValue(set.distanceMeters!),
    if (s.paceValue(set.durationSeconds, set.distanceMeters) != null)
      s.paceValue(set.durationSeconds, set.distanceMeters)!,
  ];
  return values.isEmpty ? s.noRecordedValues : values.join(' · ');
}

/// Best completed set, preferring non-warmup sets. Heavier wins for loaded
/// work; less assistance wins for assisted work.
WorkoutSet? _topCompletedSet(
  Iterable<WorkoutSet> sets,
  ExerciseMeasurement measurement,
) {
  final completed = sets.where((set) => set.completed).toList();
  final working = completed
      .where((set) => set.type != TrainingSetType.warmup)
      .toList();
  final pool = working.isEmpty ? completed : working;
  WorkoutSet? best;
  for (final set in pool) {
    if (best == null || _compareSets(set, best, measurement) > 0) {
      best = set;
    }
  }
  return best;
}

int _compareSets(WorkoutSet a, WorkoutSet b, ExerciseMeasurement measurement) {
  int byLoad() {
    if (measurement == ExerciseMeasurement.assisted) {
      // Less assistance is better; a missing load counts as most assistance.
      return (b.loadKg ?? double.infinity).compareTo(
        a.loadKg ?? double.infinity,
      );
    }
    return (a.loadKg ?? -1).compareTo(b.loadKg ?? -1);
  }

  final order = switch (measurement) {
    ExerciseMeasurement.time => [
      (a.durationSeconds ?? -1).compareTo(b.durationSeconds ?? -1),
      byLoad(),
    ],
    ExerciseMeasurement.distance => [
      (a.distanceMeters ?? -1).compareTo(b.distanceMeters ?? -1),
      (a.durationSeconds ?? -1).compareTo(b.durationSeconds ?? -1),
    ],
    _ => [
      byLoad(),
      (a.repetitions ?? -1).compareTo(b.repetitions ?? -1),
      (a.durationSeconds ?? -1).compareTo(b.durationSeconds ?? -1),
      (a.distanceMeters ?? -1).compareTo(b.distanceMeters ?? -1),
    ],
  };
  for (final result in order) {
    if (result != 0) return result;
  }
  return 0;
}

/// Plain-text workout summary for sharing: date, name, duration, each
/// exercise's top set, and total completed sets / working volume.
String _workoutCopyText(
  BuildContext context, {
  required ForgeStrings strings,
  required String name,
  required DateTime startedAt,
  required int durationMinutes,
  required int totalSets,
  required double volumeKg,
  required List<(WorkoutExercise, List<WorkoutSet>)> entries,
}) {
  final date = startedAt.toLocal();
  String two(int value) => value.toString().padLeft(2, '0');
  final lines = <String>[
    tr(context, 'Workout summary', '訓練摘要'),
    name,
    '${tr(context, 'Date', '日期')}: '
        '${date.year}-${two(date.month)}-${two(date.day)}',
    '${tr(context, 'Duration', '時長')}: $durationMinutes min',
    '${tr(context, 'Total sets', '總組數')}: $totalSets',
    '${tr(context, 'Volume', '訓練量')}: ${volumeKg.toStringAsFixed(1)} kg',
    '',
    tr(context, 'Exercises', '動作'),
  ];
  var anyTopSet = false;
  for (final (exercise, sets) in entries) {
    final top = _topCompletedSet(sets, exercise.measurement);
    if (top == null) continue;
    anyTopSet = true;
    final done = sets.where((set) => set.completed).length;
    lines.add(
      '- ${movementLabel(context, exercise.exerciseId, exercise.name)}: '
      '${tr(context, 'top set', '最佳組')} ${_copySetSummary(strings, top)} '
      '($done ${tr(context, done == 1 ? 'set' : 'sets', '組')})',
    );
  }
  if (!anyTopSet) {
    lines.add(tr(context, 'No completed sets', '尚無完成組別'));
  }
  return lines.join('\n');
}

/// Copies [text] to the clipboard, confirms with a snackbar, and flips its
/// own label so the confirmation is visible even inside a dialog.
class _CopySummaryButton extends StatefulWidget {
  const _CopySummaryButton({required this.text});
  final String text;
  @override
  State<_CopySummaryButton> createState() => _CopySummaryButtonState();
}

class _CopySummaryButtonState extends State<_CopySummaryButton> {
  bool copied = false;

  Future<void> _copy() async {
    try {
      await Clipboard.setData(ClipboardData(text: widget.text));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr(context, 'Could not copy summary', '無法複製摘要')),
        ),
      );
      return;
    }
    if (!mounted) return;
    setState(() => copied = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr(context, 'Summary copied', '摘要已複製'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: _copy,
      icon: Icon(copied ? Icons.check : Icons.copy_outlined, size: 18),
      label: Text(
        copied
            ? tr(context, 'Copied', '已複製')
            : tr(context, 'Copy summary', '複製摘要'),
      ),
    );
  }
}

/// Save this workout's structure as a reusable template in a program:
/// exercises in order, working-set counts and rep targets. Weights and
/// effort marks stay in history — a template is the plan, not the result.
/// Archived exercises are skipped and reported, never silently dropped.
/// The label flips after saving (like [_CopySummaryButton]) so the
/// confirmation is visible even inside the finish-summary dialog.
class _SaveAsTemplateButton extends StatefulWidget {
  const _SaveAsTemplateButton({
    required this.database,
    required this.defaultName,
    required this.entries,
    this.preferredProgramId,
  });
  final ForgeDatabase database;
  final String defaultName;
  final List<(WorkoutExercise, List<WorkoutSet>)> entries;
  final String? preferredProgramId;
  @override
  State<_SaveAsTemplateButton> createState() => _SaveAsTemplateButtonState();
}

class _SaveAsTemplateButtonState extends State<_SaveAsTemplateButton> {
  bool saved = false;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _save() async {
    final s = ForgeStrings.of(context);
    final programs = ProgramRepository(widget.database);
    final available = {
      for (final e in ExerciseRepository(widget.database).list()) e.id,
    };
    final usable = [
      for (final entry in widget.entries)
        if (entry.$2.isNotEmpty && available.contains(entry.$1.exerciseId))
          entry,
    ];
    final skipped = widget.entries
        .where((e) => e.$2.isNotEmpty && !available.contains(e.$1.exerciseId))
        .length;
    if (usable.isEmpty) {
      _snack(
        tr(
          context,
          'Nothing here can be saved as a template.',
          '這次訓練沒有可以存成範本的動作。',
        ),
      );
      return;
    }
    final choices = programs.programs();
    if (choices.isEmpty) {
      _snack(
        tr(
          context,
          'Create a program first, then save this as its template.',
          '先建立一份課表，再把這次訓練存成它的範本。',
        ),
      );
      return;
    }
    var programId =
        choices
            .where((p) => p.id == widget.preferredProgramId)
            .firstOrNull
            ?.id ??
        choices
            .where(
              (p) =>
                  p.id ==
                  widget.database.preference('selected_training_program'),
            )
            .firstOrNull
            ?.id ??
        choices.first.id;
    var name = widget.defaultName;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, setDialogState) => AlertDialog(
          title: Text(tr(dialog, 'Save as template', '存為範本')),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    key: const ValueKey('save_template_name'),
                    initialValue: name,
                    autofocus: true,
                    decoration: InputDecoration(labelText: s.templateName),
                    onChanged: (v) => name = v,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr(dialog, 'Save into program', '存到哪份課表'),
                    style: Theme.of(dialog).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final program in choices)
                        ChoiceChip(
                          label: Text(program.name),
                          selected: program.id == programId,
                          onSelected: (_) =>
                              setDialogState(() => programId = program.id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    tr(
                      dialog,
                      'Keeps exercises, set counts and rep targets. '
                          'Weights are not saved.',
                      '保留動作、組數與次數目標，不存重量。',
                    ),
                    style: Theme.of(dialog).textTheme.bodySmall,
                  ),
                  if (skipped > 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      tr(
                        dialog,
                        skipped == 1
                            ? '1 archived exercise will be skipped.'
                            : '$skipped archived exercises will be skipped.',
                        '會略過 $skipped 個已封存的動作。',
                      ),
                      style: Theme.of(dialog).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              key: const ValueKey('save_template_confirm'),
              onPressed: () {
                if (name.trim().isEmpty) return;
                Navigator.pop(dialog, true);
              },
              child: Text(tr(dialog, 'Save template', '儲存範本')),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    const uuid = Uuid();
    final templateId = uuid.v4();
    try {
      programs.createTemplate(templateId, programId, name.trim());
      for (final (exercise, sets) in usable) {
        final working = sets
            .where((set) => set.type != TrainingSetType.warmup)
            .toList();
        final reps = [
          for (final set in working)
            if (set.repetitions != null && set.repetitions! > 0)
              set.repetitions!.clamp(1, 999),
        ];
        final hasTarget =
            exercise.targetRepsMin != null && exercise.targetRepsMax != null;
        programs.addExercise(
          uuid.v4(),
          templateId,
          exercise.exerciseId,
          working.length.clamp(1, 20),
          minReps: hasTarget
              ? exercise.targetRepsMin
              : reps.isEmpty
              ? null
              : reps.reduce((a, b) => a < b ? a : b),
          maxReps: hasTarget
              ? exercise.targetRepsMax
              : reps.isEmpty
              ? null
              : reps.reduce((a, b) => a > b ? a : b),
        );
      }
    } catch (_) {
      // Never leave a half-written template behind.
      try {
        programs.archiveTemplate(programId, templateId);
      } catch (_) {}
      _snack(s.saveError);
      return;
    }
    if (!mounted) return;
    setState(() => saved = true);
    final programName = choices.where((p) => p.id == programId).first.name;
    _snack(
      tr(
        context,
        'Template saved to $programName'
            '${skipped > 0 ? ' · $skipped archived skipped' : ''}',
        '範本已存到「$programName」${skipped > 0 ? ' · 略過 $skipped 個封存動作' : ''}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    key: const ValueKey('save_as_template'),
    style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
    onPressed: saved ? null : _save,
    icon: Icon(saved ? Icons.check : Icons.bookmark_add_outlined, size: 18),
    label: Text(
      saved
          ? tr(context, 'Template saved', '範本已儲存')
          : tr(context, 'Save as template', '存為範本'),
    ),
  );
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
  late bool completed, failure;
  late TrainingSetType setType;
  late final TextEditingController rir, rpe, technique, setNote;
  @override
  void initState() {
    super.initState();
    load = TextEditingController(
      text: switch ((widget.existing ?? widget.initialValues)?.loadKg) {
        final double v => _trimNum(v),
        null => '',
      },
    );
    reps = TextEditingController(
      text:
          (widget.existing ?? widget.initialValues)?.repetitions?.toString() ??
          '',
    );
    final initialDuration =
        (widget.existing ?? widget.initialValues)?.durationSeconds;
    duration = TextEditingController(
      text: initialDuration == null ? '' : clockDuration(initialDuration),
    );
    final initialDistance =
        (widget.existing ?? widget.initialValues)?.distanceMeters;
    distance = TextEditingController(
      text: initialDistance == null ? '' : kmInputText(initialDistance),
    );
    completed = widget.existing?.completed ?? false;
    setType = widget.existing?.type ?? TrainingSetType.working;
    failure = widget.existing?.failure ?? false;
    rir = TextEditingController(text: widget.existing?.rir?.toString() ?? '');
    rpe = TextEditingController(
      text: widget.existing?.rpe == null ? '' : _trimNum(widget.existing!.rpe!),
    );
    technique = TextEditingController(text: widget.existing?.technique ?? '');
    setNote = TextEditingController(text: widget.existing?.note ?? '');
  }

  @override
  void dispose() {
    load.dispose();
    reps.dispose();
    duration.dispose();
    distance.dispose();
    rir.dispose();
    rpe.dispose();
    technique.dispose();
    setNote.dispose();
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

    final cardio = mode == ExerciseMeasurement.distance;
    int? parseDurationText() =>
        parseClockDuration(duration.text, plainMinutes: cardio);
    double? parseDistanceText() {
      final km = double.tryParse(distance.text.trim());
      return km == null || !km.isFinite || km < 0 ? null : km * 1000;
    }

    Widget field(
      TextEditingController controller,
      String label, {
      bool integer = false,
      double step = 0.5,
      String? Function(String?)? validator,
      List<TextInputFormatter>? formatters,
      void Function(int direction)? onStep,
    }) => Row(
      children: [
        Expanded(
          child: TextFormField(
            controller: controller,
            decoration: InputDecoration(labelText: label),
            keyboardType: TextInputType.numberWithOptions(decimal: !integer),
            inputFormatters: formatters,
            validator:
                validator ?? (value) => validate(value, integer: integer),
          ),
        ),
        for (final direction in [-1, 1])
          IconButton(
            tooltip: direction < 0
                ? s.decreaseValue(label)
                : s.increaseValue(label),
            icon: Icon(direction < 0 ? Icons.remove : Icons.add),
            onPressed: () {
              if (onStep != null) {
                onStep(direction);
                return;
              }
              final current = double.tryParse(controller.text.trim());
              if (controller.text.trim().isNotEmpty &&
                  (current == null ||
                      !current.isFinite ||
                      current < 0 ||
                      (integer && current != current.truncateToDouble()))) {
                return;
              }
              final adjusted = (current ?? 0) + direction * step;
              final value = adjusted < 0 ? 0 : adjusted;
              controller.text = integer
                  ? value.toInt().toString()
                  : value.toString();
            },
          ),
      ],
    );
    Widget durationField() => field(
      duration,
      s.timeMinSec,
      formatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d:.]'))],
      validator: (value) =>
          value == null || value.trim().isEmpty || parseDurationText() != null
          ? null
          : s.invalidNumber,
      onStep: (direction) {
        final current = parseDurationText() ?? 0;
        final stepSeconds = cardio ? 60 : 5;
        final next = current + direction * stepSeconds;
        duration.text = clockDuration(next < 0 ? 0 : next);
      },
    );
    Widget distanceField() => field(
      distance,
      s.distanceKm,
      step: 0.1,
      validator: (value) =>
          value == null || value.trim().isEmpty || parseDistanceText() != null
          ? null
          : s.invalidNumber,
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
              if (widget.showPrevious && widget.previous != null)
                TextButton(
                  onPressed: () {
                    final p = widget.previous!;
                    load.text = p.loadKg == null ? '' : _trimNum(p.loadKg!);
                    reps.text = p.repetitions?.toString() ?? '';
                    duration.text = p.durationSeconds == null
                        ? ''
                        : clockDuration(p.durationSeconds!);
                    distance.text = p.distanceMeters == null
                        ? ''
                        : kmInputText(p.distanceMeters!);
                  },
                  child: Text(tr(context, 'Use previous values', '帶入上次數值')),
                ),
              if (mode == ExerciseMeasurement.loadReps ||
                  mode == ExerciseMeasurement.assisted)
                field(load, s.loadKg),
              if (mode == ExerciseMeasurement.loadReps ||
                  mode == ExerciseMeasurement.assisted ||
                  mode == ExerciseMeasurement.bodyweight)
                field(reps, s.reps, integer: true, step: 1),
              if (mode == ExerciseMeasurement.time ||
                  mode == ExerciseMeasurement.distance)
                durationField(),
              if (mode == ExerciseMeasurement.distance) distanceField(),
              ExpansionTile(
                key: PageStorageKey('set-details-${widget.id}'),
                title: Text(tr(context, 'Set details', '組別細節')),
                children: [
                  DropdownButtonFormField<TrainingSetType>(
                    initialValue: setType,
                    decoration: InputDecoration(
                      labelText: tr(context, 'Set type', '組別類型'),
                    ),
                    items: TrainingSetType.values
                        .map(
                          (t) => DropdownMenuItem(
                            value: t,
                            child: Text(setTypeLabel(context, t)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => setType = v);
                    },
                  ),
                  TextFormField(
                    controller: rir,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'RIR (0–10)'),
                    validator: (v) {
                      if (v == null || v.isEmpty) return null;
                      final n = int.tryParse(v);
                      return n == null || n < 0 || n > 10 || (failure && n != 0)
                          ? s.invalidNumber
                          : null;
                    },
                  ),
                  TextFormField(
                    controller: rpe,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'RPE (1–10)',
                      helperText: tr(
                        context,
                        'How hard the set felt: 10 = max effort, 8 = about 2 reps left',
                        '這組有多吃力：10 = 極限，8 = 大約還能做 2 下',
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.isEmpty) return null;
                      final n = double.tryParse(v);
                      return n == null || !n.isFinite || n < 1 || n > 10
                          ? s.invalidNumber
                          : null;
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr(context, 'Failure', '力竭')),
                    value: failure,
                    onChanged: (v) => setState(() {
                      failure = v;
                      if (v) rir.text = '0';
                    }),
                  ),
                  TextField(
                    controller: technique,
                    decoration: InputDecoration(
                      labelText: tr(context, 'Technique', '技巧'),
                    ),
                  ),
                  TextField(
                    controller: setNote,
                    decoration: InputDecoration(
                      labelText: tr(context, 'Set notes', '組別備註'),
                    ),
                  ),
                ],
              ),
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
              ExerciseMeasurement.distance =>
                duration.text.trim().isEmpty && distance.text.trim().isEmpty,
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
                durationSeconds: parseDurationText(),
                distanceMeters: parseDistanceText(),
                completed: completed,
                type: setType,
                rir: failure ? 0 : int.tryParse(rir.text),
                rpe: double.tryParse(rpe.text),
                failure: failure,
                technique: technique.text,
                note: setNote.text,
              ),
            );
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}
