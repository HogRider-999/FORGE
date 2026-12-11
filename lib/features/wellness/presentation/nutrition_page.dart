import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';
import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';

String _n(num v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

class NutritionCard extends StatelessWidget {
  const NutritionCard({super.key, required this.total, this.targets, required this.onWizard, required this.onManual, this.onRecent});
  final NutritionTargets total;
  final NutritionTargets? targets;
  final VoidCallback onWizard, onManual;
  final VoidCallback? onRecent;
  @override
  Widget build(BuildContext context) {
    final theme=Theme.of(context), c=theme.colorScheme;
    final target=targets;
    final remaining=target==null?null:target.kcal-total.kcal;
    return ForgePanel(child:LayoutBuilder(builder:(context,constraints){
      final compact=constraints.maxWidth<260||MediaQuery.textScalerOf(context).scale(14)>20;
      final macros=[
        (tr(context,'Protein','蛋白質'),total.protein,target?.protein,const Color(0xff60a5fa)),
        (tr(context,'Carbs','碳水'),total.carbs,target?.carbs,const Color(0xfff87171)),
        (tr(context,'Fat','脂肪'),total.fat,target?.fat,const Color(0xffeacc55)),
      ];
      Widget macroBox(({String label,double val,double? tgt,Color color}) m)=>Container(
        padding:const EdgeInsets.all(9),
        decoration:BoxDecoration(color:m.color.withValues(alpha:.08),borderRadius:BorderRadius.circular(12),border:Border.all(color:m.color.withValues(alpha:.25))),
        child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(m.label,style:theme.textTheme.bodySmall,maxLines:1,overflow:TextOverflow.ellipsis),
          const SizedBox(height:5),
          FittedBox(fit:BoxFit.scaleDown,alignment:AlignmentDirectional.centerStart,child:Text('${_n(m.val)} g',style:theme.textTheme.titleMedium?.copyWith(color:theme.brightness==Brightness.dark?m.color:c.onSurface))),
          Text(m.tgt==null?'—':'/ ${_n(m.tgt!)} g',style:theme.textTheme.bodySmall),
          const SizedBox(height:7),
          LinearProgressIndicator(value:m.tgt==null||m.tgt==0?0:(m.val/m.tgt!).clamp(0.0,1.0).toDouble(),color:m.color,backgroundColor:c.outlineVariant,borderRadius:BorderRadius.circular(3)),
        ]),
      );
      return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Wrap(alignment:WrapAlignment.spaceBetween,crossAxisAlignment:WrapCrossAlignment.center,spacing:8,runSpacing:4,children:[
          Text(tr(context,'Nutrition','營養'),style:theme.textTheme.titleMedium),
          TextButton.icon(onPressed:onWizard,icon:const Icon(Icons.auto_awesome,size:17),label:const Text('TDEE Wizard')),
        ]),
        const SizedBox(height:12),
        Row(children:[
          SizedBox(width:106,height:106,child:Stack(alignment:Alignment.center,children:[
            SizedBox.expand(child:CircularProgressIndicator(value:target==null?0:(total.kcal/target.kcal).clamp(0.0,1.0).toDouble(),strokeWidth:7,backgroundColor:c.outlineVariant)),
            Padding(padding:const EdgeInsets.all(12),child:FittedBox(fit:BoxFit.scaleDown,child:Column(mainAxisSize:MainAxisSize.min,children:[Text(_n(total.kcal),style:theme.textTheme.titleLarge),Text('kcal',style:theme.textTheme.bodySmall)]))),
          ])),
          const SizedBox(width:16),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(tr(context,'DAILY TARGET','每日目標'),style:theme.textTheme.bodySmall),
            const SizedBox(height:4),
            Text(target==null?'—':'${_n(target.kcal)} kcal',style:theme.textTheme.titleLarge),
            const SizedBox(height:6),
            Text(remaining==null?tr(context,'Set your target','設定目標'):remaining>=0?'${_n(remaining)} ${tr(context,'kcal left','kcal 剩餘')}':'${_n(-remaining)} ${tr(context,'kcal over','kcal 超出')}',style:TextStyle(color:c.primary)),
          ])),
        ]),
        const SizedBox(height:20),
        if(compact) Wrap(spacing:8,runSpacing:8,children:[for(final m in macros)SizedBox(width:constraints.maxWidth,child:macroBox((label:m.$1,val:m.$2,tgt:m.$3,color:m.$4)))])
        else Row(children:[for(final m in macros.indexed)...[if(m.$1>0)const SizedBox(width:8),Expanded(child:macroBox((label:m.$2.$1,val:m.$2.$2,tgt:m.$2.$3,color:m.$2.$4)))]]),
        const SizedBox(height:14),
        if(compact) Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          if(onRecent!=null)...[OutlinedButton.icon(onPressed:onRecent,icon:const Icon(Icons.history,size:18),label:Text(tr(context,'Recent','最近'))),const SizedBox(height:8)],
          OutlinedButton.icon(onPressed:onManual,icon:const Icon(Icons.add_circle_outline,size:18),label:Text(tr(context,'Manual','手動新增'))),
        ])
        else Row(children:[
          if(onRecent!=null)...[Expanded(child:OutlinedButton.icon(onPressed:onRecent,icon:const Icon(Icons.history,size:18),label:Text(tr(context,'Recent','最近')))),const SizedBox(width:8)],
          Expanded(child:OutlinedButton.icon(onPressed:onManual,icon:const Icon(Icons.add_circle_outline,size:18),label:Text(tr(context,'Manual','手動新增')))),
        ]),
      ]);
    }));
  }
}

