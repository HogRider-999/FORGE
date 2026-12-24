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

  Future<void> _archive(Exercise exercise) async {
    final strings = ForgeStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(strings.archivePrompt),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(strings.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(strings.archive),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      repository.archive(exercise.id);
      setState(_reload);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ForgeStrings.of(context).saveError)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ForgeStrings.of(context);
    final items = exercises;
    if (items == null) return Center(child: Text(strings.startupError));
    if (items.isEmpty) {
      return EmptyState(
        message: strings.noExercises,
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
              padding: const EdgeInsets.all(16),
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _addCommon,
                    child: Text(tr(context, 'Repair catalog', '修復動作庫')),
                  ),
                  FilledButton(
                    onPressed: _edit,
                    child: Text(strings.addExercise),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    FilterChip(
                      label: Text(tr(context, 'Favorites', '收藏')),
                      selected: favoritesOnly,
                      onSelected: (v) => setState(() => favoritesOnly = v),
                    ),
                    const SizedBox(width: 8),
                    for (final m in muscles) ...[
                      ChoiceChip(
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
                padding: const EdgeInsets.all(16),
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: equipmentFilter,
                  decoration: InputDecoration(
                    labelText: tr(context, 'Equipment', '器材'),
                  ),
                  items: equipmentOptions
                      .map(
                        (e) => DropdownMenuItem(
                          value: e,
                          child: Row(
                            children: [
                              EquipmentIcon(e, size: 20),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  gearLabel(context, e),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => equipmentFilter = v);
                  },
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${filtered.length} / ${items.length} ${tr(context, "exercises", "個動作")}',
                  style: Theme.of(context).textTheme.bodySmall,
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
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final exercise = filtered[index];
                        return ListTile(
                          leading: EquipmentIcon(
                            exercise.equipment,
                            exerciseId: exercise.id,
                          ),
                          title: Text(
                            movementLabel(context, exercise.id, exercise.name),
                          ),
                          subtitle: Text(
                            [
                              if (exercise.muscle.isNotEmpty)
                                gearLabel(context, exercise.muscle),
                              if (exercise.equipment.isNotEmpty)
                                gearLabel(context, exercise.equipment),
                              _measurementLabel(strings, exercise.measurement),
                            ].join(' · '),
                          ),
                          onTap: () => _edit(exercise),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: tr(context, 'Favorite', '收藏'),
                                icon: Icon(
                                  exercise.favorite
                                      ? Icons.star
                                      : Icons.star_border,
                                ),
                                onPressed: () {
                                  try {
                                    repository.setFavorite(
                                      exercise.id,
                                      !exercise.favorite,
                                    );
                                    setState(_reload);
                                  } catch (_) {
                                    ScaffoldMessenger.of(context).showSnackBar(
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
                decoration: InputDecoration(labelText: s.exerciseName),
                validator: (value) => value == null || value.trim().isEmpty
                    ? s.requiredField
                    : null,
              ),
              TextFormField(
                controller: equipment,
                decoration: InputDecoration(labelText: s.equipment),
              ),
              TextFormField(
                controller: muscle,
                decoration: InputDecoration(
                  labelText: tr(context, 'Primary muscle', '主要肌群'),
                ),
              ),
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
