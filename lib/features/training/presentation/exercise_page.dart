import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/empty_state.dart';
import '../../../core/forge_components.dart';
import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';
import 'equipment_icon.dart';

class ExercisePage extends StatefulWidget {
  const ExercisePage({super.key, required this.database});
  final ForgeDatabase database;

  @override
  State<ExercisePage> createState() => _ExercisePageState();
}

class _ExercisePageState extends State<ExercisePage> {
  late ExerciseRepository repository;
  List<Exercise>? exercises;
  String query = '';
  String muscleFilter = 'All', equipmentFilter = 'All';
  bool favoritesOnly = false;
  final searchController = TextEditingController();

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  void _clearFilters() => setState(() {
    query = '';
    searchController.clear();
    muscleFilter = 'All';
    equipmentFilter = 'All';
    favoritesOnly = false;
  });

  @override
  void initState() {
    super.initState();
    repository = ExerciseRepository(widget.database);
    _reload();
  }

  void _reload() {
    try {
      exercises = repository.list();
    } catch (_) {
      exercises = null;
    }
  }

  void _addCommon() {
    final strings = ForgeStrings.of(context);
    try {
      repository.addCommonExercises(
        traditionalChinese:
            Localizations.localeOf(context).languageCode == 'zh',
      );
      setState(_reload);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(strings.commonExercisesAdded)));
    } catch (_) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(strings.saveError)));
    }
  }

  Future<void> _edit([Exercise? exercise]) async {
    final result = await showDialog<Exercise>(
      context: context,
      builder: (_) => _ExerciseDialog(exercise: exercise),
    );
    if (!mounted || result == null) return;
    try {
      repository.save(result);
      setState(_reload);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ForgeStrings.of(context).saveError)),
        );
      }
    }
  }

  void _archive(Exercise exercise) {
    final strings = ForgeStrings.of(context);
    try {
      repository.archive(exercise.id);
      setState(_reload);
    } catch (_) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(strings.saveError)));
      return;
    }
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 4),
          content: Text(
            '${movementLabel(context, exercise.id, exercise.name)} · '
            '${tr(context, 'Archived', '已封存')}',
          ),
          action: SnackBarAction(
            label: tr(context, 'Undo', '復原'),
            onPressed: () {
              try {
                repository.save(
                  Exercise(
                    id: exercise.id,
                    name: exercise.name,
                    measurement: exercise.measurement,
                    equipment: exercise.equipment,
                    archived: false,
                    muscle: exercise.muscle,
                    favorite: exercise.favorite,
                  ),
                );
                if (mounted) setState(_reload);
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(strings.saveError)));
                }
              }
            },
          ),
        ),
      );
  }

  /// Exercise detail: recent finished sessions with their best set.
  void _showDetail(Exercise exercise) {
    final strings = ForgeStrings.of(context);
    final workouts = WorkoutRepository(widget.database);
    // (session, best set, completed set count), newest first.
    final sessions = <(WorkoutSession, WorkoutSet, int)>[];
    for (final session in workouts.history()) {
      for (final entry in workouts.exercises(session.id)) {
        if (entry.exerciseId != exercise.id) continue;
        final sets = workouts.sets(entry.id);
        final best = _bestCompletedSet(sets, exercise.measurement);
        if (best != null) {
          sessions.add((
            session,
            best,
            sets.where((set) => set.completed).length,
          ));
        }
      }
      if (sessions.length >= 10) break;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final subtitle = [
          if (exercise.muscle.isNotEmpty)
            gearLabel(sheetContext, exercise.muscle),
          if (exercise.equipment.isNotEmpty)
            gearLabel(sheetContext, exercise.equipment),
          _measurementLabel(strings, exercise.measurement),
        ].join(' · ');
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    EquipmentIcon(exercise.equipment, exerciseId: exercise.id),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        movementLabel(sheetContext, exercise.id, exercise.name),
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        _edit(exercise);
                      },
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: Text(strings.editExercise),
                    ),
                  ],
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: Theme.of(sheetContext).textTheme.bodyMedium,
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  tr(sheetContext, 'Recent sessions', '最近訓練'),
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (sessions.isEmpty)
                  Text(
                    tr(
                      sheetContext,
                      'No completed sessions yet.',
                      '尚無已完成訓練紀錄。',
                    ),
                  )
                else
                  for (final (session, best, done) in sessions)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        MaterialLocalizations.of(sheetContext)
                            .formatMediumDate(session.startedAt.toLocal()),
                      ),
                      subtitle: Text(
                        [
                          if (session.templateName != null)
                            session.templateName!,
                          '$done ${tr(sheetContext, done == 1 ? 'completed set' : 'completed sets', '完成組數')}',
                        ].join(' · '),
                      ),
                      trailing: Text(
                        '${tr(sheetContext, 'Best', '最佳')} '
                        '${_bestSetLabel(strings, best)}',
                        style: Theme.of(sheetContext).textTheme.titleSmall
                            ?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ForgeStrings.of(context);
    final items = exercises;
    if (items == null) {
      return EmptyState(
        message: strings.startupError,
        icon: Icons.error_outline,
        action: FilledButton(
          onPressed: () => setState(_reload),
          child: Text(tr(context, 'Retry', '重試')),
        ),
      );
    }
    if (items.isEmpty) {
      return EmptyState(
        message: strings.noExercises,
        icon: Icons.fitness_center_outlined,
        action: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FilledButton(onPressed: _edit, child: Text(strings.addExercise)),
            TextButton(
              onPressed: _addCommon,
              child: Text(strings.addCommonExercises),
            ),
          ],
        ),
      );
    }
    final muscles = [
      'All',
      ...items
          .map((e) => e.muscle)
          .where((e) => e.isNotEmpty && e != 'All')
          .toSet(),
    ];
    final equipmentOptions = [
      'All',
      ...items
          .map((e) => e.equipment)
          .where((e) => e.isNotEmpty && e != 'All')
          .toSet(),
    ];
    if (!muscles.contains(muscleFilter)) muscleFilter = 'All';
    if (!equipmentOptions.contains(equipmentFilter)) equipmentFilter = 'All';
    final needle = query.trim().toLowerCase();
    final filtered = items
        .where(
          (exercise) =>
              ExerciseRepository.matches(exercise, needle) &&
              (muscleFilter == 'All' || exercise.muscle == muscleFilter) &&
              (equipmentFilter == 'All' ||
                  exercise.equipment == equipmentFilter) &&
              (!favoritesOnly || exercise.favorite),
        )
        .toList();
    filtered.sort(
      (a, b) => a.favorite == b.favorite
          ? a.name.toLowerCase().compareTo(b.name.toLowerCase())
          : a.favorite
          ? -1
          : 1,
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: searchController,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => FocusScope.of(context).unfocus(),
                decoration: InputDecoration(
                  labelText: strings.searchExercises,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: tr(context, 'Clear search', '清除搜尋'),
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            query = '';
                            searchController.clear();
                          }),
                        ),
                ),
                onChanged: (value) => setState(() => query = value),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: LayoutBuilder(
                builder: (context, bounds) {
                  final count = Text(
                    '${filtered.length} / ${items.length}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  );
                  final repair = TextButton(
                    onPressed: _addCommon,
                    child: Text(
                      tr(context, 'Repair catalog', '修復動作庫'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                  final add = FilledButton(
                    onPressed: _edit,
                    child: Text(
                      strings.addExercise,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                  if (bounds.maxWidth < 340 ||
                      MediaQuery.textScalerOf(context).scale(14) > 19) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            count,
                            const Spacer(),
                            Flexible(child: repair),
                          ],
                        ),
                        add,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      count,
                      const Spacer(),
                      Flexible(child: repair),
                      const SizedBox(width: 8),
                      Flexible(child: add),
                    ],
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilterChip(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 11,
                      ),
                      label: Text(tr(context, 'Favorites', '收藏')),
                      selected: favoritesOnly,
                      onSelected: (v) => setState(() => favoritesOnly = v),
                    ),
                    const SizedBox(width: 8),
                    for (final m in muscles) ...[
                      ChoiceChip(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 11,
                        ),
                        label: Text(gearLabel(context, m)),
                        selected: m == muscleFilter,
                        onSelected: (_) => setState(() => muscleFilter = m),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
            ),
            if (equipmentOptions.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final e in equipmentOptions) ...[
                        ChoiceChip(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 11,
                          ),
                          avatar: e == 'All'
                              ? null
                              : EquipmentIcon(e, size: 18),
                          label: Text(
                            e == 'All'
                                ? tr(context, 'All equipment', '所有器材')
                                : gearLabel(context, e),
                          ),
                          selected: e == equipmentFilter,
                          onSelected: (_) =>
                              setState(() => equipmentFilter = e),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.search_off,
                            size: 40,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                          const SizedBox(height: 12),
                          Text(strings.noMatchingExercises),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _clearFilters,
                            child: Text(
                              tr(context, 'Clear search & filters', '清除搜尋與篩選'),
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final exercise = filtered[index];
                        return Dismissible(
                          key: ValueKey('exercise-${exercise.id}'),
                          direction: DismissDirection.endToStart,
                          movementDuration:
                              MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          resizeDuration:
                              MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            color: Theme.of(context).colorScheme.error
                                .withValues(alpha: .12),
                            child: Icon(
                              Icons.archive_outlined,
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                          onDismissed: (_) => _archive(exercise),
                          child: ListTile(
                            leading: EquipmentIcon(
                              exercise.equipment,
                              exerciseId: exercise.id,
                            ),
                            title: Text(
                              movementLabel(
                                context,
                                exercise.id,
                                exercise.name,
                              ),
                            ),
                            subtitle: Text(
                              [
                                if (exercise.muscle.isNotEmpty)
                                  gearLabel(context, exercise.muscle),
                                if (exercise.equipment.isNotEmpty)
                                  gearLabel(context, exercise.equipment),
                                _measurementLabel(
                                  strings,
                                  exercise.measurement,
                                ),
                              ].join(' · '),
                            ),
                            onTap: () => _showDetail(exercise),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: exercise.favorite
                                      ? tr(context, 'Remove favorite', '取消收藏')
                                      : tr(context, 'Favorite', '收藏'),
                                  icon: Icon(
                                    exercise.favorite
                                        ? Icons.star
                                        : Icons.star_border,
                                    color: exercise.favorite
                                        ? Theme.of(context).colorScheme.primary
                                        : null,
                                  ),
                                  onPressed: () {
                                    try {
                                      repository.setFavorite(
                                        exercise.id,
                                        !exercise.favorite,
                                      );
                                      setState(_reload);
                                    } catch (_) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            SnackBar(
                                              content: Text(strings.saveError),
                                            ),
                                          );
                                    }
                                  },
                                ),
                                IconButton(
                                  tooltip: strings.archive,
                                  icon: const Icon(Icons.archive_outlined),
                                  onPressed: () => _archive(exercise),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Best completed set, preferring non-warmup sets. Heavier wins for loaded
/// work; less assistance wins for assisted work.
WorkoutSet? _bestCompletedSet(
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

String _trimNum(double value) =>
    value == value.roundToDouble() ? '${value.toInt()}' : '$value';

String _bestSetLabel(ForgeStrings s, WorkoutSet set) {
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

String _measurementLabel(ForgeStrings s, ExerciseMeasurement mode) =>
    switch (mode) {
      ExerciseMeasurement.loadReps => s.loadReps,
      ExerciseMeasurement.bodyweight => s.bodyweight,
      ExerciseMeasurement.assisted => s.assisted,
      ExerciseMeasurement.time => s.time,
      ExerciseMeasurement.distance => s.distance,
    };

class _ExerciseDialog extends StatefulWidget {
  const _ExerciseDialog({this.exercise});
  final Exercise? exercise;
  @override
  State<_ExerciseDialog> createState() => _ExerciseDialogState();
}

class _ExerciseDialogState extends State<_ExerciseDialog> {
  final formKey = GlobalKey<FormState>();
  late final TextEditingController name;
  late final TextEditingController equipment, muscle;
  late ExerciseMeasurement measurement;
  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.exercise?.name);
    equipment = TextEditingController(text: widget.exercise?.equipment);
    muscle = TextEditingController(text: widget.exercise?.muscle);
    measurement = widget.exercise?.measurement ?? ExerciseMeasurement.loadReps;
  }

  @override
  void dispose() {
    name.dispose();
    equipment.dispose();
    muscle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    return AlertDialog(
      title: Text(widget.exercise == null ? s.addExercise : s.editExercise),
      content: Form(
        key: formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(labelText: s.exerciseName),
                validator: (value) => value == null || value.trim().isEmpty
                    ? s.requiredField
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: equipment,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText:
                      '${s.equipment} (${tr(context, 'optional', '選填')})',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: muscle,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: tr(
                    context,
                    'Primary muscle (optional)',
                    '主要肌群（選填）',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<ExerciseMeasurement>(
                initialValue: measurement,
                decoration: InputDecoration(labelText: s.measurement),
                items: [
                  for (final mode in ExerciseMeasurement.values)
                    DropdownMenuItem(
                      value: mode,
                      child: Text(_measurementLabel(s, mode)),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => measurement = value);
                },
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
            if (!formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              Exercise(
                id: widget.exercise?.id ?? const Uuid().v4(),
                name: name.text,
                equipment: equipment.text,
                measurement: measurement,
                archived: widget.exercise?.archived ?? false,
                muscle: muscle.text,
                favorite: widget.exercise?.favorite ?? false,
              ),
            );
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}