class NutritionPage extends StatefulWidget {
  const NutritionPage({super.key,required this.database,this.initialAction});
  final String? initialAction;
  final ForgeDatabase database;
  @override State<NutritionPage> createState()=>_NutritionPageState();
}
class _NutritionPageState extends State<NutritionPage> {
  late final WellnessRepository repo=WellnessRepository(widget.database);
  DateTime date=DateTime.now();
  @override void initState(){super.initState();if(widget.initialAction!=null)WidgetsBinding.instance.addPostFrameCallback((_){if(!mounted)return;if(widget.initialAction=='wizard')_targets(wizard:true);if(widget.initialAction=='manual')_edit();if(widget.initialAction=='recent')_recent();});}
  String get day=>WellnessRepository.dateKey(date);
  Future<void> _edit([FoodEntry? existing]) async {
    final result=await showDialog<FoodEntry>(context:context,builder:(_)=>_FoodDialog(day:day,existing:existing));
    if(!mounted||result==null)return;
    _save(()=>repo.saveFood(result));
  }
  Future<void> _recent() async {
    final entries=repo.recentFoods();
    final chosen=await showDialog<FoodEntry>(context:context,builder:(_)=>_RecentFoodDialog(entries:entries));
    if(!mounted||chosen==null)return;
    final copy=FoodEntry(id:const Uuid().v4(),day:day,meal:chosen.meal,name:chosen.name,kcal:chosen.kcal,protein:chosen.protein,carbs:chosen.carbs,fat:chosen.fat);
    final result=await showDialog<FoodEntry>(context:context,builder:(_)=>_FoodDialog(day:day,existing:copy,isCopy:true));
    if(mounted&&result!=null)_save(()=>repo.saveFood(result));
  }
  Future<void> _copyDay() async {
    final from=await showDatePicker(context:context,initialDate:date.subtract(const Duration(days:1)),firstDate:DateTime(date.year-10),lastDate:DateTime(date.year+1));
    if(!mounted||from==null)return;
    final source=WellnessRepository.dateKey(from);
    if(source==day)return;
    final entries=repo.foods(source);
    if(entries.isEmpty){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr(context,'No foods on the selected date.','選擇的日期沒有食品紀錄。'))));return;}
    final meal=await showDialog<String>(context:context,builder:(ctx)=>SimpleDialog(title:Text(tr(ctx,'Copy which meals?','複製哪些餐點？')),children:[
      SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,'all'),child:Text('${tr(ctx,'All meals','全部餐點')} · ${entries.length}')),
      for(final m in WellnessRepository.meals)if(entries.any((f)=>f.meal==m))SimpleDialogOption(onPressed:()=>Navigator.pop(ctx,m),child:Text('$m · ${entries.where((f)=>f.meal==m).length}')),
    ]));
    if(!mounted||meal==null)return;
    final count=entries.where((f)=>meal=='all'||meal==f.meal).length;
    final confirm=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(tr(ctx,'Add copied food entries?','新增複製的食品紀錄？')),content:Text('$source → $day · $count ${tr(ctx,'entries; existing entries will remain.','筆；保留原有紀錄。')}'),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr(ctx,'Cancel','取消'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr(ctx,'Copy','複製')))]));
    if(mounted&&confirm==true)_save(()=>repo.copyDay(source,day,meal:meal=='all'?null:meal));
  }
  void _save(VoidCallback action){try{action();setState((){});}catch(_){ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(tr(context,'Could not save. Check the values.','無法儲存，請檢查數值。'))));}}
  Future<void> _targets({bool wizard=false})async{
    NutritionTargets? initial=repo.targets;
    if(wizard){initial=await showDialog<NutritionTargets>(context:context,builder:(_)=>const _TdeeWizard());if(!mounted||initial==null)return;}
    final target=await showDialog<NutritionTargets>(context:context,builder:(_)=>_TargetsDialog(initial:initial));
    if(!mounted||target==null)return;_save(()=>repo.saveTargets(target));
  }
  Future<void> _delete(FoodEntry food)async{
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(title:Text(tr(ctx,'Delete food?','刪除食品？')),content:Text(food.name),actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(tr(ctx,'Cancel','取消'))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(tr(ctx,'Delete','刪除')))]));
    if(mounted&&ok==true)_save(()=>repo.deleteFood(food.id));
  }
  @override Widget build(BuildContext context){final foods=repo.foods(day),theme=Theme.of(context);
    return Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:720),child:ListView(padding:const EdgeInsets.all(16),children:[
      ForgeHeading(title:tr(context,'Daily nutrition','每日營養'),actions:[IconButton(tooltip:tr(context,'Targets','目標'),onPressed:()=>_targets(),icon:const Icon(Icons.tune))]),
      Row(children:[IconButton(tooltip:tr(context,'Previous day','前一天'),onPressed:()=>setState(()=>date=DateTime(date.year,date.month,date.day-1)),icon:const Icon(Icons.chevron_left)),Expanded(child:Text(MaterialLocalizations.of(context).formatMediumDate(date),textAlign:TextAlign.center)),IconButton(tooltip:tr(context,'Next day','後一天'),onPressed:()=>setState(()=>date=DateTime(date.year,date.month,date.day+1)),icon:const Icon(Icons.chevron_right))]),
      const SizedBox(height:8),NutritionCard(total:repo.totals(day),targets:repo.targets,onWizard:()=>_targets(wizard:true),onManual:()=>_edit(),onRecent:_recent),const SizedBox(height:24),ForgeSection(title:tr(context,'Food log','飲食紀錄'),action:TextButton.icon(onPressed:_copyDay,icon:const Icon(Icons.copy_outlined,size:16),label:Text(tr(context,'Copy meals','複製餐點')))),
      if(foods.isEmpty)Text(tr(context,'No food logged for this day. Add your first food.','這天尚無飲食紀錄，請新增食品。'),style:theme.textTheme.bodySmall),
      for(final meal in WellnessRepository.meals)if(foods.any((f)=>f.meal==meal)) ...[const SizedBox(height:12),ForgeSection(title:meal),for(final f in foods.where((f)=>f.meal==meal))...[
        ListTile(contentPadding:EdgeInsets.zero,title:Text(f.name),subtitle:Text('P ${_n(f.protein)} g · C ${_n(f.carbs)} g · F ${_n(f.fat)} g'),trailing:Row(mainAxisSize:MainAxisSize.min,children:[Text('${_n(f.kcal)} kcal'),IconButton(tooltip:tr(context,'Delete','刪除'),icon:const Icon(Icons.delete_outline,size:20),onPressed:()=>_delete(f))]),onTap:()=>_edit(f)),const Divider()]],
      const SizedBox(height:24),ForgeSection(title:tr(context,'Calorie trend','熱量趨勢')),
      ForgeTrendCard(points:repo.calorieHistory(day),unit:'kcal',description:tr(context,'Last 30 days · logged days only','近 30 日 · 僅已紀錄日期')),
    ])));}
}

