import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/strings.dart';
import '../../../core/forge_components.dart';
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
  String? overrideTemplate;

  Future<void> open(String title, Widget page) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: page is WorkoutPage ? null : AppBar(title: Text(title)),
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
      if (templateId != null &&
          WorkoutRepository(widget.database).active() == null &&
          ProgramRepository(widget.database)
              .templateExercises(templateId)
              .isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                context,
                'Add exercises to this day in Programs first.',
                '請先在課表中新增這個訓練日的動作。',
              ),
            ),
          ),
        );
        return;
      }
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
      overrideTemplate = null;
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
    final program = selectedId == LocalAccount.free
        ? null
        : programs.where((p) => p.id == selectedId).firstOrNull ??
              programs.firstOrNull;
    final slot = program == null
        ? null
        : repository.scheduledSlot(program, DateTime.now());
    final templates = program == null
        ? <WorkoutTemplate>[]
        : repository.templates(program.id);
    final chosen = templates.where((t) => t.id == overrideTemplate).firstOrNull;
    final scheduled =
        chosen ?? templates.where((t) => t.id == slot?.templateId).firstOrNull;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final target = scheduled == null
        ? <TemplateExercise>[]
        : repository.templateExercises(scheduled.id);
    final running = active != null;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            ForgeHeading(
              title: s.training,
              actions: [
                IconButton(
                  tooltip: s.programs,
                  onPressed: () =>
                      open(s.programs, ProgramPage(database: widget.database)),
                  icon: const Icon(Icons.more_horiz),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(s.activeProgram, style: theme.textTheme.bodySmall),
            const SizedBox(height: 6),
            if (program != null)
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(program.name, style: theme.textTheme.titleLarge),
                        const SizedBox(height: 4),
                        Text(switch (program.schedule) {
                          ProgramSchedule.weekly => s.weekly,
                          ProgramSchedule.rotating => s.rotating,
                          ProgramSchedule.flexible => s.flexible,
                        }, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: tr(context, 'Switch program', '切換課表'),
                    initialValue: program.id,
                    onSelected: (id) {
                      widget.database.setPreference(
                        'selected_training_program',
                        id,
                      );
                      setState(() => overrideTemplate = null);
                    },
                    itemBuilder: (_) => [
                      for (final p in programs)
                        PopupMenuItem(value: p.id, child: Text(p.name)),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Text(
                            tr(context, 'Switch', '切換'),
                            style: TextStyle(color: c.primary),
                          ),
                          const Icon(Icons.keyboard_arrow_down, size: 18),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            if (program == null && selectedId == LocalAccount.free)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr(context, 'Free training', '自由訓練')),
                trailing: programs.isEmpty
                    ? null
                    : PopupMenuButton<String>(
                        tooltip: tr(context, 'Switch program', '切換課表'),
                        onSelected: (id) {
                          widget.database.setPreference(
                            'selected_training_program',
                            id,
                          );
                          setState(() => overrideTemplate = null);
                        },
                        itemBuilder: (_) => [
                          for (final p in programs)
                            PopupMenuItem(value: p.id, child: Text(p.name)),
                        ],
                        icon: const Icon(Icons.swap_horiz),
                      ),
              ),
            if (program == null && selectedId != LocalAccount.free)
              ForgePanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.firstProgram, style: theme.textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text(
                      s.firstProgramDescription,
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => open(
                        s.programs,
                        ProgramPage(database: widget.database),
                      ),
                      icon: const Icon(Icons.add),
                      label: Text(s.addProgram),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 16),
            ForgeSection(
              title: tr(context, 'Next workout', '下一次訓練'),
              action: running || templates.isEmpty
                  ? null
                  : TextButton(
                      onPressed: () async {
                        final chosen = await showDialog<WorkoutTemplate>(
                          context: context,
                          builder: (ctx) => SimpleDialog(
                            title: Text(tr(ctx, 'Choose a workout', '選擇訓練')),
                            children: [
                              for (final t in templates)
                                SimpleDialogOption(
                                  onPressed: () => Navigator.pop(ctx, t),
                                  child: Text(t.name),
                                ),
                            ],
                          ),
                        );
                        if (mounted && chosen != null)
                          setState(() => overrideTemplate = chosen.id);
                      },
                      child: Text(tr(context, 'Change day', '更換訓練日')),
                    ),
            ),
            ForgePanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    running
                        ? s.activeTraining
                        : chosen != null
                        ? tr(context, 'Selected workout', '選擇的訓練')
                        : s.todayTraining,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    active?.templateName ??
                        (running
                            ? s.activeTraining
                            : scheduled?.name ??
                                  (slot?.isRest == true
                                      ? s.restDay
                                      : s.notScheduled)),
                    style: theme.textTheme.titleLarge,
                  ),
                  if (running) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${s.started} · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(active.startedAt.toLocal()))}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  if (!running && scheduled != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${target.length} ${s.exercises.toLowerCase()} · ${s.targetSetsValue(target.fold<int>(0, (n, e) => n + e.targetSets))}',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (scheduled.note.isNotEmpty)
                      Text(scheduled.note, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 12),
                    const Divider(),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr(context, 'Exercise', '動作'),
                            style: theme.textTheme.labelLarge,
                          ),
                        ),
                        SizedBox(
                          width: 42,
                          child: Text(
                            tr(context, 'Sets', '組數'),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelLarge,
                          ),
                        ),
                        SizedBox(
                          width: 64,
                          child: Text(
                            tr(context, 'Reps', '次數'),
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelLarge,
                          ),
                        ),
                      ],
                    ),
                    for (final e in target) ...[
                      const SizedBox(height: 10),
                      const Divider(),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: Text(e.name)),
                          SizedBox(
                            width: 42,
                            child: Text(
                              '${e.targetSets}',
                              textAlign: TextAlign.center,
                            ),
                          ),
                          SizedBox(
                            width: 64,
                            child: Text(e.repsLabel, textAlign: TextAlign.end),
                          ),
                        ],
                      ),
                    ],
                  ],
                  if (running || scheduled != null) ...[
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: busy
                            ? null
                            : () => start(running ? null : scheduled?.id),
                        icon: const Icon(Icons.play_arrow_rounded, size: 18),
                        label: Text(running ? s.resumeWorkout : s.startWorkout),
                      ),
                    ),
                  ],
                  if (!running && scheduled == null) ...[
                    const SizedBox(height: 8),
                    Text(
                      tr(
                        context,
                        'Choose a template or start an empty workout.',
                        '選擇模板，或開始空白訓練。',
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            if (!running &&
                program != null &&
                program.schedule == ProgramSchedule.rotating &&
                slot != null)
              TextButton(
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(tr(ctx, 'Advance rotation?', '推進訓練循環？')),
                      content: Text(
                        tr(
                          ctx,
                          'Skip this slot or mark its rest day as passed. No workout is recorded.',
                          '跳過此訓練日或結束休息日，不會新增訓練紀錄。',
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text(s.cancel),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text(tr(ctx, 'Advance', '下一天')),
                        ),
                      ],
                    ),
                  );
                  if (mounted && confirm == true) {
                    try {
                      repository.advanceRotation(program.id);
                      setState(() => overrideTemplate = null);
                    } catch (_) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(s.saveError)));
                    }
                  }
                },
                child: Text(
                  slot.isRest
                      ? tr(context, 'Complete rest day', '完成休息日')
                      : tr(context, 'Skip this slot', '跳過此訓練日'),
                ),
              ),
            const SizedBox(height: 22),
            ForgeSection(title: s.templates),
            if (templates.isEmpty)
              Text(s.noTemplates, style: theme.textTheme.bodySmall),
            for (final t in templates) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t.name),
                subtitle: Text(
                  '${repository.templateExercises(t.id).length} ${s.exercises.toLowerCase()} · ${s.targetSetsValue(repository.templateExercises(t.id).fold<int>(0, (n, e) => n + e.targetSets))}',
                ),
                trailing: IconButton(
                  tooltip: s.startTemplate,
                  onPressed: busy || running ? null : () => start(t.id),
                  icon: const Icon(Icons.play_arrow_rounded),
                ),
                onTap: busy || running
                    ? null
                    : () => setState(() => overrideTemplate = t.id),
              ),
              const Divider(),
            ],
            if (!running)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: TextButton.icon(
                  onPressed: busy ? null : () => start(),
                  icon: const Icon(Icons.add),
                  label: Text(s.startEmptyWorkout),
                ),
              ),
            const SizedBox(height: 16),
            ForgeSection(title: s.workoutLibrary),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.view_list_outlined),
              title: Text(s.programs),
              subtitle: Text(s.managePrograms),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  open(s.programs, ProgramPage(database: widget.database)),
            ),
            const Divider(),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.fitness_center),
              title: Text(s.exercises),
              subtitle: Text(
                s.exerciseCount(
                  ExerciseRepository(widget.database).list().length,
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  open(s.exercises, ExercisePage(database: widget.database)),
            ),
          ],
        ),
      ),
    );
  }
}
