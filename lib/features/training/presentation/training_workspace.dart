import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/strings.dart';
import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';
import 'exercise_page.dart';
import 'program_page.dart';
import 'workout_page.dart';
import 'equipment_icon.dart';

part 'studio_library.dart';

class TrainingWorkspace extends StatefulWidget {
  const TrainingWorkspace({super.key, required this.database});
  final ForgeDatabase database;

  @override
  State<TrainingWorkspace> createState() => _TrainingWorkspaceState();
}

class _TrainingWorkspaceState extends State<TrainingWorkspace>
    with WidgetsBindingObserver {
  List<Exercise>? catalog;
  Map<String, String> gear = {};
  int? previewDay;
  Timer? midnight;
  Widget? previous;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    renew();
  }

  void renew() {
    midnight?.cancel();
    final now = DateTime.now();
    midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () => didChangeAppLifecycleState(AppLifecycleState.resumed),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      renew();
      setState(() {});
    }
  }

  @override
  void dispose() {
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void refresh() {
    if (mounted) {
      setState(() {
        catalog = null;
      });
    }
  }

  Future<void> editProgram(TrainingProgram p) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) =>
            ProgramDetailPage(database: widget.database, programId: p.id),
      ),
    );
    refresh();
  }

  Future<void> assign(
    TrainingProgram p,
    List<WorkoutTemplate> days,
    int weekday,
  ) async {
    if (days.isEmpty) {
      await editProgram(p);
      return;
    }
    final d = await showDialog<WorkoutTemplate>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text(tr(c, 'Assign day', '指派訓練日')),
        children: [
          for (final day in days)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, day),
              child: Text(day.name),
            ),
        ],
      ),
    );
    if (!mounted || d == null) {
      return;
    }
    try {
      ProgramRepository(widget.database)
          .setWeekly(const Uuid().v4(), p.id, weekday, d.id);
      setState(() {});
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ForgeStrings.of(context).saveError)),
      );
    }
  }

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
    refresh();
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
    try {
      return previous = content(context);
    } catch (e) {
      debugPrint('Training read failed: ${e.runtimeType}');
      return Column(
        children: [
          TextButton.icon(
            onPressed: refresh,
            icon: const Icon(Icons.refresh),
            label: Text(tr(context, 'Could not load. Retry', '無法載入，重試')),
          ),
          if (previous != null) Expanded(child: previous!),
        ],
      );
    }
  }

  Widget content(BuildContext context) {
    final s = ForgeStrings.of(context);
    final repository = ProgramRepository(widget.database);
    final programs = repository.programs();
    final active = WorkoutRepository(widget.database).active();
    final selectedId = widget.database.preference('selected_training_program');
    final program = selectedId == LocalAccount.free
        ? null
        : programs.where((p) => p.id == selectedId).firstOrNull ??
              programs.firstOrNull;
    final labels = SeedLabels(context, widget.database);
    final weekly = program?.schedule == ProgramSchedule.weekly;
    final now = DateTime.now();
    final day = weekly ? previewDay ?? now.weekday : now.weekday;
    final preview = day != now.weekday;
    final slots = program == null
        ? <ScheduleSlot>[]
        : repository.slots(program.id);
    final slot = weekly
        ? slots.where((x) => x.weekday == day).firstOrNull
        : program == null
        ? null
        : repository.scheduledSlot(program, now);
    final templates = program == null
        ? <WorkoutTemplate>[]
        : repository.templates(program.id);
    final chosen = preview
        ? null
        : templates.where((t) => t.id == overrideTemplate).firstOrNull;
    final scheduled =
        chosen ?? templates.where((t) => t.id == slot?.templateId).firstOrNull;
    final theme = Theme.of(context);
    final c = theme.colorScheme;
    final target = scheduled == null
        ? <TemplateExercise>[]
        : repository.templateExercises(scheduled.id);
    final running = active != null && !preview;
    if (catalog == null) {
      catalog = ExerciseRepository(widget.database).list();
      gear = {for (final e in catalog!) e.id: e.equipment};
    }
    void manage() => open(s.programs, ProgramPage(database: widget.database));
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          key: const PageStorageKey<String>('training-workspace-list'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              sliver: SliverList.list(
                children: [
                  ForgeHeading(
                    title: s.training,
                    actions: [
                      TextButton.icon(
                        label: Text(s.programs),
                        icon: const Icon(
                          Icons.edit_calendar_outlined,
                          size: 19,
                        ),
                        onPressed: () => open(
                          s.programs,
                          ProgramPage(database: widget.database),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.activeProgram,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      if (program != null)
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => editProgram(program),
                          tooltip: tr(context, 'Edit program', '編輯課表'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (program != null)
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                labels.program(program),
                                style: theme.textTheme.titleLarge,
                              ),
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
                            setState(() {
                              previewDay = null;
                              overrideTemplate = null;
                            });
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: LocalAccount.free,
                              child: Text(tr(context, 'Free training', '自由訓練')),
                            ),
                            for (final p in programs)
                              PopupMenuItem(
                                value: p.id,
                                child: Text(labels.program(p)),
                              ),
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
                                setState(() {
                                  previewDay = null;
                                  overrideTemplate = null;
                                });
                              },
                              itemBuilder: (_) => [
                                for (final p in programs)
                                  PopupMenuItem(
                                    value: p.id,
                                    child: Text(labels.program(p)),
                                  ),
                              ],
                              icon: const Icon(Icons.swap_horiz),
                            ),
                    ),
                  if (program == null && selectedId != LocalAccount.free)
                    ForgePanel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.firstProgram,
                            style: theme.textTheme.titleLarge,
                          ),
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
                  if (weekly && program != null) ...[
                    Row(
                      children: [
                        for (int i = 1; i <= 7; i++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 2,
                              ),
                              child: Material(
                                color: i == day ? c.primary : c.surface,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: BorderSide(
                                    color: i == day
                                        ? c.primary
                                        : c.outlineVariant,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: () => setState(() {
                                    previewDay = i == now.weekday ? null : i;
                                    overrideTemplate = null;
                                  }),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          tr(
                                            context,
                                            [
                                              'M',
                                              'T',
                                              'W',
                                              'T',
                                              'F',
                                              'S',
                                              'S',
                                            ][i - 1],
                                            '一二三四五六日'[i - 1],
                                          ),
                                          style: TextStyle(
                                            color: i == day
                                                ? c.onPrimary
                                                : c.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Icon(
                                          slots.any(
                                                (x) =>
                                                    x.weekday == i && !x.isRest,
                                              )
                                              ? Icons.circle
                                              : Icons.remove,
                                          size: 10,
                                          color: i == day
                                              ? c.onPrimary
                                              : c.onSurface,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (slot?.templateId == null)
                      TextButton.icon(
                        onPressed: () => assign(program, templates, day),
                        icon: const Icon(Icons.add),
                        label: Text(tr(context, 'Assign day', '指派訓練日')),
                      ),
                  ],
                  const Divider(),
                  const SizedBox(height: 16),
                  ForgeSection(
                    title: preview
                        ? tr(context, 'Preview', '訓練預覽')
                        : tr(context, 'Next workout', '下一次訓練'),
                    action: preview || running || templates.isEmpty
                        ? null
                        : TextButton(
                            onPressed: () async {
                              final selection = await showDialog<String>(
                                context: context,
                                builder: (ctx) => SimpleDialog(
                                  title: Text(
                                    tr(ctx, 'This workout only', '只更換本次訓練'),
                                  ),
                                  children: [
                                    if (overrideTemplate != null)
                                      SimpleDialogOption(
                                        onPressed: () => Navigator.pop(ctx, ''),
                                        child: Text(
                                          tr(ctx, 'Use schedule', '恢復原排程'),
                                        ),
                                      ),
                                    for (final t in templates)
                                      SimpleDialogOption(
                                        onPressed: () =>
                                            Navigator.pop(ctx, t.id),
                                        child: Text(labels.day(t)),
                                      ),
                                  ],
                                ),
                              );
                              if (mounted && selection != null) {
                                setState(
                                  () => overrideTemplate = selection.isEmpty
                                      ? null
                                      : selection,
                                );
                              }
                            },
                            child: Text(tr(context, 'Change day', '更換訓練日')),
                          ),
                  ),
                  ForgePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          preview
                              ? tr(context, "Preview", "預覽")
                              : running
                              ? s.activeTraining
                              : chosen != null
                              ? tr(context, 'Selected workout', '選擇的訓練')
                              : s.todayTraining,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          (preview ? null : active?.templateName) ??
                              (running
                                  ? s.activeTraining
                                  : scheduled != null
                                  ? labels.day(scheduled)
                                  : (slot?.isRest == true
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
                            '${target.length} ${tr(context, 'exercises', '個動作')} · ${s.targetSetsValue(target.fold<int>(0, (n, e) => n + e.targetSets))}',
                            style: theme.textTheme.bodySmall,
                          ),
                          if (scheduled.note.isNotEmpty)
                            Text(
                              scheduled.note,
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                        if (!running &&
                            scheduled != null &&
                            target.isEmpty &&
                            program != null)
                          OutlinedButton.icon(
                            icon: const Icon(Icons.add),
                            label: Text(tr(context, 'Add exercises', '新增動作')),
                            onPressed: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => ForgeDayEditor(
                                    database: widget.database,
                                    programId: program.id,
                                    templateId: scheduled.id,
                                  ),
                                ),
                              );
                              if (mounted) setState(() {});
                            },
                          )
                        else if (!preview &&
                            (running || scheduled != null)) ...[
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: busy
                                  ? null
                                  : () => start(running ? null : scheduled?.id),
                              icon: const Icon(
                                Icons.play_arrow_rounded,
                                size: 18,
                              ),
                              label: Text(
                                running ? s.resumeWorkout : s.startWorkout,
                              ),
                            ),
                          ),
                        ],

                        if (!running && target.isNotEmpty)
                          Material(
                            color: Colors.transparent,
                            child: ExpansionTile(
                              key: PageStorageKey<String>(
                                'training-exercises-${program?.id ?? "none"}-${scheduled?.id ?? "none"}',
                              ),
                              tilePadding: EdgeInsets.zero,
                              title: Text(
                                tr(context, 'View exercises', '查看動作'),
                              ),
                              children: [
                                for (final (index, e) in target.indexed)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: EquipmentIcon(
                                      gear[e.exerciseId] ?? 'Other',
                                      exerciseId: e.exerciseId,
                                    ),
                                    title: Text(
                                      movementLabel(
                                        context,
                                        e.exerciseId,
                                        e.name,
                                      ),
                                    ),
                                    subtitle: Text(
                                      '${s.targetSetsValue(e.targetSets)}${e.repsLabel == "—" ? "" : " · ${e.repsLabel}"}',
                                    ),
                                    trailing: scheduled == null
                                        ? null
                                        : IconButton(
                                            tooltip: tr(
                                              context,
                                              'Remove from this day',
                                              '從這天移除',
                                            ),
                                            icon: const Icon(
                                              Icons.remove_circle_outline,
                                            ),
                                            onPressed: () async {
                                              final day = scheduled;
                                              try {
                                                repository
                                                    .removeTemplateExercise(
                                                      day.id,
                                                      e.id,
                                                    );
                                              } catch (_) {
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                        SnackBar(
                                                          content: Text(
                                                            s.saveError,
                                                          ),
                                                        ),
                                                      );
                                                }
                                                return;
                                              }
                                              if (!context.mounted) return;
                                              setState(() {});
                                              ScaffoldMessenger.of(context)
                                                ..clearSnackBars()
                                                ..showSnackBar(
                                                  SnackBar(
                                                    persist: false,
                                                    duration: const Duration(
                                                      seconds: 4,
                                                    ),
                                                    content: Row(
                                                      children: [
                                                        const Icon(
                                                          Icons.delete_outline,
                                                          color: Color(
                                                            0xffa3e635,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 10,
                                                        ),
                                                        Expanded(
                                                          child: Text(
                                                            tr(
                                                              context,
                                                              'Exercise removed',
                                                              '已移除動作',
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                    action: SnackBarAction(
                                                      label: tr(
                                                        context,
                                                        'Undo',
                                                        '復原',
                                                      ),
                                                      onPressed: () {
                                                        repository
                                                            .restoreExercise(
                                                              day.id,
                                                              e,
                                                              index,
                                                            );
                                                        if (mounted) {
                                                          setState(() {});
                                                        }
                                                      },
                                                    ),
                                                  ),
                                                );
                                            },
                                          ),
                                  ),
                              ],
                            ),
                          ),
                        if (!running && scheduled == null) ...[
                          const SizedBox(height: 8),
                          Text(
                            tr(
                              context,
                              templates.isEmpty
                                  ? 'Start empty or build a day in Programs.'
                                  : 'Change day or start an empty workout.',
                              templates.isEmpty
                                  ? '開始空白訓練，或到課表新增訓練日。'
                                  : '更換訓練日，或開始空白訓練。',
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
                            title: Text(
                              tr(ctx, 'Advance rotation?', '推進訓練循環？'),
                            ),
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
                        if (context.mounted && confirm == true) {
                          try {
                            repository.advanceRotation(program.id);
                            setState(() {
                              previewDay = null;
                              overrideTemplate = null;
                            });
                          } catch (_) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(s.saveError)),
                            );
                          }
                        }
                      },
                      child: Text(
                        slot.isRest
                            ? tr(context, 'Complete rest day', '完成休息日')
                            : tr(context, 'Skip this slot', '跳過此訓練日'),
                      ),
                    ),
                  if (!running && !preview)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: TextButton.icon(
                        onPressed: busy ? null : () => start(),
                        icon: const Icon(Icons.add),
                        label: Text(s.startEmptyWorkout),
                      ),
                    ),
                  const SizedBox(height: 16),
                  ForgeSection(
                    title: s.exercises,
                    action: IconButton(
                      tooltip: tr(context, 'Manage exercises', '管理動作'),
                      icon: const Icon(Icons.tune),
                      onPressed: () => open(
                        s.exercises,
                        ExercisePage(database: widget.database),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                14,
                0,
                14,
                // Tracks the floating bar height (size setting).
                MediaQuery.paddingOf(context).bottom + 20,
              ),
              sliver: _StudioLibrary(
                items: catalog!,
                days: templates,
                database: widget.database,
                changed: () => setState(() {}),
                manage: manage,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