class _RecentFoodDialog extends StatefulWidget {
  const _RecentFoodDialog({required this.entries});
  final List<FoodEntry> entries;
  @override State<_RecentFoodDialog> createState()=>_RecentFoodDialogState();
}
class _RecentFoodDialogState extends State<_RecentFoodDialog>{
  String query='';
  @override Widget build(BuildContext context){
    final matches=widget.entries.where((f)=>f.name.toLowerCase().contains(query.trim().toLowerCase())).toList();
    return AlertDialog(title:Text(tr(context,'Recent foods','最近食品')),content:SizedBox(width:440,height:math.min(360.0,MediaQuery.sizeOf(context).height*.55),child:Column(mainAxisSize:MainAxisSize.min,children:[
      TextField(decoration:InputDecoration(hintText:tr(context,'Search logged foods','搜尋已紀錄食品'),prefixIcon:const Icon(Icons.search)),onChanged:(v)=>setState(()=>query=v)),
      const SizedBox(height:8),Flexible(child:ListView(shrinkWrap:true,children:[
        if(matches.isEmpty)Padding(padding:const EdgeInsets.all(12),child:Text(tr(context,'No matching foods. Log food manually first.','沒有符合食品，請先手動新增。'))),
        for(final f in matches)ListTile(contentPadding:EdgeInsets.zero,title:Text(f.name),subtitle:Text('${_n(f.kcal)} kcal · P ${_n(f.protein)} g'),onTap:()=>Navigator.pop(context,f),trailing:const Icon(Icons.chevron_right))]))
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:Text(tr(context,'Cancel','取消')))]);
  }
}

class _FoodDialog extends StatefulWidget {
  const _FoodDialog({required this.day,this.existing,this.isCopy=false});final String day;final FoodEntry? existing;final bool isCopy;
  @override State<_FoodDialog> createState()=>_FoodDialogState();
}
class _FoodDialogState extends State<_FoodDialog>{
  final form=GlobalKey<FormState>();late final name=TextEditingController(text:widget.existing?.name??'');
  late final values=[widget.existing?.kcal,widget.existing?.protein,widget.existing?.carbs,widget.existing?.fat].map((v)=>TextEditingController(text:v==null?'':_n(v))).toList();
  late String meal=widget.existing?.meal??'Breakfast';
  @override void dispose(){name.dispose();for(final c in values)c.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>AlertDialog(title:Text(tr(context,widget.existing==null||widget.isCopy?'Add food':'Edit food',widget.existing==null||widget.isCopy?'新增食品':'編輯食品')),content:Form(key:form,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextFormField(controller:name,decoration:InputDecoration(labelText:tr(context,'Food name','食品名稱')),validator:(v)=>v==null||v.trim().isEmpty?tr(context,'Required','必填'):null),const SizedBox(height:12),
    DropdownButtonFormField<String>(initialValue:meal,isExpanded:true,decoration:InputDecoration(labelText:tr(context,'Meal','餐別')),items:WellnessRepository.meals.map((m)=>DropdownMenuItem(value:m,child:Text(m))).toList(),onChanged:(v){if(v!=null)setState(()=>meal=v);}),
    if(widget.isCopy)Padding(padding:const EdgeInsets.only(top:12),child:Wrap(spacing:8,children:[for(final multiplier in [0.5,1.0,1.5,2.0])ActionChip(label:Text('× $multiplier'),onPressed:(){final original=widget.existing!;final amounts=[original.kcal,original.protein,original.carbs,original.fat];for(var i=0;i<values.length;i++)values[i].text=(amounts[i]*multiplier).toStringAsFixed(2);})])),
    for(final item in ['Calories (kcal)' ,'Protein (g)','Carbs (g)','Fat (g)'].indexed)Padding(padding:const EdgeInsets.only(top:12),child:TextFormField(controller:values[item.$1],keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:item.$2),validator:(v){final x=double.tryParse(v??'');return x==null||!x.isFinite||x<0||x>(item.$1==0?100000:10000)?tr(context,'Invalid number','數值無效'):null;})),
  ]))),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:Text(tr(context,'Cancel','取消'))),FilledButton(onPressed:(){if(!form.currentState!.validate())return;final n=values.map((c)=>double.parse(c.text)).toList();Navigator.pop(context,FoodEntry(id:widget.existing?.id??const Uuid().v4(),day:widget.day,meal:meal,name:name.text,kcal:n[0],protein:n[1],carbs:n[2],fat:n[3]));},child:Text(tr(context,'Save','儲存')))]);
}

