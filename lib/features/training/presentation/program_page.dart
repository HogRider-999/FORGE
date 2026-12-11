import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/empty_state.dart';
import '../../../core/forge_components.dart';
import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';
import 'preset_programs_page.dart';
import 'workout_page.dart';

enum _ProgramAction { rename, duplicate, archive }

enum _OrderAction { up, down, remove, edit }

String _scheduleLabel(ForgeStrings s, ProgramSchedule value) => switch (value) {
  ProgramSchedule.weekly => s.weekly,
  ProgramSchedule.rotating => s.rotating,
  ProgramSchedule.flexible => s.flexible,
};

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
      programs = repository.programs();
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
      _run(() => repository.createProgram(uuid.v4(), result.$1, result.$2));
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
        s.archiveProgramPrompt,
        s.archive,
      );
      if (mounted && confirmed) {
        _run(() => repository.archiveProgram(program.id));
      }
    }
  }

  Future<void> _openPresets() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PresetProgramsPage(database: widget.database),
      ),
    );
    if (mounted) setState(_reload);
  }

  Future<void> _open(TrainingProgram program) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ProgramDetailPage(
          database: widget.database,
          programId: program.id,
        ),
      ),
    );
    if (mounted) setState(_reload);
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    final items = programs;
    if (items == null) return Center(child: Text(s.startupError));
    if (items.isEmpty) {
      return EmptyState(
        message: s.noPrograms,
        action: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(onPressed: _create, child: Text(s.addProgram)),
            OutlinedButton.icon(
              onPressed: _openPresets,
              icon: const Icon(Icons.auto_awesome_mosaic_outlined),
              label: Text(tr(context, 'Presets', '預設課表')),
            ),
          ],
        ),
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _openPresets,
                      icon: const Icon(Icons.auto_awesome_mosaic_outlined),
                      label: Text(tr(context, 'Presets', '預設課表')),
                    ),
                    FilledButton(
                      onPressed: _create,
                      child: Text(s.addProgram),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final program = items[index];
                  return ListTile(
                    title: Text(program.name),
                    subtitle: Text(_scheduleLabel(s, program.schedule)),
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
                          child: Text(s.archive),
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
              if (widget.program == null)
                DropdownButtonFormField<ProgramSchedule>(
                  initialValue: schedule,
                  isExpanded: true,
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

class _ProgramDetailPage extends StatefulWidget {
  const _ProgramDetailPage({required this.database, required this.programId});
  final ForgeDatabase database;
  final String programId;
  @override
  State<_ProgramDetailPage> createState() => _ProgramDetailPageState();
}

class _ProgramDetailPageState extends State<_ProgramDetailPage> {
  late final ProgramRepository repository;
  final uuid = const Uuid();
  @override
  void initState() {
    super.initState();
    repository = ProgramRepository(widget.database);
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
      _run(
        () => repository.createTemplate(
          uuid.v4(),
          widget.programId,
          result.$1,
          note: result.$2,
        ),
      );
    }
  }

  Future<void> _openTemplate(WorkoutTemplate template) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _TemplateDetailPage(
          database: widget.database,
          templateId: template.id,
          programId: widget.programId,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _start(WorkoutTemplate template) async {
    final s = ForgeStrings.of(context);
    if (WorkoutRepository(widget.database).active() != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.activeWorkoutExists)));
      return;
    }
    if (repository
        .templateExercises(template.id)
        .any((item) => item.archived)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(s.archivedExerciseInTemplate)));
      return;
    }
    try {
      repository.startTemplate(uuid.v4(), template.id, DateTime.now());
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: WorkoutPage(database: widget.database),
          ),
        ),
      );
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.saveError)));
      }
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
              onPressed: () =>
                  Navigator.pop(context, const _SlotChoice(clear: true)),
              child: Text(s.notScheduled),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, const _SlotChoice()),
            child: Text(s.restDay),
          ),
          for (final template in templates)
            SimpleDialogOption(
              onPressed: () =>
                  Navigator.pop(context, _SlotChoice(templateId: template.id)),
              child: Text(template.name),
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
    return matching?.name ?? s.templateUnavailable;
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
    final scheduled = repository.scheduledSlot(program, DateTime.now());
    final scheduledTemplate = scheduled?.templateId == null
        ? null
        : templates
              .where((template) => template.id == scheduled!.templateId)
              .firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(program.name)),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                _scheduleLabel(s, program.schedule),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (program.schedule != ProgramSchedule.flexible) ...[
                const SizedBox(height: 12),
                Text(s.today, style: Theme.of(context).textTheme.titleMedium),
                Text(_slotName(s, scheduled, templates)),
                if (scheduledTemplate != null)
                  OutlinedButton(
                    onPressed: () => _start(scheduledTemplate),
                    child: Text(s.startScheduled),
                  ),
              ],
              const SizedBox(height: 12),
              Text(s.schedule, style: Theme.of(context).textTheme.titleLarge),
              if (program.schedule == ProgramSchedule.weekly)
                for (var day = 1; day <= 7; day++)
                  ListTile(
                    title: Text(s.weekdayName(day)),
                    subtitle: Text(
                      _slotName(
                        s,
                        slots.where((slot) => slot.weekday == day).firstOrNull,
                        templates,
                      ),
                    ),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: () => _setWeekday(day, templates),
                  ),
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
                        onPressed: () =>
                            _run(() => repository.advanceRotation(program.id)),
                        child: Text(s.advanceRotation),
                      ),
                  ],
                ),
              ],
              if (program.schedule == ProgramSchedule.flexible)
                Text(s.flexibleHelp),
              const SizedBox(height: 24),
              Text(s.templates, style: Theme.of(context).textTheme.titleLarge),
              if (templates.isEmpty) Text(s.noTemplates),
              for (final (index, template) in allTemplates.indexed)
                if (!template.archived)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ForgePanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [Expanded(child: Text(template.name, style: Theme.of(context).textTheme.titleLarge)),
                        _orderMenu(s, canUp:index>0,canDown:index<allTemplates.length-1,allowRemove:false,onSelected:(action)=>_run(()=>repository.moveTemplate(program.id,template.id,index+(action==_OrderAction.up?-1:1))))]),
                      if(template.note.isNotEmpty) Text(template.note,style:Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height:8),Text(s.targetSetsValue(repository.templateExercises(template.id).fold<int>(0,(n,e)=>n+e.targetSets)),style:Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height:12),const Divider(),const SizedBox(height:10),
                      Row(children:[Expanded(child:Text(tr(context,'Exercise','動作'),style:Theme.of(context).textTheme.labelLarge)),SizedBox(width:42,child:Text(tr(context,'Sets','組數'),textAlign:TextAlign.center,style:Theme.of(context).textTheme.labelLarge)),SizedBox(width:64,child:Text(tr(context,'Reps','次數'),textAlign:TextAlign.end,style:Theme.of(context).textTheme.labelLarge))]),
                      for(final e in repository.templateExercises(template.id)) ...[const SizedBox(height:10),const Divider(),const SizedBox(height:10),Row(children:[Expanded(child:Text(e.name)),SizedBox(width:42,child:Text('${e.targetSets}',textAlign:TextAlign.center)),SizedBox(width:64,child:Text(e.repsLabel,textAlign:TextAlign.end))])],
                      if(repository.templateExercises(template.id).isEmpty) Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(s.noExercises)),
                      const SizedBox(height:12),Row(children:[Expanded(child:OutlinedButton(onPressed:()=>_openTemplate(template),child:Text(s.editTemplate))),const SizedBox(width:8),Expanded(child:FilledButton(onPressed:()=>_start(template),child:Text(s.startWorkout)))])
                    ])),
                  ),
              OutlinedButton(
                onPressed: _addTemplate,
                child: Text(s.addTemplate),
              ),
            ],
          ),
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
}) => PopupMenuButton<_OrderAction>(
  tooltip: s.itemActions,
  onSelected: onSelected,
  itemBuilder: (context) => [
    if (allowEdit)
      PopupMenuItem(value: _OrderAction.edit, child: Text(s.editTargets)),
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
      PopupMenuItem(value: _OrderAction.remove, child: Text(s.remove)),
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

class _TemplateDetailPage extends StatefulWidget {
  const _TemplateDetailPage({
    required this.database,
    required this.programId,
    required this.templateId,
  });
  final ForgeDatabase database;
  final String programId;
  final String templateId;
  @override
  State<_TemplateDetailPage> createState() => _TemplateDetailPageState();
}

class _TemplateDetailPageState extends State<_TemplateDetailPage> {
  late final ProgramRepository repository;
  final uuid = const Uuid();
  @override
  void initState() {
    super.initState();
    repository = ProgramRepository(widget.database);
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
    final exercises = ExerciseRepository(widget.database).list();
    if (exercises.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ForgeStrings.of(context).noAvailableExercises)),
      );
      return;
    }
    final result = await showDialog<(String, int, int?, int?)>(
      context: context,
      builder: (_) => _TargetDialog(exercises: exercises),
    );
    if (mounted && result != null) {
      _run(
        () => repository.addExercise(
          uuid.v4(),
          widget.templateId,
          result.$1,
          result.$2, minReps:result.$3,maxReps:result.$4,
        ),
      );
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
        builder: (_) => _TargetDialog(existing: item),
      );
      if (mounted && result != null) {
        _run(
          () => repository.updateTargets(
            widget.templateId,
            item.id,
            result.$2, result.$3,result.$4,
          ),
        );
      }
    } else if (action == _OrderAction.remove) {
      if (!await _confirm(
            context,
            ForgeStrings.of(context).removeTemplateExercisePrompt,
            ForgeStrings.of(context).remove,
          ) ||
          !mounted) {
        return;
      }
      _run(() => repository.removeTemplateExercise(widget.templateId, item.id));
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
    return Scaffold(
      appBar: AppBar(
        title: Text(template.name),
        actions: [
          IconButton(
            tooltip: s.editTemplate,
            onPressed: () => _edit(template),
            icon: const Icon(Icons.edit_outlined),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (template.note.isNotEmpty) Text(template.note),
                if (items.isEmpty) Text(s.noExercises),
                ForgePanel(child: Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                  Row(children:[Expanded(child:Text(tr(context,'Exercise','動作'),style:Theme.of(context).textTheme.labelLarge)),SizedBox(width:48,child:FittedBox(fit:BoxFit.scaleDown,child:Text(tr(context,'Sets','組數'),textAlign:TextAlign.center,style:Theme.of(context).textTheme.labelLarge))),SizedBox(width:60,child:FittedBox(fit:BoxFit.scaleDown,child:Text(tr(context,'Reps','次數'),textAlign:TextAlign.center))),const SizedBox(width:48)]),
                  for(final (index,item) in items.indexed)...[const Divider(),Row(children:[Expanded(child:Padding(padding:const EdgeInsets.symmetric(vertical:12),child:Text(item.archived?'${item.name} · ${s.archivedExercise}':item.name))),SizedBox(width:48,child:TextButton(style:TextButton.styleFrom(padding:EdgeInsets.zero,minimumSize:const Size(44,44)),onPressed:()=>_action(_OrderAction.edit,item,index),child:Text('${item.targetSets}'))),SizedBox(width:60,child:InkWell(onTap:()=>_action(_OrderAction.edit,item,index),child:Text(item.repsLabel,textAlign:TextAlign.center))),_orderMenu(s,canUp:index>0,canDown:index<items.length-1,allowEdit:true,onSelected:(action)=>_action(action,item,index))])],
                ])),const SizedBox(height:12),
                OutlinedButton(onPressed: _add, child: Text(s.addToWorkout)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TargetDialog extends StatefulWidget {
  const _TargetDialog({this.exercises = const [], this.existing});
  final List<Exercise> exercises;
  final TemplateExercise? existing;
  @override
  State<_TargetDialog> createState() => _TargetDialogState();
}

class _TargetDialogState extends State<_TargetDialog> {
  final form = GlobalKey<FormState>();
  late final TextEditingController count, repsMin, repsMax;
  String? exerciseId;
  @override
  void initState() {
    super.initState();
    count = TextEditingController(
      text: (widget.existing?.targetSets ?? 3).toString(),
    );
    repsMin=TextEditingController(text:widget.existing?.targetRepsMin?.toString()??'');
    repsMax=TextEditingController(text:widget.existing?.targetRepsMax?.toString()??'');
    exerciseId =
        widget.existing?.exerciseId ?? widget.exercises.firstOrNull?.id;
  }

  @override
  void dispose() {
    count.dispose(); repsMin.dispose(); repsMax.dispose();
    super.dispose();
  }

  String? _rangeError(BuildContext context) {
    if(repsMin.text.trim().isEmpty&&repsMax.text.trim().isEmpty)return null;
    final min=int.tryParse(repsMin.text.trim()),max=int.tryParse(repsMax.text.trim());
    return min==null||max==null||min<1||max<min||max>999?tr(context,'Enter an ordered range (1–999)','請輸入 1–999 的有效範圍'):null;
  }
  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    return AlertDialog(
      title: Text(widget.existing == null ? s.addToWorkout : s.editTargets),
      content: Form(
        key: form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.existing == null)
                DropdownButtonFormField<String>(
                  initialValue: exerciseId,
                  isExpanded: true,
                  decoration: InputDecoration(labelText: s.chooseExercise),
                  items: [
                    for (final exercise in widget.exercises)
                      DropdownMenuItem(
                        value: exercise.id,
                        child: Text(exercise.name),
                      ),
                  ],
                  onChanged: (value) => setState(() => exerciseId = value),
                  validator: (value) => value == null ? s.requiredField : null,
                ),
              TextFormField(
                controller: count,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.targetSets),
                validator: (value) {
                  final n = int.tryParse(value?.trim() ?? '');
                  return n == null || n < 1 || n > 20
                      ? s.invalidTargetSets
                      : null;
                },
              ),
              TextFormField(controller:repsMin,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr(context,'Minimum reps (optional)','最低次數（選填）')),validator:(v)=>_rangeError(context)),
              TextFormField(controller:repsMax,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:tr(context,'Maximum reps (optional)','最高次數（選填）')),validator:(v)=>_rangeError(context)),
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
                int.tryParse(repsMin.text.trim()),int.tryParse(repsMax.text.trim()),
              ));
            }
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}
