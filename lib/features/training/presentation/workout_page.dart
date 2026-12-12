import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/empty_state.dart';
import '../../../core/forge_components.dart';
import 'package:flutter/services.dart' show HapticFeedback, TextInputFormatter;
import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';
import '../../backup/presentation/backup_page.dart';
import '../application/workout_controller.dart';
import 'exercise_page.dart';
import 'exercise_picker.dart';
import 'warmup_sheet.dart';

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
  final previousSets = <(String, ExerciseMeasurement, int, bool), WorkoutSet?>{};
  late WorkoutView view;
  int focusIndex = 0;
  int focusSetIndex = 0;
  Timer? refreshTimer;
  int? lastRestRemaining;
  bool restNotified = false;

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
      if (mounted && noteSession != null) {
        final remaining=controller.restRemaining(noteSession!)?.inMilliseconds;
        if (remaining==null||remaining>0){restNotified=false;}
        if (remaining!=null&&remaining<=0&&!restNotified&&lastRestRemaining!=null&&lastRestRemaining!>0&&!controller.restPaused(noteSession!)) {
          restNotified=true;
          if(widget.database.preference('haptic_enabled')!='false') HapticFeedback.mediumImpact();
        }
        lastRestRemaining=remaining;
        setState(() {});
      }
    });
  }

  void _syncNote() {
    final session = controller.active;
    if (session?.id != noteSession) {
      previousSets.clear();
      lastRestRemaining=null; restNotified=false;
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
      await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>Scaffold(appBar:AppBar(title:Text(s.exercises)),body:ExercisePage(database:widget.database))));
      if(!mounted)return;
      available=controller.availableExercises;
      if(available.isEmpty)return;
    }
    final selected=await pickExercises(context,exercises:available,recent:controller.workouts.recentExerciseIds(),multiple:false);
    if(mounted&&selected!=null&&selected.isNotEmpty){_run(()=>controller.addExercise(session.id,selected.first.id));}
  }

  Future<void> _warmup(WorkoutExercise exercise) async {
    final sets=controller.sets(exercise.id);
    if(sets.isEmpty||sets.any((s)=>s.completed||s.type==TrainingSetType.warmup))return;
    final working=sets.where((s)=>s.type!=TrainingSetType.warmup).firstOrNull;
    final prior=controller.workouts.previousComparable(exercise.exerciseId,exercise.measurement,0);
    final initial=working?.loadKg??prior?.loadKg;
    final bar=exercise.equipment.toLowerCase()=='barbell';
    final rows=await showWarmupPlanner(context,exerciseName:exercise.name,workingKg:initial,minimumKg:bar?20:0,incrementKg:2.5);
    if(!mounted||rows==null||rows.isEmpty)return;
    _run(()=>controller.insertWarmups(exercise.id,[for(final r in rows)WorkoutSet(id:controller.newId(),loadKg:r.kg,repetitions:r.reps,type:TrainingSetType.warmup,note:'${r.percent}% of working weight (rounded)')]));
    if(mounted&&view==WorkoutView.focus)setState(()=>focusSetIndex=0);
  }

  WorkoutSet? _comparable(WorkoutExercise exercise,List<WorkoutSet> sets,int index,{bool? warmup}){
    final isWarmup=warmup??(index<sets.length&&sets[index].type==TrainingSetType.warmup);
    final ordinal=sets.take(index).where((s)=>(s.type==TrainingSetType.warmup)==isWarmup).length;
    final key=(exercise.exerciseId,exercise.measurement,ordinal,isWarmup);
    return previousSets.putIfAbsent(key,()=>controller.workouts.previousComparable(key.$1,key.$2,key.$3,warmup:key.$4));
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
    final previous = _comparable(exercise,currentSets,position);
    final result = await showDialog<WorkoutSet>(
      context: context,
      builder: (_) => _SetDialog(
        exercise: exercise,
        existing: existing,
        initialValues: existing == null ? (currentSets.where((s)=>s.type!=TrainingSetType.warmup).lastOrNull??previous) : null,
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
      if(result.completed && existing?.completed!=true) _afterComplete(exercise);
    });
  }

  bool _hasMeasurements(WorkoutExercise exercise,WorkoutSet set)=>switch(exercise.measurement){
    ExerciseMeasurement.loadReps||ExerciseMeasurement.assisted=>set.loadKg!=null&&set.repetitions!=null,
    ExerciseMeasurement.bodyweight=>set.repetitions!=null,
    ExerciseMeasurement.time=>set.durationSeconds!=null,
    ExerciseMeasurement.distance=>set.distanceMeters!=null,
  };
  void _afterComplete(WorkoutExercise exercise){
    final session=controller.active;
    if(session==null)return;
    if(widget.database.preference('haptic_enabled')!='false') HapticFeedback.selectionClick();
    if(widget.database.preference('auto_rest')!='false') controller.startRest(session.id,exercise.exerciseId,controller.defaultRestSeconds(exercise.exerciseId));
  }
  void _quickValue(WorkoutExercise exercise, WorkoutSet set, String field, num? value) {
    final latest = controller.sets(exercise.id).where((v) => v.id == set.id).firstOrNull;
    if (latest == null || latest.completed) return;
    _run(() => controller.updateSet(WorkoutSet(
      id: latest.id, loadKg: field == 'load' ? value?.toDouble() : latest.loadKg,
      repetitions: field == 'reps' ? value?.toInt() : latest.repetitions,
      durationSeconds: field == 'duration' ? value?.toInt() : latest.durationSeconds,
      distanceMeters: field == 'distance' ? value?.toDouble() : latest.distanceMeters,
      type: latest.type, rir: latest.rir, rpe: latest.rpe, failure: latest.failure,
      technique: latest.technique, note: latest.note,
    )));
  }

  void _appendSet(WorkoutExercise exercise) {
    final sets = controller.sets(exercise.id);
    final prior = sets.where((s)=>s.type!=TrainingSetType.warmup).lastOrNull ?? _comparable(exercise,sets,sets.length,warmup:false);
    _run(() => controller.addSet(exercise.id, WorkoutSet(id: controller.newId(),
      loadKg: prior?.loadKg, repetitions: prior?.repetitions,
      durationSeconds: prior?.durationSeconds, distanceMeters: prior?.distanceMeters)));
    if (view == WorkoutView.focus && mounted) setState(() => focusSetIndex = controller.sets(exercise.id).length - 1);
  }

  void _toggleComplete(WorkoutExercise exercise,WorkoutSet set){
    set = controller.sets(exercise.id).where((v) => v.id == set.id).firstOrNull ?? set;
    if(!set.completed&&!_hasMeasurements(exercise,set)){_editSet(exercise,set);return;}
    _run(() {
      controller.updateSet(set.withCompletion(!set.completed));
      if (!set.completed) {
        _afterComplete(exercise);
        if (view == WorkoutView.focus && widget.database.preference('auto_advance_focus') != 'false') {
          final session = controller.active;
          if (session != null) {
            final list = controller.exercises(session.id);
            final current = list.indexWhere((e) => e.id == exercise.id);
            for (var i = current; i >= 0 && i < list.length; i++) {
              final pending = controller.sets(list[i].id);
              final start = i == current ? pending.indexWhere((v) => v.id == set.id) + 1 : 0;
              final next = pending.indexWhere((v) => !v.completed, start);
              if (next >= 0) { setState(() { focusIndex = i; focusSetIndex = next; }); break; }
            }
          }
        }
      }
    });
  }
  Future<void> _finish(WorkoutSession session) async {
    final s=ForgeStrings.of(context);
    final exercises=controller.exercises(session.id);
    final rows=[for(final e in exercises) for(final (i,set) in controller.sets(e.id).indexed) if(set.completed)(e,i,set)];
    final completed=rows.length, working=rows.where((r)=>r.$3.type!=TrainingSetType.warmup).length;
    final volume=rows.where((r)=>r.$1.measurement==ExerciseMeasurement.loadReps&&r.$3.type!=TrainingSetType.warmup).fold<double>(0,(n,r)=>n+(r.$3.loadKg??0)*(r.$3.repetitions??0));
    final duration=DateTime.now().toUtc().difference(session.startedAt).inMinutes;
    final same=controller.workouts.history().where((h)=>session.templateId!=null&&h.templateId==session.templateId).firstOrNull;
    final previousRows=same==null?<WorkoutSet>[]:[for(final e in controller.workouts.exercises(same.id))...controller.workouts.sets(e.id).where((v)=>v.completed)];
    final priorRecords=<String,(double,int)>{};
    for(final h in controller.workouts.history())for(final e in controller.workouts.exercises(h.id)){
      if(e.measurement!=ExerciseMeasurement.loadReps)continue;
      for(final v in controller.workouts.sets(e.id).where((x)=>x.completed&&x.type!=TrainingSetType.warmup&&x.loadKg!=null&&x.repetitions!=null)){
        final old=priorRecords[e.exerciseId];if(old==null||v.loadKg!>old.$1||v.loadKg==old.$1&&v.repetitions!>old.$2)priorRecords[e.exerciseId]=(v.loadKg!,v.repetitions!);
      }
    }
    final best=<String,(WorkoutExercise,WorkoutSet)>{};
    for(final r in rows){final e=r.$1,v=r.$3;if(e.measurement!=ExerciseMeasurement.loadReps||v.type==TrainingSetType.warmup||v.loadKg==null||v.repetitions==null)continue;final prior=best[e.exerciseId]?.$2;if(prior==null||v.loadKg!>prior.loadKg!||v.loadKg==prior.loadKg&&v.repetitions!>prior.repetitions!)best[e.exerciseId]=(e,v);}
    final prs=best.values.where((r){final prior=priorRecords[r.$1.exerciseId];return prior==null||r.$2.loadKg!>prior.$1||r.$2.loadKg==prior.$1&&r.$2.repetitions!>prior.$2;}).toList();
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(tr(ctx,'Workout summary','訓練摘要')),
      content:SizedBox(width:460,child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
        Text(session.templateName??tr(ctx,'Workout','訓練'),style:Theme.of(ctx).textTheme.titleLarge),const SizedBox(height:12),
        Wrap(spacing:16,runSpacing:8,children:[Text('$duration min'),Text('$completed ${tr(ctx,'completed sets','完成組數')}'),Text('$working ${tr(ctx,'non-warmup sets','非暖身組')}'),Text('${volume.toStringAsFixed(1)} kg ${tr(ctx,'working volume','正式組訓練量')}')]),
        const SizedBox(height:12),Text(tr(ctx,'Intensity','強度'),style:Theme.of(ctx).textTheme.titleMedium),Text('${rows.where((r)=>r.$3.failure).length} ${tr(ctx,'failure sets','力竭組')}'),
        if(rows.any((r)=>r.$3.rir!=null))Text('RIR avg ${(rows.where((r)=>r.$3.rir!=null).fold<int>(0,(n,r)=>n+r.$3.rir!)/rows.where((r)=>r.$3.rir!=null).length).toStringAsFixed(1)}'),
        if(rows.any((r)=>r.$3.rpe!=null))Text('RPE avg ${(rows.where((r)=>r.$3.rpe!=null).fold<double>(0,(n,r)=>n+r.$3.rpe!)/rows.where((r)=>r.$3.rpe!=null).length).toStringAsFixed(1)}'),
        const SizedBox(height:12),Text(tr(ctx,'Previous same template','上次相同課表'),style:Theme.of(ctx).textTheme.titleMedium),Text(same==null?tr(ctx,'No comparable workout yet','尚無可比較紀錄'):'${previousRows.length} → $completed ${tr(ctx,'completed sets','完成組數')}'),
        if(prs.isNotEmpty)...[const SizedBox(height:12),Text(tr(ctx,'New weight / rep records','新重量／次數紀錄'),style:Theme.of(ctx).textTheme.titleMedium),for(final r in prs)Text('${r.$1.name}: ${_setSummary(s,r.$2)}')],
        const SizedBox(height:12),Text(tr(ctx,'Completed sets','完成組別'),style:Theme.of(ctx).textTheme.titleMedium),
        for(final r in rows)...[const Divider(),Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${r.$1.name} · ${s.setLabel(r.$2+1)}'),Text(_setSummary(s,r.$3)),if(_comparable(r.$1,controller.sets(r.$1.id),r.$2) case final WorkoutSet prev)Text(s.previousResult(_setSummary(s,prev)),style:Theme.of(ctx).textTheme.bodySmall)]))],
        if(rows.isEmpty)Text(tr(ctx,'No sets are marked complete. You can go back and finish logging.','沒有已完成組別，可返回繼續紀錄。')),
        const SizedBox(height:12),Text(tr(ctx,'Notes are saved from the workout screen.','備註取自訓練畫面。'),style:Theme.of(ctx).textTheme.bodySmall),Text(s.finishPrompt),
      ]))),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr(ctx,'Edit workout','返回編輯'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr(ctx,'Save & finish','儲存並結束')))]));
    if(!mounted||confirmed!=true)return;
    _run(()=>controller.finish(session.id));
    if(mounted&&controller.active==null) Navigator.of(context).maybePop();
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
    WorkoutSet? previousAt(int index) => _comparable(exercise,sets,index);
    String setName(int i,WorkoutSet entry) => entry.type==TrainingSetType.warmup
      ? 'W${sets.take(i+1).where((v)=>v.type==TrainingSetType.warmup).length} · ${tr(context,'Warm-up','暖身')}'
      : s.setLabel(sets.take(i+1).where((v)=>v.type!=TrainingSetType.warmup).length);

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
        if(exercise.targetLabel.isNotEmpty)Text('${tr(context,'Target reps','目標次數')}: ${exercise.targetLabel}',style:Theme.of(context).textTheme.bodySmall),
        if (sets.isEmpty) Text(s.noSets),
        if(exercise.measurement==ExerciseMeasurement.loadReps&&sets.isNotEmpty&&!sets.any((s)=>s.completed||s.type==TrainingSetType.warmup))
          Align(alignment:Alignment.centerLeft,child:TextButton.icon(onPressed:()=>_warmup(exercise),icon:const Icon(Icons.local_fire_department_outlined,color:Color(0xFFFBBF24)),label:Text(tr(context,'Generate warm-up sets','生成暖身組')))),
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
            complete:(set)=>_toggleComplete(exercise,set),
            changeValue:(set,field,value)=>_quickValue(exercise,set,field,value),
            menu: (index, set) => _actions(
              s,
              canMoveUp: index > 0,
              canMoveDown: index < sets.length - 1,
              onSelected: (action) => _setAction(action, exercise, set, index),
            ),
          ),
        if(view==WorkoutView.mixed)for(final (index,entry) in sets.indexed) ExpansionTile(
          title:Text(entry.type==TrainingSetType.warmup?setName(index,entry):'${setName(index,entry)} · ${entry.type.name}'),subtitle:Text([if(entry.rir!=null)'RIR ${entry.rir}',if(entry.rpe!=null)'RPE ${entry.rpe}',if(entry.failure)'Failure',if(entry.technique.isNotEmpty)entry.technique].join(' · ')),children:[
            if(entry.note.isNotEmpty)ListTile(title:Text(entry.note)),TextButton(onPressed:()=>_editSet(exercise,entry),child:Text(tr(context,'Edit set details','編輯組別細節')))]),
        if(view==WorkoutView.focus)for(final (index,entry) in visible) ForgePanel(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text(setName(index,entry),style:Theme.of(context).textTheme.bodySmall?.copyWith(color:entry.type==TrainingSetType.warmup?const Color(0xFFFBBF24):null)),const SizedBox(height:10),summary(index,entry),const SizedBox(height:12),
          if (!entry.completed) Wrap(spacing: 12, runSpacing: 12, children: [
            for(final field in [
              if(exercise.measurement==ExerciseMeasurement.loadReps||exercise.measurement==ExerciseMeasurement.assisted) ('load',s.loadKg,entry.loadKg,2.5,false),
              if(exercise.measurement==ExerciseMeasurement.loadReps||exercise.measurement==ExerciseMeasurement.assisted||exercise.measurement==ExerciseMeasurement.bodyweight) ('reps',s.reps,entry.repetitions,1.0,true),
              if(exercise.measurement==ExerciseMeasurement.time) ('duration',s.seconds,entry.durationSeconds,5.0,true),
              if(exercise.measurement==ExerciseMeasurement.distance) ('distance',s.meters,entry.distanceMeters,1.0,false),
            ]) SizedBox(width:140,child:Column(children:[Text(field.$2,style:Theme.of(context).textTheme.bodySmall),
              _QuickSetInput(key:ValueKey('focus:${entry.id}:${field.$1}'),value:field.$3,integer:field.$5,label:field.$2,onChanged:(value)=>_quickValue(exercise,entry,field.$1,value),large:true),
              Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[IconButton(tooltip:'− ${field.$4}',onPressed:(){FocusScope.of(context).unfocus();_quickValue(exercise,entry,field.$1,((field.$3??0)-field.$4).clamp(0,1000000));},icon:const Icon(Icons.remove)),IconButton(tooltip:'+ ${field.$4}',onPressed:(){FocusScope.of(context).unfocus();_quickValue(exercise,entry,field.$1,((field.$3??0)+field.$4).clamp(0,1000000));},icon:const Icon(Icons.add))])]))
          ]),
          OutlinedButton.icon(onPressed:()=>_editSet(exercise,entry),icon:const Icon(Icons.edit_outlined),label:Text(tr(context,'Edit weight / reps','編輯重量／次數'))),const SizedBox(height:8),FilledButton.icon(onPressed:()=>_toggleComplete(exercise,entry),icon:Icon(entry.completed?Icons.undo:Icons.check),label:Text(entry.completed?tr(context,'Mark pending','取消完成'):tr(context,'Complete set','完成組別'))),
        ])),
        OutlinedButton(
          onPressed: () => _appendSet(exercise),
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
            TextButton(onPressed:()=>Navigator.maybePop(context),child:Text(MaterialLocalizations.of(context).backButtonTooltip)),
          ],
        ),
      );
    }
    final exercises = controller.exercises(session.id);
    final remainingMs = controller.restRemaining(session.id)?.inMilliseconds;
    final restTargetMs = (controller.restTarget(session.id) ?? 0) * 1000;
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
        child: SafeArea(child:Column(children:[
          Padding(padding:const EdgeInsets.fromLTRB(16,8,16,0),child:Row(children:[IconButton(tooltip:MaterialLocalizations.of(context).backButtonTooltip,onPressed:()=>Navigator.maybePop(context),icon:const Icon(Icons.arrow_back)),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(session.templateName??s.training,style:Theme.of(context).textTheme.titleLarge),Text(s.elapsed(elapsedClock),style:Theme.of(context).textTheme.bodySmall)])),FilledButton(onPressed:()=>_finish(session),child:Text(s.finishWorkout))])),
          Padding(padding:const EdgeInsets.fromLTRB(16,12,16,4),child:Builder(builder:(ctx){final sets=[for(final e in exercises)...controller.sets(e.id)];final count=sets.where((x)=>x.completed).length;return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[LinearProgressIndicator(value:sets.isEmpty?0:count/sets.length),const SizedBox(height:5),Text('$count / ${sets.length} ${tr(ctx,'sets completed','完成組數')}',style:Theme.of(ctx).textTheme.bodySmall)]); })),
          Expanded(child:ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (session.programName != null) Text(session.programName!,style:Theme.of(context).textTheme.bodySmall),
            Wrap(spacing:8,children:[for(final v in [(WorkoutView.table,s.tableView),(WorkoutView.focus,s.focusView),(WorkoutView.mixed,s.mixedView)])ChoiceChip(label:Text(v.$2),selected:view==v.$1,onSelected:(_)=>_changeView(v.$1))]),
            ExpansionTile(title:Text(s.notes),children:[TextField(controller:note,decoration:InputDecoration(labelText:s.notes),maxLines:null,onChanged:(v)=>_run(()=>controller.saveNote(session.id,v)))]),
            Align(alignment:Alignment.centerLeft,child:TextButton(onPressed:_history,child:Text(s.history))),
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
            TextButton(
              onPressed: () => _discard(session),
              child: Text(s.discardWorkout),
            ),
          ],
        )),
        Padding(padding:const EdgeInsets.fromLTRB(16,0,16,8),child:Column(children:[
      if (remainingMs != null) ForgePanel(padding:const EdgeInsets.symmetric(horizontal:8,vertical:2),child:ExpansionTile(
                leading:Icon(Icons.timer_outlined,color:Theme.of(context).colorScheme.primary),
                title: Text(
                  remainingMs < 0
                      ? s.restOvertime(clock)
                      : s.restRemaining(clock),
                ),
                subtitle: restTargetMs>0 ? LinearProgressIndicator(value:(remainingMs/restTargetMs).clamp(0.0,1.0).toDouble(),borderRadius:BorderRadius.circular(3)):null,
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
              )),
        ])),
        ])),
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
  late bool completed, failure;
  late TrainingSetType setType;
  late final TextEditingController rir,rpe,technique,setNote;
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
    setType=widget.existing?.type??TrainingSetType.working;failure=widget.existing?.failure??false;
    rir=TextEditingController(text:widget.existing?.rir?.toString()??'');rpe=TextEditingController(text:widget.existing?.rpe?.toString()??'');technique=TextEditingController(text:widget.existing?.technique??'');setNote=TextEditingController(text:widget.existing?.note??'');
  }

  @override
  void dispose() {
    load.dispose();
    reps.dispose();
    duration.dispose();
    distance.dispose();rir.dispose();rpe.dispose();technique.dispose();setNote.dispose();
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
              if(widget.showPrevious && widget.previous!=null)TextButton(onPressed:(){final p=widget.previous!;load.text=p.loadKg?.toString()??'';reps.text=p.repetitions?.toString()??'';duration.text=p.durationSeconds?.toString()??'';distance.text=p.distanceMeters?.toString()??'';},child:Text(tr(context,'Use previous values','帶入上次數值'))),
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
              ExpansionTile(title:Text(tr(context,'Set details','組別細節')),children:[
                DropdownButtonFormField<TrainingSetType>(initialValue:setType,decoration:InputDecoration(labelText:tr(context,'Set type','組別類型')),items:TrainingSetType.values.map((t)=>DropdownMenuItem(value:t,child:Text(t.name))).toList(),onChanged:(v){if(v!=null)setState(()=>setType=v);}),
                TextFormField(controller:rir,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'RIR (0–10)'),validator:(v){if(v==null||v.isEmpty)return null;final n=int.tryParse(v);return n==null||n<0||n>10||(failure&&n!=0)?s.invalidNumber:null;}),
                TextFormField(controller:rpe,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'RPE (1–10)'),validator:(v){if(v==null||v.isEmpty)return null;final n=double.tryParse(v);return n==null||!n.isFinite||n<1||n>10?s.invalidNumber:null;}),
                SwitchListTile(contentPadding:EdgeInsets.zero,title:Text(tr(context,'Failure','力竭')),value:failure,onChanged:(v)=>setState((){failure=v;if(v)rir.text='0';})),
                TextField(controller:technique,decoration:InputDecoration(labelText:tr(context,'Technique (e.g. partial reps)','技巧（例如半程次數）'))),
                TextField(controller:setNote,decoration:InputDecoration(labelText:tr(context,'Set notes','組別備註'))),
              ]),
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
                completed: completed,type:setType,rir:failure?0:int.tryParse(rir.text),rpe:double.tryParse(rpe.text),failure:failure,technique:technique.text,note:setNote.text,
              ),
            );
          },
          child: Text(s.save),
        ),
      ],
    );
  }
}