class _TargetsDialog extends StatefulWidget {const _TargetsDialog({this.initial});final NutritionTargets? initial;@override State<_TargetsDialog> createState()=>_TargetsDialogState();}
class _TargetsDialogState extends State<_TargetsDialog>{
  final form=GlobalKey<FormState>();late final fields=[widget.initial?.kcal,widget.initial?.protein,widget.initial?.carbs,widget.initial?.fat].map((v)=>TextEditingController(text:v==null?'':_n(v))).toList();
  @override void dispose(){for(final f in fields)f.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>AlertDialog(title:Text(tr(context,'Review & apply targets','確認並套用目標')),content:Form(key:form,child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[Text(tr(context,'Review these estimates or enter your own targets. Nothing changes until you apply.','確認估算結果或自行輸入目標，按下套用前不會變更。')),for(final x in ['Energy (kcal)','Protein (g)','Carbs (g)','Fat (g)'].indexed)Padding(padding:const EdgeInsets.only(top:12),child:TextFormField(controller:fields[x.$1],keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:x.$2),validator:(v){final n=double.tryParse(v??'');return n==null||!n.isFinite||n<0||(x.$1==0?(n<=0||n>20000):n>2000)?tr(context,'Invalid target','目標無效'):null;}))]))),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:Text(tr(context,'Cancel','取消'))),FilledButton(onPressed:(){if(!form.currentState!.validate())return;final v=fields.map((f)=>double.parse(f.text)).toList();Navigator.pop(context,NutritionTargets(v[0],v[1],v[2],v[3]));},child:Text(tr(context,'Apply','套用')))]);
}

