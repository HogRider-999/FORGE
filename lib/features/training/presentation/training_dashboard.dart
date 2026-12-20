import '../../../core/today_art.dart';
import 'exercise_picker.dart';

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
  const TrainingDashboard({
    super.key,
    required this.database,
    required this.openSettings,
    required this.openTraining,
  });
  final ForgeDatabase database;
  final Future<void> Function() openSettings;
  final Future<void> Function() openTraining;
  @override
  State<TrainingDashboard> createState() => _TrainingDashboardState();
}

class _TrainingDashboardState extends State<TrainingDashboard>
    with WidgetsBindingObserver {
  static const defaults = ['calendar', 'workout', 'weekly', 'recent'];
  static const available = [...defaults, 'nutrition', 'weight', 'sleep', 'pr'];
  static const preference = 'dashboard_widget_layout_v1';
  late List<String> layout;
  Map<String, String> sizes = {};
  static const sizePref = 'dashboard_widget_sizes_v1';
  List<String> allowedSizes(String key) =>
      ['weight', 'sleep', 'pr'].contains(key)
      ? ['small', 'wide']
      : ['calendar', 'nutrition'].contains(key)
      ? ['wide']
      : ['wide', 'large'];
  String sizeOf(String key) => sizes[key] ?? allowedSizes(key).first;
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
        if (decoded is List)
          layout = decoded
              .whereType<String>()
              .where(available.contains)
              .toSet()
              .toList();
      }
    } catch (_) {
      layout = [...defaults];
    }
    try {
      final raw = jsonDecode(widget.database.preference(sizePref) ?? '{}');
      if (raw is Map)
        for (final e in raw.entries) {
          if (e.key is String &&
              e.value is String &&
              available.contains(e.key) &&
              allowedSizes(e.key).contains(e.value))
            sizes[e.key as String] = e.value as String;
        }
    } catch (_) {}
    scheduleRefresh();
  }

  void saveSize(String key, String size) {
    if (!allowedSizes(key).contains(size)) return;
    final next = {...sizes, key: size};
    try {
      widget.database.setPreference(sizePref, jsonEncode(next));
      setState(() => sizes = next);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ForgeStrings.of(context).saveError)),
      );
    }
  }

  void scheduleRefresh() {
    midnight?.cancel();
    final now = DateTime.now();
    midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        if (mounted) {
          setState(() {});
          scheduleRefresh();
        }
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
      scheduleRefresh();
    }
  }

  @override
  void dispose() {
    midnight?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void saveLayout(List<String> next) {
    try {
      widget.database.setPreference(preference, jsonEncode(next));
      setState(() => layout = next);
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(ForgeStrings.of(context).saveError)),
      );
    }
  }

  String widgetName(String key) {
    final s = ForgeStrings.of(context);
    return switch (key) {
      'calendar' => s.calendar,
      'workout' => s.todayTraining,
      'weekly' => s.thisWeek,
      'nutrition' => tr(context, 'Nutrition', '營養'),
      'weight' => tr(context, 'Body weight', '體重'),
      'sleep' => tr(context, 'Sleep', '睡眠'),
      'pr' => tr(context, 'Recent PR', '近期紀錄'),
      _ => s.recentWorkouts,
    };
  }

  Future<void> train(
    String? templateId, {
    List<(String, String, int)> items = const [],
  }) async {
    if (opening) return;
    setState(() => opening = true);
    final s = ForgeStrings.of(context);
    try {
      final repo = WorkoutRepository(widget.database);
      if (repo.active() == null) {
        final id = const Uuid().v4();
        if (templateId == null && items.isNotEmpty) {
          ProgramRepository(widget.database).startFree(id, [
            for (final x in items) (x.$1, x.$3),
          ], DateTime.now());
        } else if (templateId == null) {
          repo.start(id, DateTime.now());
        } else {
          ProgramRepository(widget.database).startTemplate(
            id,
            templateId,
            DateTime.now(),
            overrides: {for (final x in items) x.$1: x.$3},
          );
        }
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              Scaffold(body: WorkoutPage(database: widget.database)),
        ),
      );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.workoutStartError)));
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  bool legacy = false;
  String t(String en, String zh) => tr(context, en, zh);
  Future<void> visit(Widget page, String title) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: page,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> choose() async {
    if (opening) return;
    final db = widget.database;
    final workouts = WorkoutRepository(db);
    if (workouts.active() != null) {
      await train(null);
      return;
    }
    final choice = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.calendar_month_outlined),
              title: Text(t('From program', '從課表選擇')),
              onTap: () => Navigator.pop(c, 1),
            ),
            ListTile(
              leading: const Icon(Icons.fitness_center),
              title: Text(t('Free workout', '自由訓練')),
              subtitle: Text(t('Choose exercises and sets', '自選動作和組數')),
              onTap: () => Navigator.pop(c, 2),
            ),
            ListTile(
              leading: const Icon(Icons.add),
              title: Text(t('Start empty', '直接開始空白訓練')),
              onTap: () => Navigator.pop(c, 3),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 3) {
      await train(null);
      return;
    }
    final programs = ProgramRepository(db);
    String? template;
    String title = t('Free workout', '自由訓練');
    final items = <(String, String, int)>[];
    if (choice == 1) {
      final options = [
        for (final p in programs.programs())
          for (final d in programs.templates(p.id)) (p.name, d),
      ];
      final chosen = await showModalBottomSheet<int>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final (i, x) in options.indexed)
                ListTile(
                  title: Text(x.$2.name),
                  subtitle: Text(x.$1),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(c, i),
                ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(t('Manage programs', '管理課表')),
                onTap: () => Navigator.pop(c, -1),
              ),
            ],
          ),
        ),
      );
      if (!mounted || chosen == null) return;
      if (chosen < 0) {
        await widget.openTraining();
        if (mounted) setState(() {});
        return;
      }
      final d = options[chosen].$2;
      template = d.id;
      title = d.name;
      for (final x in programs.templateExercises(d.id)) {
        items.add((x.id, x.name, x.targetSets));
      }
    } else {
      final selected = await pickExercises(
        context,
        exercises: ExerciseRepository(db).list(),
        recent: workouts.recentExerciseIds(),
      );
      if (!mounted || selected == null) return;
      for (final x in selected) {
        items.add((x.id, x.name, 1));
      }
    }
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('Add exercises first', '請先新增動作'))),
      );
      return;
    }
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: .78,
          child: StatefulBuilder(
            builder: (c, update) {
              void adjust(int i, int by) {
                final x = items[i];
                update(() => items[i] = (x.$1, x.$2, x.$3 + by));
              }

              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      title,
                      style: Theme.of(c).textTheme.titleLarge,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${items.length} ${t("exercises", "個動作")} · ${items.fold<int>(0, (sum, x) => sum + x.$3)} ${t("sets", "組")}',
                    ),
                    if (template != null)
                      Text(
                        t('Changes apply to this workout only.', '調整只套用到本次訓練。'),
                        style: Theme.of(c).textTheme.bodySmall,
                      ),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final (i, x) in items.indexed)
                            Row(
                              children: [
                                Expanded(child: Text(x.$2)),
                                IconButton(
                                  onPressed: x.$3 <= 1
                                      ? null
                                      : () => adjust(i, -1),
                                  icon: const Icon(Icons.remove),
                                ),
                                Text('${x.$3}'),
                                IconButton(
                                  onPressed: x.$3 >= 20
                                      ? null
                                      : () => adjust(i, 1),
                                  icon: const Icon(Icons.add),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: Text(ForgeStrings.of(c).startWorkout),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    if (mounted && ok == true) await train(template, items: items);
  }

  Future<void> weight(WellnessRepository repo, String day, num? old) async {
    var value = old?.toString() ?? '';
    final kg = await showDialog<double>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) {
          final n = double.tryParse(value.replaceAll(',', '.'));
          return AlertDialog(
            title: Text(t('Body weight', '體重')),
            content: TextFormField(
              initialValue: value,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(labelText: day, suffixText: 'kg'),
              onChanged: (v) => update(() => value = v),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(t('Cancel', '取消')),
              ),
              FilledButton(
                onPressed: n != null && n.isFinite && n >= 1 && n <= 500
                    ? () => Navigator.pop(c, n)
                    : null,
                child: Text(t('Save', '儲存')),
              ),
            ],
          );
        },
      ),
    );
    if (kg != null && mounted) {
      try {
        repo.saveMetrics(day, {'weight': kg});
        setState(() {});
      } catch (_) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ForgeStrings.of(context).saveError)),
        );
      }
    }
  }

  Widget today() {
    final db = widget.database, now = DateTime.now();
    final s = ForgeStrings.of(context),
        local = MaterialLocalizations.of(context);
    final repo = WellnessRepository(db),
        workouts = WorkoutRepository(db),
        programs = ProgramRepository(db);
    final day = WellnessRepository.dateKey(now), active = workouts.active();
    final kg = repo.metrics(day)['weight'] as num?;
    final total = repo.totals(day), target = repo.targets;
    final all = programs.programs();
    final account = LocalAccount(db).read();
    final current = all.where((p) => p.id == account['plan']).firstOrNull;
    final begin = DateTime.tryParse(account['start'] ?? '');
    final end = LocalAccount.lastDay(account['start'], account['weeks']);
    int serial(DateTime d) =>
        DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    final duration = begin == null || end == null
        ? 0
        : serial(end) - serial(begin) + 1;
    final progress = begin == null ? 0 : serial(now) - serial(begin) + 1;
    final goal = switch (account['goal']) {
      'bulk' => t('Bulk', '增肌'),
      'cut' => t('Cut', '減脂'),
      'maintain' => t('Maintain', '維持'),
      _ => '',
    };
    final programName =
        current?.name ??
        (account['plan'] == LocalAccount.free
            ? t('Free training', '自由訓練')
            : '');
    final slot = current == null ? null : programs.scheduledSlot(current, now);
    final scheduled = current == null
        ? null
        : programs
              .templates(current.id)
              .where((x) => x.id == slot?.templateId)
              .firstOrNull;
    final plan = scheduled == null
        ? <TemplateExercise>[]
        : programs.templateExercises(scheduled.id);
    final exercises = active == null
        ? <WorkoutExercise>[]
        : workouts.exercises(active.id);
    final sets = [for (final x in exercises) ...workouts.sets(x.id)];
    final theme = Theme.of(context), c = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final purple = dark ? const Color(0xffc1acff) : const Color(0xff6746ab);
    final small = theme.textTheme.bodySmall;
    SleepLogState? log;
    try {
      log = SleepLogRepository(db).read();
    } catch (_) {}
    final last = log?.sessions.firstOrNull;
    final yesterday = DateTime(now.year, now.month, now.day - 1);
    final anchor =
        last != null &&
            last.day == WellnessRepository.dateKey(yesterday) &&
            DateUtils.isSameDay(last.endedAt.toLocal(), now)
        ? yesterday
        : now;
    final days = List.generate(
      7,
      (i) => DateTime(anchor.year, anchor.month, anchor.day + i - 6),
    );
    double? hours(DateTime d) {
      final key = WellnessRepository.dateKey(d);
      final h = repo.metrics(key)['sleep'];
      if (h is num) return h.toDouble();
      final sessions = log?.sessions.where((x) => x.day == key);
      return sessions == null || sessions.isEmpty
          ? null
          : sessions.fold<double>(0, (a, b) => a + b.hours);
    }

    final nights = days.map(hours).toList();
    final mins = nights.last == null ? null : (nights.last! * 60).round();
    String time(DateTime d) =>
        local.formatTimeOfDay(TimeOfDay.fromDateTime(d.toLocal()));
    String number(num n) => n.toStringAsFixed(n.roundToDouble() == n ? 0 : 1);
    void nutrition([String? action]) {
      visit(
        NutritionPage(database: db, initialAction: action),
        t('Nutrition', '營養'),
      );
    }

    Widget card(
      int bg,
      VoidCallback tap,
      List<Widget> children, {
      bool ridge = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: dark ? Color(bg) : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(21),
          side: BorderSide(color: c.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tap,
          child: Stack(
            children: [
              if (ridge)
                const Positioned(
                  right: -22,
                  top: 0,
                  width: 224,
                  height: 133,
                  child: IgnorePointer(child: CustomPaint(painter: RidgeArt())),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    Widget label(IconData icon, String title, Color color, {Widget? action}) =>
        Row(
          children: [
            Icon(icon, color: color, size: 19),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            action ?? const Icon(Icons.chevron_right, size: 19),
          ],
        );
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t('Today', '今天'),
                          style: const TextStyle(
                            fontSize: 33,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.3,
                          ),
                        ),
                        Text(local.formatMediumDate(now), style: small),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => weight(repo, day, kg),
                    icon: const Icon(Icons.monitor_weight_outlined, size: 17),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    label: Text(
                      kg == null ? t('Weight', '體重') : '${number(kg)} kg',
                    ),
                  ),
                  PopupMenuButton<int>(
                    onSelected: (n) async {
                      if (n == 1) {
                        setState(() => legacy = true);
                      } else {
                        await widget.openSettings();
                        if (mounted) setState(() {});
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 1, child: Text(s.overview)),
                      PopupMenuItem(value: 2, child: Text(t('Settings', '設定'))),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              card(0xff191f15, choose, [
                label(Icons.fitness_center, s.training, c.primary),
                const SizedBox(height: 12),
                if (programName.isNotEmpty || goal.isNotEmpty)
                  Text(
                    [programName, goal].where((x) => x.isNotEmpty).join(' · '),
                    style: TextStyle(
                      color: c.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (begin != null || account['weeks']!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      if (begin != null)
                        Text(
                          '${t("Start", "開始")} ${account["start"]}',
                          style: small,
                        ),
                      if (end != null)
                        Text(
                          '${t("End", "結束")} ${WellnessRepository.dateKey(end)}',
                          style: small,
                        )
                      else if (account['weeks']!.isNotEmpty)
                        Text(
                          '${account["weeks"]} ${t("weeks", "週")}',
                          style: small,
                        ),
                    ],
                  ),
                  if (duration > 0) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: (progress / duration).clamp(0.0, 1.0).toDouble(),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      progress <= 0
                          ? t('Upcoming', '尚未開始')
                          : progress > duration
                          ? t('Completed', '已結束')
                          : '${t("Day", "天數")} $progress / $duration',
                      style: small,
                    ),
                  ],
                ],
                if (programName.isNotEmpty || goal.isNotEmpty || begin != null)
                  const SizedBox(height: 12),
                Text(
                  active != null
                      ? active.templateName ?? t('Free workout', '自由訓練')
                      : scheduled?.name ??
                            (slot?.isRest == true
                                ? s.restDay
                                : t('Choose a workout', '選擇訓練')),
                  style: const TextStyle(
                    fontSize: 27,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.8,
                  ),
                ),
                Text(
                  active != null
                      ? '${sets.where((x) => x.completed).length} / ${sets.length} ${t("sets completed", "組完成")}'
                      : plan.isEmpty
                      ? t('From program or free workout', '課表或自由訓練')
                      : '${plan.length} ${t("exercises", "個動作")} · ${plan.fold<int>(0, (a, x) => a + x.targetSets)} ${t("sets", "組")}',
                  style: small,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  onPressed: opening ? null : choose,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    active == null
                        ? t('Choose workout', '選擇訓練')
                        : s.resumeWorkout,
                  ),
                ),
              ], ridge: true),
              card(0xff181918, () => nutrition(), [
                label(
                  Icons.restaurant_outlined,
                  t('Nutrition', '營養'),
                  c.primary,
                  action: TextButton.icon(
                    onPressed: () => nutrition('manual'),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(t('Log food', '記錄食品')),
                  ),
                ),
                Text.rich(
                  TextSpan(
                    text: number(total.kcal),
                    style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                    children: [
                      TextSpan(
                        text: target == null
                            ? ' kcal'
                            : ' / ${number(target.kcal)} kcal',
                        style: small,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 13),
                Row(
                  children: [
                    for (final m in [
                      (
                        t('Protein', '蛋白質'),
                        total.protein,
                        target?.protein,
                        0xffb1ef45,
                      ),
                      (
                        t('Carbs', '碳水'),
                        total.carbs,
                        target?.carbs,
                        0xffefb966,
                      ),
                      (t('Fat', '脂肪'), total.fat, target?.fat, 0xff97baff),
                    ])
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.$1, style: small),
                              Text(
                                '${number(m.$2)} g',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 7),
                              LinearProgressIndicator(
                                value: (m.$3 ?? 0) <= 0
                                    ? 0
                                    : (m.$2 / m.$3!).clamp(0.0, 1.0).toDouble(),
                                color: Color(m.$4),
                                backgroundColor: c.outlineVariant,
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ]),
              card(
                0xff1b1b24,
                () => visit(
                  MetricsPage(database: db, recovery: true),
                  t('Sleep', '睡眠'),
                ),
                [
                  label(Icons.bedtime_outlined, t('Sleep', '睡眠'), purple),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              log?.startedAt != null
                                  ? t('Sleeping', '計時中')
                                  : mins == null
                                  ? '—'
                                  : '${mins ~/ 60} h ${mins % 60} min',
                              style: const TextStyle(
                                fontSize: 25,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              log?.startedAt != null
                                  ? time(log!.startedAt!)
                                  : last != null &&
                                        last.day ==
                                            WellnessRepository.dateKey(anchor)
                                  ? '${time(last.startedAt)} – ${time(last.endedAt)}'
                                  : local.formatMediumDate(anchor),
                              style: small,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 110,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final (i, h) in nights.indexed)
                              Expanded(
                                child: Column(
                                  children: [
                                    Container(
                                      height: h == null
                                          ? 3
                                          : (h * 4.5)
                                                .clamp(3.0, 48.0)
                                                .toDouble(),
                                      width: 9,
                                      decoration: BoxDecoration(
                                        color: purple.withValues(
                                          alpha: i == 6 ? 1.0 : .45,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    FittedBox(
                                      child: Text(
                                        local.narrowWeekdays[days[i].weekday %
                                            7],
                                        style: small,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!legacy) return today();
    final s = ForgeStrings.of(context),
        theme = Theme.of(context),
        colors = theme.colorScheme;
    final now = DateTime.now(), local = MaterialLocalizations.of(context);
    final workouts = WorkoutRepository(widget.database),
        programs = ProgramRepository(widget.database);
    final active = workouts.active(),
        history = workouts.history(),
        week = workouts.weekTotals(now);
    final all = programs.programs();
    final current = all
        .where((p) => p.id == LocalAccount(widget.database).selected)
        .firstOrNull;
    final slot = current == null ? null : programs.scheduledSlot(current, now);
    final scheduled = current == null
        ? null
        : programs
              .templates(current.id)
              .where((t) => t.id == slot?.templateId)
              .firstOrNull;
    final monday = DateTime(now.year, now.month, now.day - now.weekday + 1);
    Widget calendar() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ForgeSection(title: local.formatMonthYear(now)),
        const SizedBox(height: 4),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Builder(
                  builder: (context) {
                    final date = DateTime(
                      monday.year,
                      monday.month,
                      monday.day + i,
                    );
                    final today = DateUtils.isSameDay(now, date),
                        trained = history.any(
                          (x) =>
                              DateUtils.isSameDay(x.startedAt.toLocal(), date),
                        );
                    return Column(
                      children: [
                        Text(
                          local.narrowWeekdays[(i + 1) % 7],
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 5),
                        Container(
                          width: 34,
                          height: 36,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: today ? colors.primary : Colors.transparent,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${date.day}',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: today
                                  ? colors.onPrimary
                                  : colors.onSurface,
                            ),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Container(
                          width: 5,
                          height: 5,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: trained
                                ? colors.primary
                                : colors.outlineVariant,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ],
    );
    Widget workout() => ForgePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  active != null ? s.activeTraining : s.todayTraining,
                  style: theme.textTheme.bodySmall,
                ),
              ),
              Icon(Icons.fitness_center, size: 18, color: colors.primary),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            active?.templateName ??
                (active != null
                    ? s.activeTraining
                    : scheduled?.name ??
                          (slot?.isRest == true
                              ? s.restDay
                              : tr(context, 'Ready to train?', '準備訓練？'))),
            style: theme.textTheme.titleLarge,
          ),
          if (active != null) ...[
            const SizedBox(height: 4),
            Text(
              '${s.started} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(active.startedAt.toLocal()))}',
              style: theme.textTheme.bodySmall,
            ),
          ] else if (scheduled != null) ...[
            const SizedBox(height: 5),
            Text(
              '${programs.templateExercises(scheduled.id).length} ${s.exercises.toLowerCase()}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            for (final item
                in programs
                    .templateExercises(scheduled.id)
                    .take(sizeOf('workout') == 'large' ? 999 : 3))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(child: Text(item.name)),
                    Text(
                      '${item.targetSets}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: opening ? null : () => train(scheduled?.id),
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: Text(
                active == null
                    ? (scheduled == null ? s.startEmptyWorkout : s.startWorkout)
                    : s.resumeWorkout,
              ),
            ),
          ),
          if (active == null && scheduled == null)
            Center(
              child: TextButton(
                onPressed: () async {
                  await widget.openTraining();
                  if (mounted) setState(() {});
                },
                child: Text(s.programs),
              ),
            ),
        ],
      ),
    );
    Widget weekly() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ForgeSection(title: s.thisWeek),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final m in [
              (week.sessions, s.finishedSessions),
              (week.sets, s.finishedSets),
              (week.minutes, s.minutes),
            ])
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${m.$1}', style: theme.textTheme.headlineMedium),
                    Text(m.$2, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: Builder(
                  builder: (context) {
                    final day = DateTime(
                      monday.year,
                      monday.month,
                      monday.day + i,
                    );
                    final n = history
                        .where(
                          (x) =>
                              DateUtils.isSameDay(x.startedAt.toLocal(), day),
                        )
                        .length;
                    return Column(
                      children: [
                        Container(
                          width: 18,
                          height: n == 0
                              ? 3
                              : (12 + n * 8)
                                    .clamp(
                                      3,
                                      sizeOf('weekly') == 'large' ? 80 : 48,
                                    )
                                    .toDouble(),
                          decoration: BoxDecoration(
                            color: n == 0
                                ? colors.outlineVariant
                                : colors.primary,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          local.narrowWeekdays[(i + 1) % 7],
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ],
    );
    Widget recent() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ForgeSection(title: s.recentWorkouts),
        if (history.isEmpty)
          Text(s.recentWorkoutsEmpty, style: theme.textTheme.bodySmall),
        for (final session in history.take(
          sizeOf('recent') == 'large' ? 8 : 3,
        )) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.fitness_center, size: 20),
            title: Text(session.templateName ?? s.history),
            subtitle: Text(local.formatMediumDate(session.startedAt.toLocal())),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      WorkoutRecordPage(workouts: workouts, session: session),
                ),
              );
              if (mounted) setState(() {});
            },
          ),
          const Divider(),
        ],
      ],
    );
    final wellness = WellnessRepository(widget.database),
        day = WellnessRepository.dateKey(now);
    Future<void> openWellness(Widget page, String title) async {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(title)),
            body: SafeArea(child: page),
          ),
        ),
      );
      if (mounted) setState(() {});
    }

    Widget metric(String key, String title, String unit, bool recovery) {
      final value = wellness.metrics(day)[key];
      return ForgePanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Text(
              value == null ? '—' : '$value $unit',
              style: theme.textTheme.titleLarge,
            ),
            TextButton(
              onPressed: () => openWellness(
                MetricsPage(database: widget.database, recovery: recovery),
                title,
              ),
              child: Text(tr(context, 'View / log', '查看／記錄')),
            ),
          ],
        ),
      );
    }

    void openNutrition(String action) => openWellness(
      NutritionPage(database: widget.database, initialAction: action),
      tr(context, 'Nutrition', '營養'),
    );
    Widget record() {
      WorkoutSet? best;
      String? name;
      for (final h in history.take(30))
        for (final e in workouts.exercises(h.id)) {
          if (e.measurement != ExerciseMeasurement.loadReps) continue;
          for (final set in workouts.sets(e.id)) {
            if (set.completed &&
                set.loadKg != null &&
                set.repetitions != null &&
                (best == null || set.loadKg! > best.loadKg!)) {
              best = set;
              name = e.name;
            }
          }
        }
      return ForgePanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(context, 'Recent heaviest set', '近期最重組'),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Text(
              best == null ? '—' : '${best.loadKg} kg',
              style: theme.textTheme.titleLarge,
            ),
            if (best != null)
              Text(
                '$name · ${best.repetitions} reps',
                style: theme.textTheme.bodySmall,
              ),
          ],
        ),
      );
    }

    final widgets = <String, Widget Function()>{
      'calendar': calendar,
      'workout': workout,
      'weekly': weekly,
      'recent': recent,
      'nutrition': () => NutritionCard(
        total: wellness.totals(day),
        targets: wellness.targets,
        onWizard: () => openNutrition('wizard'),
        onManual: () => openNutrition('manual'),
        onRecent: () => openNutrition('recent'),
      ),
      'weight': () =>
          metric('weight', tr(context, 'Body weight', '體重'), 'kg', false),
      'sleep': () => metric('sleep', tr(context, 'Sleep', '睡眠'), 'h', true),
      'pr': record,
    };
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => legacy = false),
                icon: const Icon(Icons.arrow_back),
                label: Text(t("Today", "今天")),
              ),
            ),
            ForgeHeading(
              title: s.overview,
              subtitle: local.formatFullDate(now),
              actions: [
                IconButton(
                  tooltip: tr(context, 'Customize dashboard', '自訂首頁'),
                  onPressed: () => setState(() => editing = !editing),
                  icon: Icon(
                    editing ? Icons.check : Icons.dashboard_customize_outlined,
                  ),
                ),
                IconButton(
                  tooltip: tr(context, 'Settings', '設定'),
                  onPressed: () async {
                    await widget.openSettings();
                    if (mounted) setState(() {});
                  },
                  icon: const Icon(Icons.settings_outlined),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (editing) ...[
              ForgeSection(title: tr(context, 'Edit dashboard', '編輯首頁')),
              Text(
                tr(
                  context,
                  'Drag the handle to reorder. Select a supported size.',
                  '拖曳把手調整順序，並選擇支援的尺寸。',
                ),
                style: theme.textTheme.bodySmall,
              ),
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: layout.length,
                onReorder: (oldIndex, newIndex) {
                  final next = [...layout];
                  if (newIndex > oldIndex) newIndex--;
                  next.insert(newIndex, next.removeAt(oldIndex));
                  saveLayout(next);
                },
                itemBuilder: (ctx, i) {
                  final key = layout[i];
                  return ListTile(
                    key: ValueKey(key),
                    contentPadding: EdgeInsets.zero,
                    leading: ReorderableDragStartListener(
                      index: i,
                      child: const Icon(Icons.drag_handle),
                    ),
                    title: Text(widgetName(key)),
                    subtitle: Text(sizeOf(key)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PopupMenuButton<String>(
                          tooltip: tr(context, 'Resize', '調整尺寸'),
                          initialValue: sizeOf(key),
                          onSelected: (size) => saveSize(key, size),
                          itemBuilder: (_) => [
                            for (final size in allowedSizes(key))
                              PopupMenuItem(value: size, child: Text(size)),
                          ],
                        ),
                        IconButton(
                          tooltip: s.remove,
                          onPressed: () => saveLayout(
                            layout.where((x) => x != key).toList(),
                          ),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  );
                },
              ),
              for (final key in available.where((k) => !layout.contains(k)))
                OutlinedButton.icon(
                  onPressed: () => saveLayout([...layout, key]),
                  icon: const Icon(Icons.add),
                  label: Text(widgetName(key)),
                ),
              TextButton(
                onPressed: () {
                  widget.database.setPreference(sizePref, '{}');
                  setState(() => sizes = {});
                  saveLayout([...defaults]);
                },
                child: Text(tr(context, 'Reset layout', '重設版面')),
              ),
              const SizedBox(height: 20),
            ],
            LayoutBuilder(
              builder: (ctx, b) => Wrap(
                spacing: 12,
                runSpacing: 22,
                children: [
                  for (final key in layout)
                    SizedBox(
                      width: sizeOf(key) == 'small' && b.maxWidth >= 280
                          ? (b.maxWidth - 12) / 2
                          : b.maxWidth,
                      child: widgets[key]!(),
                    ),
                ],
              ),
            ),
            if (layout.isEmpty && !editing)
              Center(
                child: TextButton(
                  onPressed: () => setState(() => editing = true),
                  child: Text(tr(context, 'Add widgets', '新增小工具')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
