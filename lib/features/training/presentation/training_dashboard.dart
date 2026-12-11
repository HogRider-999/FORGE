import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import '../../../core/strings.dart';
import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';
import 'workout_page.dart';
import '../../wellness/presentation/nutrition_page.dart';
import '../../wellness/presentation/metrics_page.dart';

class TrainingDashboard extends StatefulWidget {
  const TrainingDashboard({super.key, required this.database, required this.openSettings, required this.openTraining});
  final ForgeDatabase database;
  final Future<void> Function() openSettings;
  final Future<void> Function() openTraining;
  @override
  State<TrainingDashboard> createState() => _TrainingDashboardState();
}

class _TrainingDashboardState extends State<TrainingDashboard> with WidgetsBindingObserver {
  static const defaults = ['calendar', 'workout', 'weekly', 'recent'];
  static const available = [...defaults,'nutrition','weight','sleep','pr'];
  static const preference = 'dashboard_widget_layout_v1';
  late List<String> layout;
  Map<String,String> sizes={};
  static const sizePref='dashboard_widget_sizes_v1';
  List<String> allowedSizes(String key)=>['weight','sleep','pr'].contains(key)?['small','wide']:['calendar','nutrition'].contains(key)?['wide']:['wide','large'];
  String sizeOf(String key)=>sizes[key]??allowedSizes(key).first;
  Timer? midnight;
  bool opening = false;
  bool editing = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    layout = [...defaults];
    try {
      final raw = widget.database.preference(preference);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is List) layout = decoded.whereType<String>().where(available.contains).toSet().toList();
      }
    } catch (_) { layout = [...defaults]; }
    try {final raw=jsonDecode(widget.database.preference(sizePref)??'{}');if(raw is Map)for(final e in raw.entries){if(e.key is String&&e.value is String&&available.contains(e.key)&&allowedSizes(e.key).contains(e.value))sizes[e.key as String]=e.value as String;}}catch(_){}
    scheduleRefresh();
  }
  void saveSize(String key,String size){if(!allowedSizes(key).contains(size))return;final next={...sizes,key:size};try{widget.database.setPreference(sizePref,jsonEncode(next));setState(()=>sizes=next);}catch(_){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(ForgeStrings.of(context).saveError)));}}
  void scheduleRefresh() {
    midnight?.cancel();
    final now = DateTime.now();
    midnight = Timer(DateTime(now.year, now.month, now.day + 1).difference(now), () {
      if (mounted) { setState(() {}); scheduleRefresh(); }
    });
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) { setState(() {}); scheduleRefresh(); }
  }
  @override
  void dispose() { midnight?.cancel(); WidgetsBinding.instance.removeObserver(this); super.dispose(); }
  void saveLayout(List<String> next) {
    try { widget.database.setPreference(preference, jsonEncode(next)); setState(() => layout = next); }
    catch (_) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ForgeStrings.of(context).saveError))); }
  }
  String widgetName(String key) {
    final s = ForgeStrings.of(context);
    return switch (key) { 'calendar' => s.calendar, 'workout' => s.todayTraining, 'weekly' => s.thisWeek, 'nutrition'=>tr(context,'Nutrition','營養'),'weight'=>tr(context,'Body weight','體重'),'sleep'=>tr(context,'Sleep','睡眠'),'pr'=>tr(context,'Recent PR','近期紀錄'), _ => s.recentWorkouts };
  }
  Future<void> train(String? templateId) async {
    if (opening) return;
    setState(() => opening = true);
    final s = ForgeStrings.of(context);
    try {
      final repo = WorkoutRepository(widget.database);
      if (repo.active() == null) {
        final id = const Uuid().v4();
        if (templateId == null) { repo.start(id, DateTime.now()); }
        else { ProgramRepository(widget.database).startTemplate(id, templateId, DateTime.now()); }
      }
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => Scaffold(body: WorkoutPage(database: widget.database))));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.workoutStartError)));
    } finally { if (mounted) setState(() => opening = false); }
  }
  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context), theme = Theme.of(context), colors = theme.colorScheme;
    final now = DateTime.now(), local = MaterialLocalizations.of(context);
    final workouts = WorkoutRepository(widget.database), programs = ProgramRepository(widget.database);
    final active = workouts.active(), history = workouts.history(), week = workouts.weekTotals(now);
    final all = programs.programs();
    final current = all.where((p) => p.id == widget.database.preference('selected_training_program')).firstOrNull ?? all.firstOrNull;
    final slot = current == null ? null : programs.scheduledSlot(current, now);
    final scheduled = current == null ? null : programs.templates(current.id).where((t) => t.id == slot?.templateId).firstOrNull;
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    Widget calendar() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ForgeSection(title: local.formatMonthYear(now)),
      const SizedBox(height: 4),
      Row(children: [for (var i=0;i<7;i++) Expanded(child: Builder(builder: (context) {
        final date = DateTime(monday.year,monday.month,monday.day+i);
        final today = DateUtils.isSameDay(now,date), trained = history.any((x) => DateUtils.isSameDay(x.startedAt.toLocal(),date));
        return Column(children: [Text(local.narrowWeekdays[(i+1)%7],style: theme.textTheme.bodySmall), const SizedBox(height: 5),
          Container(width: 34,height: 36, alignment: Alignment.center, decoration: BoxDecoration(color: today ? colors.primary : Colors.transparent,borderRadius: BorderRadius.circular(20)),child: Text('${date.day}', style: TextStyle(fontWeight: FontWeight.w600,color: today ? colors.onPrimary : colors.onSurface))),
          const SizedBox(height: 5),Container(width: 5,height: 5,decoration: BoxDecoration(shape: BoxShape.circle,color: trained ? colors.primary : colors.outlineVariant))]);
      }))]),
    ]);
    Widget workout() => ForgePanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start,children: [
      Row(children: [Expanded(child: Text(active != null ? s.activeTraining : s.todayTraining,style: theme.textTheme.bodySmall)),Icon(Icons.fitness_center,size: 18,color: colors.primary)]),
      const SizedBox(height: 10),Text(active?.templateName ?? (active != null ? s.activeTraining : scheduled?.name ?? (slot?.isRest == true ? s.restDay : tr(context,'Ready to train?','準備訓練？'))),style: theme.textTheme.titleLarge),
      if(active != null) ...[const SizedBox(height: 4),Text('${s.started} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(active.startedAt.toLocal()))}',style: theme.textTheme.bodySmall)]
      else if(scheduled != null) ...[const SizedBox(height: 5),Text('${programs.templateExercises(scheduled.id).length} ${s.exercises.toLowerCase()}',style: theme.textTheme.bodySmall), const SizedBox(height: 8),
        for (final item in programs.templateExercises(scheduled.id).take(sizeOf('workout')=='large'?999:3)) Padding(padding: const EdgeInsets.symmetric(vertical: 5),child: Row(children:[Expanded(child:Text(item.name)),Text('${item.targetSets}',style: theme.textTheme.bodySmall)]))],
      const SizedBox(height: 14),SizedBox(width: double.infinity,child: FilledButton.icon(onPressed: opening ? null : () => train(scheduled?.id),icon: const Icon(Icons.play_arrow_rounded,size: 18),label: Text(active == null ? (scheduled == null ? s.startEmptyWorkout : s.startWorkout) : s.resumeWorkout))),
      if(active == null && scheduled == null) Center(child: TextButton(onPressed: () async { await widget.openTraining(); if (mounted) setState(() {}); },child:Text(s.programs))),
    ]));
    Widget weekly() => Column(crossAxisAlignment: CrossAxisAlignment.start,children: [ForgeSection(title:s.thisWeek),
      Row(crossAxisAlignment: CrossAxisAlignment.start,children:[for(final m in [(week.sessions,s.finishedSessions),(week.sets,s.finishedSets),(week.minutes,s.minutes)]) Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${m.$1}',style:theme.textTheme.headlineMedium),Text(m.$2,style:theme.textTheme.bodySmall)]))]),
      const SizedBox(height:12),Row(crossAxisAlignment:CrossAxisAlignment.end,children:[for(var i=0;i<7;i++) Expanded(child:Builder(builder:(context){final day=DateTime(monday.year,monday.month,monday.day+i);final n=history.where((x)=>DateUtils.isSameDay(x.startedAt.toLocal(),day)).length;return Column(children:[Container(width:18,height:n==0?3: (12+n*8).clamp(3,sizeOf('weekly')=='large'?80:48).toDouble(),decoration:BoxDecoration(color:n==0?colors.outlineVariant:colors.primary,borderRadius:BorderRadius.circular(3))),const SizedBox(height:5),Text(local.narrowWeekdays[(i+1)%7],style:theme.textTheme.bodySmall)]);}))])]);
    Widget recent() => Column(crossAxisAlignment:CrossAxisAlignment.start,children:[ForgeSection(title:s.recentWorkouts),if(history.isEmpty) Text(s.recentWorkoutsEmpty,style:theme.textTheme.bodySmall),for(final session in history.take(sizeOf('recent')=='large'?8:3)) ...[ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.fitness_center,size:20),title:Text(session.templateName??s.history),subtitle:Text(local.formatMediumDate(session.startedAt.toLocal())),trailing:const Icon(Icons.chevron_right,size:20),onTap:() async {await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>WorkoutRecordPage(workouts:workouts,session:session)));if(mounted)setState((){});}),const Divider()]]);
    final wellness=WellnessRepository(widget.database),day=WellnessRepository.dateKey(now);
    Future<void> openWellness(Widget page,String title)async{await Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>Scaffold(appBar:AppBar(title:Text(title)),body:SafeArea(child:page))));if(mounted)setState((){});}
    Widget metric(String key,String title,String unit,bool recovery){final value=wellness.metrics(day)[key];return ForgePanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(title,style:theme.textTheme.bodySmall),const SizedBox(height:8),Text(value==null?'—':'$value $unit',style:theme.textTheme.titleLarge),TextButton(onPressed:()=>openWellness(MetricsPage(database:widget.database,recovery:recovery),title),child:Text(tr(context,'View / log','查看／記錄')))]));}
    void openNutrition(String action)=>openWellness(NutritionPage(database:widget.database,initialAction:action),tr(context,'Nutrition','營養'));
    Widget record(){WorkoutSet? best;String? name;for(final h in history.take(30))for(final e in workouts.exercises(h.id)){if(e.measurement!=ExerciseMeasurement.loadReps)continue;for(final set in workouts.sets(e.id)){if(set.completed&&set.loadKg!=null&&set.repetitions!=null&&(best==null||set.loadKg!>best.loadKg!)){best=set;name=e.name;}}}return ForgePanel(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(tr(context,'Recent heaviest set','近期最重組'),style:theme.textTheme.bodySmall),const SizedBox(height:8),Text(best==null?'—':'${best.loadKg} kg',style:theme.textTheme.titleLarge),if(best!=null)Text('$name · ${best.repetitions} reps',style:theme.textTheme.bodySmall)]));}
    final widgets = <String,Widget Function()>{'calendar':calendar,'workout':workout,'weekly':weekly,'recent':recent,
      'nutrition':()=>NutritionCard(total:wellness.totals(day),targets:wellness.targets,onWizard:()=>openNutrition('wizard'),onManual:()=>openNutrition('manual'),onRecent:()=>openNutrition('recent')),
      'weight':()=>metric('weight',tr(context,'Body weight','體重'),'kg',false),'sleep':()=>metric('sleep',tr(context,'Sleep','睡眠'),'h',true),'pr':record};
    return Align(alignment:Alignment.topCenter,child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:720),child:ListView(padding:const EdgeInsets.fromLTRB(16,12,16,24),children:[
      ForgeHeading(title:s.overview,subtitle:local.formatFullDate(now),actions:[IconButton(tooltip:tr(context,'Customize dashboard','自訂首頁'),onPressed:()=>setState(()=>editing=!editing),icon:Icon(editing?Icons.check:Icons.dashboard_customize_outlined)),IconButton(tooltip:tr(context,'Settings','設定'),onPressed:() async { await widget.openSettings(); if (mounted) setState(() {}); },icon:const Icon(Icons.settings_outlined))]),const SizedBox(height:20),
      if(editing) ...[
        ForgeSection(title:tr(context,'Edit dashboard','編輯首頁')),
        Text(tr(context,'Drag the handle to reorder. Select a supported size.','拖曳把手調整順序，並選擇支援的尺寸。'),style:theme.textTheme.bodySmall),
        ReorderableListView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),buildDefaultDragHandles:false,itemCount:layout.length,onReorder:(oldIndex,newIndex){final next=[...layout];if(newIndex>oldIndex)newIndex--;next.insert(newIndex,next.removeAt(oldIndex));saveLayout(next);},itemBuilder:(ctx,i){final key=layout[i];return ListTile(key:ValueKey(key),contentPadding:EdgeInsets.zero,leading:ReorderableDragStartListener(index:i,child:const Icon(Icons.drag_handle)),title:Text(widgetName(key)),subtitle:Text(sizeOf(key)),trailing:Row(mainAxisSize:MainAxisSize.min,children:[PopupMenuButton<String>(tooltip:tr(context,'Resize','調整尺寸'),initialValue:sizeOf(key),onSelected:(size)=>saveSize(key,size),itemBuilder:(_)=>[for(final size in allowedSizes(key))PopupMenuItem(value:size,child:Text(size))]),IconButton(tooltip:s.remove,onPressed:()=>saveLayout(layout.where((x)=>x!=key).toList()),icon:const Icon(Icons.close))]));}),
        for(final key in available.where((k)=>!layout.contains(k))) OutlinedButton.icon(onPressed:()=>saveLayout([...layout,key]),icon:const Icon(Icons.add),label:Text(widgetName(key))),
        TextButton(onPressed:(){widget.database.setPreference(sizePref,'{}');setState(()=>sizes={});saveLayout([...defaults]);},child:Text(tr(context,'Reset layout','重設版面'))),const SizedBox(height:20),
      ],
      LayoutBuilder(builder:(ctx,b)=>Wrap(spacing:12,runSpacing:22,children:[for(final key in layout) SizedBox(width:sizeOf(key)=='small'&&b.maxWidth>=280&&MediaQuery.textScalerOf(ctx).scale(14)<=21?(b.maxWidth-12)/2:b.maxWidth,child:widgets[key]!())])),
      if(layout.isEmpty&&!editing) Center(child:TextButton(onPressed:()=>setState(()=>editing=true),child:Text(tr(context,'Add widgets','新增小工具')))),
    ])));
  }
}
