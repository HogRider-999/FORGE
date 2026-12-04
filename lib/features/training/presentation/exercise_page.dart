import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/empty_state.dart';
import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';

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
    final needle = query.trim().toLowerCase();
    final filtered = items
        .where(
          (exercise) =>
              exercise.name.toLowerCase().contains(needle) ||
              exercise.equipment.toLowerCase().contains(needle),
        )
        .toList();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                decoration: InputDecoration(
                  labelText: strings.searchExercises,
                  prefixIcon: const Icon(Icons.search),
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
                    child: Text(strings.addCommonExercises),
                  ),
                  FilledButton(
                    onPressed: _edit,
                    child: Text(strings.addExercise),
                  ),
                ],
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(child: Text(strings.noMatchingExercises))
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final exercise = filtered[index];
                        return ListTile(
                          title: Text(exercise.name),
                          subtitle: Text(
                            _measurementLabel(strings, exercise.measurement),
                          ),
                          onTap: () => _edit(exercise),
                          trailing: IconButton(
                            tooltip: strings.archive,
                            icon: const Icon(Icons.archive_outlined),
                            onPressed: () => _archive(exercise),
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
  late final TextEditingController equipment;
  late ExerciseMeasurement measurement;
  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.exercise?.name);
    equipment = TextEditingController(text: widget.exercise?.equipment);
    measurement = widget.exercise?.measurement ?? ExerciseMeasurement.loadReps;
  }

  @override
  void dispose() {
    name.dispose();
    equipment.dispose();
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
              ),
            );
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}