class _TdeeWizard extends StatefulWidget {const _TdeeWizard();@override State<_TdeeWizard> createState()=>_TdeeWizardState();}
class _TdeeWizardState extends State<_TdeeWizard>{
  final kg=TextEditingController(),cm=TextEditingController(),age=TextEditingController();int step=0;bool male=true;double activity=1.2,adjustment=0;String? error;
  @override void dispose(){kg.dispose();cm.dispose();age.dispose();super.dispose();}
  void next(){setState(()=>error=null);if(step==0){final w=double.tryParse(kg.text),h=double.tryParse(cm.text),a=int.tryParse(age.text);if(w==null||h==null||a==null||!w.isFinite||!h.isFinite||w<25||w>350||h<100||h>250||a<18||a>100){setState(()=>error=tr(context,'Enter valid adult measurements (age 18–100).','請輸入有效的成人資料（18–100 歲）。'));return;}}if(step<2){setState(()=>step++);return;}try{Navigator.pop(context,NutritionTargets.estimate(kg:double.parse(kg.text),cm:double.parse(cm.text),age:int.parse(age.text),male:male,activity:activity,adjustment:adjustment));}catch(_){setState(()=>error=tr(context,'This estimate is unsuitable. Use a manual target instead.','此估算不適用，請改用手動目標。'));}}
  @override Widget build(BuildContext context)=>AlertDialog(title:Text('TDEE · ${step+1}/3'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
    if(step==0)...[Text(tr(context,'Body information','身體資料')),for(final f in [(kg,'Weight (kg)'),(cm,'Height (cm)'),(age,'Age')])Padding(padding:const EdgeInsets.only(top:10),child:TextField(controller:f.$1,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:f.$2))),const SizedBox(height:12),DropdownButtonFormField<bool>(initialValue:male,isExpanded:true,decoration:InputDecoration(labelText:tr(context,'Equation sex parameter','公式性別參數')),items:const [DropdownMenuItem(value:true,child:Text('Male')),DropdownMenuItem(value:false,child:Text('Female'))],onChanged:(v){if(v!=null)setState(()=>male=v);})],
    if(step==1)...[Text(tr(context,'Typical overall activity','日常總活動量')),for(final x in [(1.2,'Sedentary'),(1.375,'Light'),(1.55,'Moderate'),(1.725,'Very active'),(1.9,'Extra active')])ListTile(contentPadding:EdgeInsets.zero,title:Text(x.$2),trailing:Icon(activity==x.$1?Icons.check_circle:Icons.circle_outlined),onTap:()=>setState(()=>activity=x.$1))],
    if(step==2)...[Text(tr(context,'Goal','目標')),for(final x in [(-250.0,'Cut · −250 kcal'),(0.0,'Maintenance'),(250.0,'Bulk · +250 kcal')])ListTile(contentPadding:EdgeInsets.zero,title:Text(x.$2),trailing:Icon(adjustment==x.$1?Icons.check_circle:Icons.circle_outlined),onTap:()=>setState(()=>adjustment=x.$1)),Text(tr(context,'Mifflin–St Jeor estimate × activity. Macro defaults: 1.6 g protein/kg, 25% energy from fat, remaining energy from carbohydrate. Estimates are not measured needs. Review and adjust before applying.','Mifflin–St Jeor 估算乘以活動係數；蛋白質 1.6 g/kg、脂肪 25% 熱量，其餘為碳水。僅為估算，請確認並調整後再套用。'))],
    if(error!=null)Padding(padding:const EdgeInsets.only(top:12),child:Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)))
  ])),actions:[TextButton(onPressed:()=>step==0?Navigator.pop(context):setState(()=>step--),child:Text(step==0?tr(context,'Cancel','取消'):tr(context,'Back','返回'))),FilledButton(onPressed:next,child:Text(step==2?tr(context,'Review estimate','檢視估算'):tr(context,'Next','下一步')))]);
}
