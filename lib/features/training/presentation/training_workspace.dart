import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';
import 'exercise_page.dart';
import 'program_page.dart';
import 'workout_page.dart';

class TrainingWorkspace extends StatefulWidget {
  const TrainingWorkspace({super.key, required this.database});
  final ForgeDatabase database;

  @override
  State<TrainingWorkspace> createState() => _TrainingWorkspaceState();
}

class _TrainingWorkspaceState extends State<TrainingWorkspace> {
  bool busy = false;

  Future<void> open(String title, Widget page) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: page,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> start([String? templateId]) async {
    if (busy) return;
    setState(() => busy = true);
    final s = ForgeStrings.of(context);
    try {
      if (WorkoutRepository(widget.database).active() == null) {
        final id = const Uuid().v4();
        if (templateId == null) {
          WorkoutRepository(widget.database).start(id, DateTime.now());
        } else {
          ProgramRepository(widget.database)
              .startTemplate(id, templateId, DateTime.now());
        }
      }
      await open(s.training, WorkoutPage(database: widget.database));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.workoutStartError)));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final repository = ProgramRepository(widget.database);
    final programs = repository.programs();
    final active = WorkoutRepository(widget.database).active();
    final selectedId = widget.database.preference('selected_training_program');
    final program =
        programs.where((p) => p.id == selectedId).firstOrNull ??
        programs.firstOrNull;
    final slot = program == null
        ? null
        : repository.scheduledSlot(program, DateTime.now());
    final templates = program == null
        ? <WorkoutTemplate>[]
        : repository.templates(program.id);
    final scheduled = templates
        .where((t) => t.id == slot?.templateId)
        .firstOrNull;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(s.training, style: Theme.of(context).textTheme.headlineMedium),
        Text(
          s.trainingWorkspace,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        if (active != null)
          FilledButton(
            onPressed: busy ? null : () => start(),
            child: Text(s.resumeWorkout),
          ),
        if (program == null) ...[
          Text(s.activeProgram, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.view_list_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 16),
                Text(
                  s.firstProgram,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  s.firstProgramDescription,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => open(
                      s.programs,
                      ProgramPage(database: widget.database),
                    ),
                    icon: const Icon(Icons.add),
                    label: Text(s.addProgram),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (program != null) ...[
          DropdownButtonFormField<String>(
            initialValue: program.id,
            decoration: InputDecoration(labelText: s.activeProgram),
            items: [
              for (final p in programs)
                DropdownMenuItem(value: p.id, child: Text(p.name)),
            ],
            onChanged: (id) {
              if (id != null) {
                widget.database.setPreference('selected_training_program', id);
                setState(() {});
              }
            },
          ),
          const SizedBox(height: 16),
          Text(s.today, style: Theme.of(context).textTheme.titleLarge),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              slot == null
                  ? s.notScheduled
                  : slot.isRest
                  ? s.restDay
                  : scheduled?.name ?? s.notScheduled,
            ),
            trailing: scheduled == null || active != null
                ? null
                : IconButton(
                    tooltip: s.startScheduled,
                    onPressed: busy ? null : () => start(scheduled.id),
                    icon: const Icon(Icons.play_arrow),
                  ),
          ),
          if (scheduled != null)
            for (final item in repository.templateExercises(scheduled.id))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(item.name),
                subtitle: Text(s.targetSetsValue(item.targetSets)),
              ),
          if (templates.isNotEmpty)
            Text(s.templates, style: Theme.of(context).textTheme.titleLarge),
          for (final template in templates)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(template.name),
              trailing: IconButton(
                tooltip: s.startTemplate,
                onPressed: busy || active != null
                    ? null
                    : () => start(template.id),
                icon: const Icon(Icons.play_arrow),
              ),
            ),
        ],
        const SizedBox(height: 24),
        Text(s.workoutLibrary, style: Theme.of(context).textTheme.titleLarge),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.view_list_outlined),
          title: Text(s.programs),
          subtitle: Text(s.managePrograms),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => open(s.programs, ProgramPage(database: widget.database)),
        ),
        const Divider(),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.fitness_center),
          title: Text(s.exercises),
          subtitle: Text(
            s.exerciseCount(ExerciseRepository(widget.database).list().length),
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () =>
              open(s.exercises, ExercisePage(database: widget.database)),
        ),
        if (active == null) ...[
          const SizedBox(height: 24),
          Text(s.quickStart, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              backgroundColor: Theme.of(context)
                  .colorScheme
                  .surfaceContainerHigh,
              side: BorderSide.none,
            ),
            onPressed: busy ? null : () => start(),
            icon: const Icon(Icons.add),
            label: Text(s.startEmptyWorkout),
          ),
        ],
      ],
    );
  }
}
