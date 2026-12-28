import 'preset_programs_page.dart';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/forge_components.dart';
import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';
import '../application/progression.dart';
import 'exercise_picker.dart';
import 'equipment_icon.dart';

enum _ProgramAction { rename, duplicate, archive }

enum _OrderAction { up, down, remove, edit, duplicate }

String _scheduleLabel(ForgeStrings s, ProgramSchedule value) => switch (value) {
  ProgramSchedule.weekly => s.weekly,
  ProgramSchedule.rotating => s.rotating,
  ProgramSchedule.flexible => s.flexible,
};

String _previousLabel(WorkoutSet set) {
  String num(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
  final parts = <String>[
    if (set.loadKg != null) '${num(set.loadKg!)} kg',
    if (set.repetitions != null) '× ${set.repetitions}',
    if (set.durationSeconds != null) clockDuration(set.durationSeconds!),
    if (set.distanceMeters != null)
      smartDistance(set.distanceMeters!, zh: false),
    if (pacePerKm(set.durationSeconds, set.distanceMeters) != null)
      pacePerKm(set.durationSeconds, set.distanceMeters)!,
  ];
  return parts.join(' ');
}

class ProgramPage extends StatefulWidget {
  const ProgramPage({super.key, required this.database});
  final ForgeDatabase database;
  @override
  State<ProgramPage> createState() => _ProgramPageState();
}

class _ProgramPageState extends State<ProgramPage> {
  late final ProgramRepository repository;
  List<TrainingProgram>? programs;
  final uuid = const Uuid();
  @override
  void initState() {
    super.initState();
    repository = ProgramRepository(widget.database);
    _reload();
  }

  void _reload() {
    try {
      programs = repository.programs(includeArchived: true);
    } catch (_) {
      programs = null;
    }
  }

  void _run(VoidCallback action) {
    try {
      action();
      setState(_reload);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ForgeStrings.of(context).saveError)),
      );
    }
  }

  Future<void> _create() async {
    final result = await showDialog<(String, ProgramSchedule)>(
      context: context,
      builder: (_) => const _ProgramDialog(),
    );
    if (mounted && result != null) {
      final id = uuid.v4();
      _run(() => repository.createProgram(id, result.$1, result.$2));
      final created = programs?.where((p) => p.id == id).firstOrNull;
      if (created != null) await _open(created, createDay: true);
    }
  }

  Future<void> _action(_ProgramAction action, TrainingProgram program) async {
    final s = ForgeStrings.of(context);
    if (action == _ProgramAction.rename) {
      final result = await showDialog<(String, ProgramSchedule)>(
        context: context,
        builder: (_) => _ProgramDialog(program: program),
      );
      if (mounted && result != null) {
        _run(() => repository.renameProgram(program.id, result.$1));
      }
    } else if (action == _ProgramAction.duplicate) {
      _run(
        () => repository.duplicateProgram(
          program.id,
          uuid.v4(),
          s.copyName(program.name),
        ),
      );
    } else {
      final confirmed = await _confirm(
        context,
        tr(
          context,
          'Delete this program? It will move to Recently deleted. Existing workouts will be retained.',
          '刪除這份課表？可從最近刪除復原，既有訓練紀錄會保留。',
        ),
        tr(context, 'Delete program', '刪除課表'),
      );
      if (mounted && confirmed) {
        _run(() => repository.archiveProgram(program.id));
      }
    }
  }

  Future<void> _open(TrainingProgram program, {bool createDay = false}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProgramDetailPage(
          createDay: createDay,
          database: widget.database,
          programId: program.id,
        ),
      ),
    );
    if (mounted) setState(_reload);
  }

  /// Days/week, exercise count, estimated minutes/session, main muscles.
  String _programSummary(ForgeStrings s, TrainingProgram program) {
    final templates = repository.templates(program.id);
    final slots = repository.slots(program.id);
    final trainingSlots = slots.where((slot) => !slot.isRest).length;
    final daysPerWeek = switch (program.schedule) {
      ProgramSchedule.weekly => trainingSlots,
      ProgramSchedule.rotating =>
        slots.isEmpty
            ? templates.length
            : (trainingSlots * 7 / slots.length).round(),
      ProgramSchedule.flexible => templates.length,
    };
    final muscles = {
      for (final e in ExerciseRepository(widget.database).list())
        e.id: e.muscle,
    };
    var exerciseTotal = 0, setTotal = 0;
    final muscleCounts = <String, int>{};
    for (final template in templates) {
      for (final item in repository.templateExercises(template.id)) {
        exerciseTotal++;
        setTotal += item.targetSets;
        final muscle = muscles[item.exerciseId];
        if (muscle != null && muscle.isNotEmpty) {
          muscleCounts.update(muscle, (n) => n + 1, ifAbsent: () => 1);
        }
      }
    }
    final topMuscles =
        (muscleCounts.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value)))
            .take(3)
            .map((e) => gearLabel(context, e.key))
            .join(' · ');
    final estMinutes = templates.isEmpty
        ? 0
        : (setTotal / templates.length * 2.5 / 5).round() * 5;
    return [
      _scheduleLabel(s, program.schedule),
      if (daysPerWeek > 0) s.daysPerWeek(daysPerWeek),
      s.exerciseCount(exerciseTotal),
      if (estMinutes > 0)
        tr(context, '≈$estMinutes min / session', '每堂約 $estMinutes 分鐘'),
      if (topMuscles.isNotEmpty) topMuscles,
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final labels = SeedLabels(context, widget.database);
    final selected = LocalAccount(widget.database).selected;
    final items = programs;
    if (items == null) return Center(child: Text(s.startupError));
    final active = items.where((p) => !p.archived).toList();
    final deleted = items.where((p) => p.archived).toList();
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: ListView(
          key: const PageStorageKey('programs-list'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          children: [
            LayoutBuilder(
              builder: (context, bounds) {
                final create = FilledButton.icon(
                  onPressed: _create,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(
                    s.addProgram,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
                final presets = OutlinedButton.icon(
                  icon: const Icon(
                    Icons.auto_awesome_motion_outlined,
                    size: 18,
                  ),
                  label: Text(
                    tr(context, 'Presets', '預設課表'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            PresetProgramsPage(database: widget.database),
                      ),
                    );
                    if (mounted) {
                      setState(_reload);
                    }
                  },
                );
                if (bounds.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(14) > 19) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [create, const SizedBox(height: 8), presets],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: create),
                    const SizedBox(width: 10),
                    Expanded(child: presets),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            if (active.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: ForgePanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.noPrograms,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tr(
                          context,
                          'Add a program to build your own, or open Presets for a ready-made plan.',
                          '點「新增課表」自己排，或開「預設課表」用現成的。',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            for (final program in active) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: IconButton(
                  tooltip: tr(context, 'Select program', '使用此課表'),
                  icon: Icon(
                    selected == program.id
                        ? Icons.check_circle
                        : Icons.radio_button_off,
                  ),
                  onPressed: () => _run(
                    () => widget.database.setPreference(
                      'selected_training_program',
                      program.id,
                    ),
                  ),
                ),
                title: Text(labels.program(program)),
                subtitle: Text(
                  _programSummary(s, program),
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                onTap: () => _open(program),
                trailing: PopupMenuButton<_ProgramAction>(
                  tooltip: s.itemActions,
                  onSelected: (action) => _action(action, program),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: _ProgramAction.rename,
                      child: Text(s.rename),
                    ),
                    PopupMenuItem(
                      value: _ProgramAction.duplicate,
                      child: Text(s.duplicate),
                    ),
                    PopupMenuItem(
                      value: _ProgramAction.archive,
                      child: Text(
                        tr(context, 'Delete program', '刪除課表'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
            ],
            if (deleted.isNotEmpty) ...[
              const SizedBox(height: 24),
              ExpansionTile(
                key: PageStorageKey('program-archive'),
                title: Text(
                  '${tr(context, 'Recently deleted', '最近刪除')} (${deleted.length})',
                ),
                children: [
                  for (final program in deleted)
                    ListTile(
                      title: Text(labels.program(program)),
                      trailing: TextButton(
                        onPressed: () =>
                            _run(() => repository.restoreProgram(program.id)),
                        child: Text(tr(context, 'Restore', '復原')),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Future<bool> _confirm(
  BuildContext context,
  String message,
  String accept,
) async {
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
              child: Text(accept),
            ),
          ],
        ),
      ) ??
      false;
}

Future<bool> _confirmDeleteDay(BuildContext context, String name) => _confirm(
  context,
  tr(
    context,
    'Delete $name? Its schedule assignments will be removed. Workout history is kept. You can restore this day later.',
    '刪除 $name？會移除其排程，保留訓練紀錄；之後可復原此訓練日。',
  ),
  tr(context, 'Delete day', '刪除訓練日'),
);

class _ProgramDialog extends StatefulWidget {
  const _ProgramDialog({this.program});
  final TrainingProgram? program;
  @override
  State<_ProgramDialog> createState() => _ProgramDialogState();
}

class _ProgramDialogState extends State<_ProgramDialog> {
  final form = GlobalKey<FormState>();
  late final TextEditingController name;
  late ProgramSchedule schedule;
  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.program?.name);
    schedule = widget.program?.schedule ?? ProgramSchedule.weekly;
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    return AlertDialog(
      title: Text(widget.program == null ? s.addProgram : s.rename),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(labelText: s.programName),
                validator: (value) => value == null || value.trim().isEmpty
                    ? s.requiredField
                    : null,
              ),
              if (widget.program == null) const SizedBox(height: 12),
              if (widget.program == null)
                DropdownButtonFormField<ProgramSchedule>(
                  initialValue: schedule,
                  decoration: InputDecoration(labelText: s.scheduleType),
                  items: [
                    for (final value in ProgramSchedule.values)
                      DropdownMenuItem(
                        value: value,
                        child: Text(_scheduleLabel(s, value)),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => schedule = value);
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
            if (form.currentState!.validate()) {
              Navigator.pop(context, (name.text, schedule));
            }
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}

class _SlotChoice {
  const _SlotChoice({this.templateId, this.clear = false});
  final String? templateId;
  final bool clear;
}

class ProgramDetailPage extends StatefulWidget {
  final bool createDay;
  const ProgramDetailPage({
    super.key,
    this.createDay = false,
    required this.database,
    required this.programId,
  });
  final ForgeDatabase database;
  final String programId;
  @override
  State<ProgramDetailPage> createState() => ProgramDetailPageState();
}

class ProgramDetailPageState extends State<ProgramDetailPage> {
  late final labels = SeedLabels(context, widget.database);
  late final ProgramRepository repository;
  final uuid = const Uuid();
  @override
  void initState() {
    super.initState();
    repository = ProgramRepository(widget.database);
    if (widget.createDay) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _addTemplate();
        }
      });
    }
  }

  void _run(VoidCallback action) {
    try {
      action();
      setState(() {});
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ForgeStrings.of(context).saveError)),
      );
    }
  }

  Future<void> _addTemplate() async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _TemplateDialog(),
    );
    if (mounted && result != null) {
      final id = uuid.v4();
      _run(
        () => repository.createTemplate(
          id,
          widget.programId,
          result.$1,
          note: result.$2,
        ),
      );

      final created = repository
          .templates(widget.programId)
          .where((t) => t.id == id)
          .firstOrNull;
      if (created != null) await _openTemplate(created, pick: true);
    }
  }

  Future<void> _openTemplate(
    WorkoutTemplate template, {
    bool pick = false,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ForgeDayEditor(
          pick: pick,
          database: widget.database,
          templateId: template.id,
          programId: widget.programId,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _templateAction(
    _OrderAction action,
    WorkoutTemplate template,
    List<WorkoutTemplate> visible,
    List<WorkoutTemplate> all,
  ) async {
    if (action == _OrderAction.remove) {
      if (await _confirmDeleteDay(context, template.name) && mounted) {
        _run(() => repository.archiveTemplate(widget.programId, template.id));
      }
      return;
    }
    if (action == _OrderAction.duplicate) {
      _run(
        () => repository.duplicateTemplate(
          widget.programId,
          template.id,
          uuid.v4(),
          ForgeStrings.of(context).copyName(template.name),
        ),
      );
      return;
    }
    final current = visible.indexWhere((t) => t.id == template.id);
    final next = current + (action == _OrderAction.up ? -1 : 1);
    if (current < 0 || next < 0 || next >= visible.length) return;
    final destination = all.indexWhere((t) => t.id == visible[next].id);
    if (destination >= 0) {
      _run(
        () =>
            repository.moveTemplate(widget.programId, template.id, destination),
      );
    }
  }

  Future<_SlotChoice?> _chooseSlot(
    List<WorkoutTemplate> templates, {
    required bool canClear,
  }) {
    final s = ForgeStrings.of(context);
    return showDialog<_SlotChoice>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(s.schedule),
        children: [
          if (canClear)
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              onPressed: () =>
                  Navigator.pop(context, const _SlotChoice(clear: true)),
              child: Text(s.notScheduled),
            ),
          SimpleDialogOption(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            onPressed: () => Navigator.pop(context, const _SlotChoice()),
            child: Text(s.restDay),
          ),
          for (final template in templates)
            SimpleDialogOption(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              onPressed: () =>
                  Navigator.pop(context, _SlotChoice(templateId: template.id)),
              child: Text(labels.day(template)),
            ),
        ],
      ),
    );
  }

  Future<void> _setWeekday(int weekday, List<WorkoutTemplate> templates) async {
    final choice = await _chooseSlot(templates, canClear: true);
    if (!mounted || choice == null) return;
    _run(() {
      if (choice.clear) {
        repository.clearWeekly(widget.programId, weekday);
      } else {
        repository.setWeekly(
          uuid.v4(),
          widget.programId,
          weekday,
          choice.templateId,
        );
      }
    });
  }

  Future<void> _addRotation(List<WorkoutTemplate> templates) async {
    final choice = await _chooseSlot(templates, canClear: false);
    if (mounted && choice != null) {
      _run(
        () => repository.appendRotation(
          uuid.v4(),
          widget.programId,
          choice.templateId,
        ),
      );
    }
  }

  Future<void> _rotationAction(
    _OrderAction action,
    ScheduleSlot slot,
    int index,
  ) async {
    if (action == _OrderAction.remove) {
      if (!await _confirm(
            context,
            ForgeStrings.of(context).removeRotationPrompt,
            ForgeStrings.of(context).remove,
          ) ||
          !mounted) {
        return;
      }
      _run(() => repository.removeRotation(widget.programId, slot.id));
    } else {
      _run(
        () => repository.moveRotation(
          widget.programId,
          slot.id,
          index + (action == _OrderAction.up ? -1 : 1),
        ),
      );
    }
  }

  String _slotName(
    ForgeStrings s,
    ScheduleSlot? slot,
    List<WorkoutTemplate> templates,
  ) {
    if (slot == null) return s.notScheduled;
    if (slot.isRest) return s.restDay;
    final matching = templates
        .where((t) => t.id == slot.templateId)
        .firstOrNull;
    return matching != null ? labels.day(matching) : s.templateUnavailable;
  }

  Widget _templateCard(
    ForgeStrings s,
    WorkoutTemplate template,
    int index,
    List<WorkoutTemplate> visible,
    List<WorkoutTemplate> all, {
    String? highlightLabel,
  }) {
    final isToday = highlightLabel != null;
    final items = repository.templateExercises(template.id);
    final workingSets = items.fold<int>(0, (n, e) => n + e.targetSets);
    final muscles = {
      for (final e in ExerciseRepository(widget.database).list())
        e.id: e.muscle,
    };
    final muscleCounts = <String, int>{};
    for (final item in items) {
      final muscle = muscles[item.exerciseId];
      if (muscle != null && muscle.isNotEmpty) {
        muscleCounts.update(muscle, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final topMuscles =
        (muscleCounts.entries.toList()
              ..sort((a, b) => b.value.compareTo(a.value)))
            .take(3)
            .map((e) => gearLabel(context, e.key))
            .join(' · ');
    final estMinutes = (workingSets * 2.5 / 5).round() * 5;
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: isToday
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.primary, width: 1.6),
            )
          : null,
      child: ListTile(
        leading: Icon(
          isToday ? Icons.today_outlined : Icons.edit_outlined,
          color: isToday ? colors.primary : null,
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                labels.day(template),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (highlightLabel != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  highlightLabel,
                  style: TextStyle(
                    color: colors.onPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
        subtitle: Text(
          [
            s.exerciseCount(items.length),
            s.workingSetCount(workingSets),
            if (estMinutes > 0)
              tr(context, '≈$estMinutes min', '約 $estMinutes 分鐘'),
            if (topMuscles.isNotEmpty) topMuscles,
          ].join(' · '),
          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        ),
        onTap: () => _openTemplate(template),
        trailing: _orderMenu(
          s,
          canUp: index > 0,
          canDown: index < visible.length - 1,
          allowDuplicate: true,
          removeLabel: tr(context, 'Delete day', '刪除訓練日'),
          onSelected: (action) =>
              _templateAction(action, template, visible, all),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final program = repository
        .programs()
        .where((p) => p.id == widget.programId)
        .firstOrNull;
    if (program == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.programs)),
        body: Center(child: Text(s.startupError)),
      );
    }
    final templates = repository.templates(program.id);
    final allTemplates = repository.templates(
      program.id,
      includeArchived: true,
    );
    final slots = repository.slots(program.id);
    // Which training day is "today" (weekly) or up next (rotating), so its
    // card can be highlighted instead of making beginners work it out.
    final todayTemplateId = switch (program.schedule) {
      ProgramSchedule.weekly =>
        slots
            .where((x) => x.weekday == DateTime.now().weekday)
            .firstOrNull
            ?.templateId,
      ProgramSchedule.rotating =>
        program.cyclePosition >= 0 && program.cyclePosition < slots.length
            ? slots[program.cyclePosition].templateId
            : null,
      ProgramSchedule.flexible => null,
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(labels.program(program)),
        actions: [
          IconButton(
            tooltip: tr(context, 'Delete program', '刪除課表'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (!await _confirm(
                    context,
                    tr(
                      context,
                      'Delete this program? Its workouts are kept and it can be restored.',
                      '刪除這份課表？訓練紀錄會保留，且可復原。',
                    ),
                    tr(context, 'Delete program', '刪除課表'),
                  ) ||
                  !mounted) {
                return;
              }
              try {
                repository.archiveProgram(program.id);
                if (context.mounted) {
                  Navigator.pop(context);
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(s.saveError)));
                }
              }
            },
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ListView(
            key: PageStorageKey('program-days-${program.id}'),
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                tr(context, 'Training days', '訓練日'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                tr(
                  context,
                  'Tap a day to edit exercises, sets and reps.',
                  '點選訓練日，調整動作、組數和次數。',
                ),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              if (templates.isEmpty) Text(s.noTemplates),
              for (final (index, template) in templates.indexed)
                _templateCard(
                  s,
                  template,
                  index,
                  templates,
                  allTemplates,
                  highlightLabel: template.id == todayTemplateId
                      ? (program.schedule == ProgramSchedule.rotating
                            ? tr(context, 'Up next', '下一個')
                            : tr(context, 'Today', '今天'))
                      : null,
                ),
              OutlinedButton.icon(
                onPressed: _addTemplate,
                icon: const Icon(Icons.add),
                label: Text(tr(context, 'Add training day', '新增訓練日')),
              ),

              const SizedBox(height: 16),
              if (program.schedule != ProgramSchedule.flexible)
                ExpansionTile(
                  key: PageStorageKey('schedule-${program.id}'),
                  initiallyExpanded: true,
                  tilePadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: Text(s.schedule),
                  subtitle: Text(_scheduleLabel(s, program.schedule)),
                  children: [
                    if (program.schedule == ProgramSchedule.weekly) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          tr(
                            context,
                            'Tap a day to move a workout or set a rest day.',
                            '點選日期可移動訓練日或設為休息日。',
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      LayoutBuilder(
                        builder: (context, bounds) => bounds.maxWidth < 7 * 44
                            ? const SizedBox.shrink()
                            : Row(
                                children: [
                                  for (var day = 1; day <= 7; day++)
                                    Expanded(
                                      child: Builder(
                                        builder: (ctx) {
                                          final slot = slots
                                              .where((x) => x.weekday == day)
                                              .firstOrNull;
                                          final isToday =
                                              DateTime.now().weekday == day;
                                          final colors = Theme.of(ctx)
                                              .colorScheme;
                                          return Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 2,
                                            ),
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              onTap: () =>
                                                  _setWeekday(day, templates),
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 8,
                                                    ),
                                                decoration: BoxDecoration(
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                  color: slot == null
                                                      ? colors
                                                            .surfaceContainerHigh
                                                      : slot.isRest
                                                      ? colors.surface
                                                      : colors.primary
                                                            .withValues(
                                                              alpha: .16,
                                                            ),
                                                  border: Border.all(
                                                    color: isToday
                                                        ? colors.primary
                                                        : colors.outlineVariant,
                                                    width: isToday ? 2 : 1,
                                                  ),
                                                ),
                                                child: Column(
                                                  children: [
                                                    Text(
                                                      MaterialLocalizations.of(
                                                        ctx,
                                                      ).narrowWeekdays[day % 7],
                                                      style: Theme.of(ctx)
                                                          .textTheme
                                                          .labelLarge,
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Icon(
                                                      slot == null
                                                          ? Icons.remove
                                                          : slot.isRest
                                                          ? Icons
                                                                .bedtime_outlined
                                                          : Icons
                                                                .fitness_center,
                                                      size: 16,
                                                      color:
                                                          slot != null &&
                                                              !slot.isRest
                                                          ? colors.primary
                                                          : colors
                                                                .onSurfaceVariant,
                                                    ),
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
                      ),
                      for (var day = 1; day <= 7; day++)
                        ListTile(
                          selected: DateTime.now().weekday == day,
                          title: Text(
                            DateTime.now().weekday == day
                                ? '${s.weekdayName(day)} · ${tr(context, 'Today', '今天')}'
                                : s.weekdayName(day),
                            style: DateTime.now().weekday == day
                                ? const TextStyle(fontWeight: FontWeight.w700)
                                : null,
                          ),
                          subtitle: Text(
                            _slotName(
                              s,
                              slots
                                  .where((slot) => slot.weekday == day)
                                  .firstOrNull,
                              templates,
                            ),
                          ),
                          trailing: const Icon(Icons.edit_outlined),
                          onTap: () => _setWeekday(day, templates),
                        ),
                    ],
                    if (program.schedule == ProgramSchedule.rotating) ...[
                      if (slots.isEmpty) Text(s.notScheduled),
                      for (final (index, slot) in slots.indexed)
                        ListTile(
                          title: Text(_slotName(s, slot, templates)),
                          subtitle: index == program.cyclePosition
                              ? Text(s.currentRotationDay)
                              : null,
                          trailing: _orderMenu(
                            s,
                            canUp: index > 0,
                            canDown: index < slots.length - 1,
                            onSelected: (action) =>
                                _rotationAction(action, slot, index),
                          ),
                        ),
                      Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: () => _addRotation(templates),
                            child: Text(s.addRotationDay),
                          ),
                          if (slots.isNotEmpty)
                            TextButton(
                              onPressed: () => _run(
                                () => repository.advanceRotation(program.id),
                              ),
                              child: Text(s.advanceRotation),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              if (program.schedule == ProgramSchedule.flexible)
                Text(s.flexibleHelp),
              if (allTemplates.any((t) => t.archived)) ...[
                const SizedBox(height: 16),
                ExpansionTile(
                  key: PageStorageKey('days-archive-${program.id}'),
                  title: Text(tr(context, 'Recently deleted days', '最近刪除的訓練日')),
                  children: [
                    for (final template in allTemplates.where(
                      (t) => t.archived,
                    ))
                      ListTile(
                        title: Text(labels.day(template)),
                        subtitle: Text(
                          tr(
                            context,
                            'Restore as an unscheduled day',
                            '復原後需重新設定排程',
                          ),
                        ),
                        trailing: TextButton(
                          onPressed: () => _run(
                            () => repository.restoreTemplate(
                              program.id,
                              template.id,
                            ),
                          ),
                          child: Text(tr(context, 'Restore', '復原')),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

Widget _orderMenu(
  ForgeStrings s, {
  required bool canUp,
  required bool canDown,
  required ValueChanged<_OrderAction> onSelected,
  bool allowRemove = true,
  bool allowEdit = false,
  bool allowDuplicate = false,
  String? duplicateLabel,
  String? removeLabel,
}) => PopupMenuButton<_OrderAction>(
  tooltip: s.itemActions,
  onSelected: onSelected,
  itemBuilder: (context) => [
    if (allowEdit)
      PopupMenuItem(value: _OrderAction.edit, child: Text(s.editTargets)),
    if (allowDuplicate)
      PopupMenuItem(
        value: _OrderAction.duplicate,
        child: Text(duplicateLabel ?? s.duplicate),
      ),
    PopupMenuItem(
      value: _OrderAction.up,
      enabled: canUp,
      child: Text(s.moveUp),
    ),
    PopupMenuItem(
      value: _OrderAction.down,
      enabled: canDown,
      child: Text(s.moveDown),
    ),
    if (allowRemove)
      PopupMenuItem(
        value: _OrderAction.remove,
        child: Text(
          removeLabel ?? s.remove,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
  ],
);

class _TemplateDialog extends StatefulWidget {
  const _TemplateDialog({this.template});
  final WorkoutTemplate? template;
  @override
  State<_TemplateDialog> createState() => _TemplateDialogState();
}

class _TemplateDialogState extends State<_TemplateDialog> {
  final form = GlobalKey<FormState>();
  late final TextEditingController name, note;
  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.template?.name);
    note = TextEditingController(text: widget.template?.note);
  }

  @override
  void dispose() {
    name.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    return AlertDialog(
      title: Text(widget.template == null ? s.addTemplate : s.editTemplate),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                autofocus: true,
                decoration: InputDecoration(labelText: s.templateName),
                validator: (value) => value == null || value.trim().isEmpty
                    ? s.requiredField
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: note,
                decoration: InputDecoration(labelText: s.templateNote),
                maxLines: null,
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
            if (form.currentState!.validate()) {
              Navigator.pop(context, (name.text, note.text));
            }
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}

class ForgeDayEditor extends StatefulWidget {
  final bool pick;
  const ForgeDayEditor({
    this.pick = false,
    super.key,
    required this.database,
    required this.programId,
    required this.templateId,
  });
  final ForgeDatabase database;
  final String programId;
  final String templateId;
  @override
  State<ForgeDayEditor> createState() => _ForgeDayEditorState();
}

class _ForgeDayEditorState extends State<ForgeDayEditor> {
  late final labels = SeedLabels(context, widget.database);
  late final ProgramRepository repository;
  final uuid = const Uuid();

  /// Last-session sets per exercise for the progression suggestion;
  /// finished history does not change while editing a template.
  final _historyCache = <String, ExerciseHistory>{};
  @override
  void initState() {
    super.initState();
    repository = ProgramRepository(widget.database);
    if (widget.pick) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _add();
        }
      });
    }
  }

  void _run(VoidCallback action) {
    try {
      action();
      setState(() {});
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ForgeStrings.of(context).saveError)),
      );
    }
  }

  Future<void> _edit(WorkoutTemplate template) async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _TemplateDialog(template: template),
    );
    if (mounted && result != null) {
      _run(() => repository.editTemplate(template.id, result.$1, result.$2));
    }
  }

  Future<void> _add() async {
    try {
      final exercises = ExerciseRepository(widget.database).list();
      final workouts = WorkoutRepository(widget.database);
      final recent = workouts.recentExerciseIds();
      final byId = {for (final e in exercises) e.id: e};
      final previous = <String, String>{};
      for (final id in recent) {
        final exercise = byId[id];
        if (exercise == null) continue;
        final set = workouts.previousComparable(id, exercise.measurement, 0);
        if (set != null && _previousLabel(set).isNotEmpty) {
          previous[id] = _previousLabel(set);
        }
      }
      final result = await pickExercises(
        context,
        exercises: exercises,
        destination: labels.day(
          repository
              .templates(widget.programId)
              .firstWhere((d) => d.id == widget.templateId),
        ),
        recent: recent,
        previous: previous,
      );
      if (!mounted || result == null || result.isEmpty) return;
      _run(() => repository.addExercisesBatch(widget.templateId, result));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ForgeStrings.of(context).saveError)),
        );
      }
    }
  }

  Future<void> _action(
    _OrderAction action,
    TemplateExercise item,
    int index,
  ) async {
    if (action == _OrderAction.edit) {
      final result = await showDialog<(String, int, int?, int?)>(
        context: context,
        builder: (_) => TrainingTargetsDialog(existing: item),
      );
      if (mounted && result != null) {
        _run(
          () => repository.updateTargets(
            widget.templateId,
            item.id,
            result.$2,
            result.$3,
            result.$4,
          ),
        );
      }
    } else if (action == _OrderAction.duplicate) {
      _run(
        () => repository.duplicateTemplateExercise(
          widget.templateId,
          item.id,
          uuid.v4(),
        ),
      );
    } else if (action == _OrderAction.remove) {
      try {
        repository.removeTemplateExercise(widget.templateId, item.id);
        setState(() {});
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              persist: false,
              duration: const Duration(seconds: 4),
              content: Row(
                children: [
                  const Icon(Icons.delete_outline, color: Color(0xffa3e635)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(tr(context, 'Exercise removed', '已移除動作')),
                  ),
                ],
              ),
              action: SnackBarAction(
                label: tr(context, 'Undo', '復原'),
                onPressed: () {
                  if (!mounted) {
                    return;
                  }
                  _run(
                    () => repository.restoreExercise(
                      widget.templateId,
                      item,
                      index,
                    ),
                  );
                },
              ),
            ),
          );
      } catch (_) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ForgeStrings.of(context).saveError)),
        );
      }
    } else {
      _run(
        () => repository.moveTemplateExercise(
          widget.templateId,
          item.id,
          index + (action == _OrderAction.up ? -1 : 1),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final template = repository
        .templates(widget.programId)
        .where((t) => t.id == widget.templateId)
        .firstOrNull;
    if (template == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.templates)),
        body: Center(child: Text(s.templateUnavailable)),
      );
    }
    final items = repository.templateExercises(template.id);

    final exerciseById = {
      for (final e in ExerciseRepository(widget.database).list()) e.id: e,
    };
    final gear = {for (final e in exerciseById.values) e.id: e.equipment};
    return Scaffold(
      appBar: AppBar(
        title: Text(labels.day(template)),
        actions: [
          IconButton(
            tooltip: s.editTemplate,
            onPressed: () => _edit(template),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: tr(context, 'Delete day', '刪除訓練日'),
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              if (!await _confirmDeleteDay(context, template.name) ||
                  !mounted) {
                return;
              }
              try {
                repository.archiveTemplate(widget.programId, template.id);
                if (context.mounted) {
                  Navigator.pop(context);
                }
              } catch (_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(s.saveError)));
                }
              }
            },
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add),
            label: Text(tr(context, 'Add exercises', '新增動作')),
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            buildDefaultDragHandles: false,
            itemCount: items.length,
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (items.isNotEmpty)
                  Text(
                    tr(
                      context,
                      'Drag to reorder · Tap a name to edit targets',
                      '拖曳調整順序，點動作名稱修改目標',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                if (template.note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(template.note),
                  ),
                Text(
                  '${s.exerciseCount(items.length)} · ${s.workingSetCount(items.fold<int>(0, (n, e) => n + e.targetSets))}'
                  '${items.isEmpty ? '' : ' · ${tr(context, 'about ${(items.fold<int>(0, (n, e) => n + e.targetSets) * 2.5).round()} min', '約 ${(items.fold<int>(0, (n, e) => n + e.targetSets) * 2.5).round()} 分鐘')}'}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (items.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        tr(context, 'All exercises:', '全部動作：'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      ActionChip(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 11,
                        ),
                        label: Text(tr(context, '−1 set', '每項 −1 組')),
                        onPressed: () => _run(
                          () => repository.adjustAllTargetSets(template.id, -1),
                        ),
                      ),
                      ActionChip(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 11,
                        ),
                        label: Text(tr(context, '+1 set', '每項 +1 組')),
                        onPressed: () => _run(
                          () => repository.adjustAllTargetSets(template.id, 1),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                if (items.isEmpty)
                  ForgePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr(context, 'Build your workout', '建立訓練內容'),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          tr(
                            context,
                            'Search and select several exercises at once.',
                            '搜尋動作並一次新增多個。',
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            itemBuilder: (ctx, index) {
              final item = items[index];
              final measurement = exerciseById[item.exerciseId]?.measurement;
              final previousSet = measurement == null
                  ? null
                  : WorkoutRepository(widget.database)
                        .previousComparable(item.exerciseId, measurement, 0);
              final suggestion =
                  measurement == ExerciseMeasurement.loadReps ||
                      measurement == ExerciseMeasurement.bodyweight
                  ? suggestNext(
                      lastSets: _historyCache
                          .putIfAbsent(
                            item.exerciseId,
                            () => exerciseHistory(
                              WorkoutRepository(widget.database),
                              item.exerciseId,
                            ),
                          )
                          .lastSets,
                      targetRepsMin: item.targetRepsMin,
                      targetRepsMax: item.targetRepsMax,
                    )
                  : null;
              return Dismissible(
                key: ValueKey(item.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20, bottom: 8),
                  child: Icon(
                    Icons.delete_outline,
                    color: Theme.of(ctx).colorScheme.error,
                  ),
                ),
                confirmDismiss: (_) async {
                  await _action(_OrderAction.remove, item, index);
                  return false;
                },
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ForgePanel(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            ReorderableDragStartListener(
                              index: index,
                              child: const Padding(
                                padding: EdgeInsets.all(10),
                                child: Icon(Icons.drag_handle),
                              ),
                            ),

                            EquipmentIcon(
                              gear[item.exerciseId] ?? 'Other',
                              exerciseId: item.exerciseId,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: InkWell(
                                onTap: () =>
                                    _action(_OrderAction.edit, item, index),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    item.archived
                                        ? '${movementLabel(context, item.exerciseId, item.name)} · ${s.archivedExercise}'
                                        : movementLabel(
                                            context,
                                            item.exerciseId,
                                            item.name,
                                          ),
                                    style: Theme.of(ctx).textTheme.titleMedium,
                                  ),
                                ),
                              ),
                            ),
                            _orderMenu(
                              s,
                              canUp: index > 0,
                              canDown: index < items.length - 1,
                              allowEdit: true,
                              allowDuplicate: true,
                              duplicateLabel: tr(
                                ctx,
                                'Duplicate exercise',
                                '複製動作',
                              ),
                              onSelected: (a) => _action(a, item, index),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                tr(ctx, 'Sets', '組數'),
                                style: Theme.of(ctx).textTheme.bodySmall,
                              ),
                              IconButton(
                                tooltip: tr(ctx, 'Fewer sets', '減少組數'),
                                onPressed: item.targetSets <= 1
                                    ? null
                                    : () => _run(
                                        () => repository.updateTargetSets(
                                          template.id,
                                          item.id,
                                          item.targetSets - 1,
                                        ),
                                      ),
                                icon: const Icon(Icons.remove_circle_outline),
                              ),
                              SizedBox(
                                width: 28,
                                child: Text(
                                  '${item.targetSets}',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(ctx).textTheme.titleMedium
                                      ?.copyWith(
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                              ),
                              IconButton(
                                tooltip: tr(ctx, 'More sets', '增加組數'),
                                onPressed: item.targetSets >= 20
                                    ? null
                                    : () => _run(
                                        () => repository.updateTargetSets(
                                          template.id,
                                          item.id,
                                          item.targetSets + 1,
                                        ),
                                      ),
                                icon: const Icon(Icons.add_circle_outline),
                              ),
                              ActionChip(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 11,
                                ),
                                label: Text(
                                  item.repsLabel == '—'
                                      ? '${item.targetSets} × ${tr(ctx, 'reps', '次數')}'
                                      : '${item.targetSets} × ${item.repsLabel}',
                                ),
                                onPressed: () =>
                                    _action(_OrderAction.edit, item, index),
                              ),
                            ],
                          ),
                        ),
                        if (previousSet != null &&
                            _previousLabel(previousSet).isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
                            child: Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '${tr(ctx, 'Previous', '上次')}: ${_previousLabel(previousSet)}',
                                  style: Theme.of(ctx).textTheme.bodySmall
                                      ?.copyWith(
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                ),
                                if (suggestion != null) ...[
                                  Text(
                                    '${tr(ctx, 'Suggested', '建議')} '
                                    '${suggestion.loadKg == null ? '' : '${_previousLabel(WorkoutSet(id: '', loadKg: suggestion.loadKg))} '}× ${suggestion.repetitions}',
                                    style: Theme.of(ctx).textTheme.bodySmall
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: Theme.of(ctx)
                                              .colorScheme
                                              .primary,
                                          fontFeatures: const [
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                  ),
                                  // Templates store sets/reps only, so
                                  // applying sets the rep target; the
                                  // suggested load shows in the workout.
                                  TextButton(
                                    onPressed:
                                        item.targetRepsMin ==
                                                suggestion.repetitions &&
                                            item.targetRepsMax ==
                                                suggestion.repetitions
                                        ? null
                                        : () => _run(
                                            () => repository.updateTargets(
                                              template.id,
                                              item.id,
                                              item.targetSets,
                                              suggestion.repetitions,
                                              suggestion.repetitions,
                                            ),
                                          ),
                                    child: Text(
                                      tr(ctx, 'Apply suggested reps', '套用建議次數'),
                                    ),
                                  ),
                                ] else if (previousSet.repetitions != null &&
                                    previousSet.repetitions! > 0)
                                  TextButton(
                                    onPressed: () => _run(
                                      () => repository.updateTargets(
                                        template.id,
                                        item.id,
                                        item.targetSets,
                                        previousSet.repetitions,
                                        previousSet.repetitions,
                                      ),
                                    ),
                                    child: Text(
                                      tr(ctx, 'Use reps as target', '以次數為目標'),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
            onReorderItem: (oldIndex, newIndex) {
              if (newIndex != oldIndex) {
                _run(
                  () => repository.moveTemplateExercise(
                    template.id,
                    items[oldIndex].id,
                    newIndex,
                  ),
                );
              }
            },
          ),
        ),
      ),
    );
  }
}

class TrainingTargetsDialog extends StatefulWidget {
  const TrainingTargetsDialog({super.key, required this.existing});
  final TemplateExercise existing;
  @override
  State<TrainingTargetsDialog> createState() => TrainingTargetsDialogState();
}

class TrainingTargetsDialogState extends State<TrainingTargetsDialog> {
  final form = GlobalKey<FormState>();
  late final TextEditingController count, repsMin, repsMax;
  String? exerciseId;
  @override
  void initState() {
    super.initState();
    count = TextEditingController(
      text: (widget.existing.targetSets).toString(),
    );
    repsMin = TextEditingController(
      text: widget.existing.targetRepsMin?.toString() ?? '',
    );
    repsMax = TextEditingController(
      text: widget.existing.targetRepsMax?.toString() ?? '',
    );
    exerciseId = widget.existing.exerciseId;
  }

  @override
  void dispose() {
    count.dispose();
    repsMin.dispose();
    repsMax.dispose();
    super.dispose();
  }

  String? _rangeError(BuildContext context) {
    if (repsMin.text.trim().isEmpty && repsMax.text.trim().isEmpty) return null;
    final min = int.tryParse(repsMin.text.trim()),
        max = int.tryParse(repsMax.text.trim());
    return min == null || max == null || min < 1 || max < min || max > 999
        ? tr(context, 'Enter an ordered range (1–999)', '請輸入 1–999 的有效範圍')
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    return AlertDialog(
      title: Text(s.editTargets),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.existing.name),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: count,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(labelText: s.targetSets),
                      validator: (value) {
                        final n = int.tryParse(value?.trim() ?? '');
                        return n == null || n < 1 || n > 20
                            ? s.invalidTargetSets
                            : null;
                      },
                    ),
                  ),
                  for (final step in const [-1, 1])
                    IconButton(
                      tooltip: step < 0
                          ? tr(context, 'Fewer sets', '減少組數')
                          : tr(context, 'More sets', '增加組數'),
                      icon: Icon(step < 0 ? Icons.remove : Icons.add),
                      onPressed: () {
                        final current = int.tryParse(count.text.trim()) ?? 3;
                        count.text = '${(current + step).clamp(1, 20)}';
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  tr(context, 'Target reps', '目標次數'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final reps in const [5, 8, 10, 12, 15])
                      ChoiceChip(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 11,
                        ),
                        label: Text('$reps'),
                        selected:
                            int.tryParse(repsMin.text.trim()) == reps &&
                            int.tryParse(repsMax.text.trim()) == reps,
                        onSelected: (_) => setState(() {
                          repsMin.text = '$reps';
                          repsMax.text = '$reps';
                        }),
                      ),
                    for (final range in const [(6, 8), (8, 12), (12, 15)])
                      ChoiceChip(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 11,
                        ),
                        label: Text('${range.$1}–${range.$2}'),
                        selected:
                            int.tryParse(repsMin.text.trim()) == range.$1 &&
                            int.tryParse(repsMax.text.trim()) == range.$2,
                        onSelected: (_) => setState(() {
                          repsMin.text = '${range.$1}';
                          repsMax.text = '${range.$2}';
                        }),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: repsMin,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: tr(context, 'Minimum reps (optional)', '最低次數（選填）'),
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) => _rangeError(context),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: repsMax,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: tr(context, 'Maximum reps (optional)', '最高次數（選填）'),
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) => _rangeError(context),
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
            if (form.currentState!.validate() && exerciseId != null) {
              Navigator.pop(context, (
                exerciseId!,
                int.parse(count.text.trim()),
                int.tryParse(repsMin.text.trim()),
                int.tryParse(repsMax.text.trim()),
              ));
            }
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}
