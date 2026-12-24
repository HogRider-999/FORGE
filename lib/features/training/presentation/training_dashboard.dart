import 'equipment_icon.dart';
import '../../wellness/data/weekly_plan.dart';
import '../../../core/today_art.dart';
import 'exercise_picker.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/strings.dart';
import '../../../core/forge_components.dart';
import '../../../core/profile_avatar.dart';
import '../../../infrastructure/forge_database.dart';
import 'workout_page.dart';
import '../../wellness/presentation/nutrition_page.dart';
import '../../wellness/presentation/metrics_page.dart';

/// "1 set" / "3 sets" in English; Traditional Chinese needs no plural form.
String _plural(
  BuildContext context,
  int count,
  String singular,
  String plural,
  String zh,
) => '$count ${tr(context, count == 1 ? singular : plural, zh)}';

String _weekdayName(BuildContext context, int weekday) => tr(
  context,
  const [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ][weekday - 1],
  const ['週一', '週二', '週三', '週四', '週五', '週六', '週日'][weekday - 1],
);

/// One-shot staggered fade/rise for Today cards. Instant when the user
/// asked for reduced animation (app setting or system), so first paint
/// is never held back.
class _Entrance extends StatefulWidget {
  const _Entrance({required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  State<_Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<_Entrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final start = (widget.index * .09).clamp(0.0, .45);
    final anim = CurvedAnimation(
      parent: _c,
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: anim,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .035),
          end: Offset.zero,
        ).animate(anim),
        child: widget.child,
      ),
    );
  }
}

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
  Timer? midnight;
  bool opening = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    scheduleRefresh();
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
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.workoutStartError)));
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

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
              splashColor: Colors.transparent,
              hoverColor: Colors.transparent,
              leading: const Icon(Icons.calendar_month_outlined),
              title: Text(t('From program', '從課表選擇')),
              onTap: () => Navigator.pop(c, 1),
            ),
            ListTile(
              splashColor: Colors.transparent,
              hoverColor: Colors.transparent,
              leading: const Icon(Icons.fitness_center),
              title: Text(t('Free workout', '自由訓練')),
              subtitle: Text(t('Choose exercises and sets', '自選動作和組數')),
              onTap: () => Navigator.pop(c, 2),
            ),
            ListTile(
              splashColor: Colors.transparent,
              hoverColor: Colors.transparent,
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
      final labels = SeedLabels(context, db);
      final options = [
        for (final p in programs.programs())
          for (final d in programs.templates(p.id)) (labels.program(p), d),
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
                  splashColor: Colors.transparent,
                  hoverColor: Colors.transparent,
                  title: Text(labels.day(x.$2)),
                  subtitle: Text(x.$1),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(c, i),
                ),
              ListTile(
                splashColor: Colors.transparent,
                hoverColor: Colors.transparent,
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
      title = labels.day(d);
      for (final x in programs.templateExercises(d.id)) {
        items.add((
          x.id,
          movementLabel(context, x.exerciseId, x.name),
          x.targetSets,
        ));
      }
    } else {
      final selected = await pickExercises(
        context,
        exercises: ExerciseRepository(db).list(),
        recent: workouts.recentExerciseIds(),
      );
      if (!mounted || selected == null) return;
      for (final x in selected) {
        items.add((x.id, movementLabel(context, x.id, x.name), 1));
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
                      '${_plural(c, items.length, 'exercise', 'exercises', '個動作')} · ${_plural(c, items.fold<int>(0, (sum, x) => sum + x.$3), 'set', 'sets', '組')}',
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
    final total = repo.totals(day), target = repo.targetsForDay(now);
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
    final labels = SeedLabels(context, db);
    final programName = current != null
        ? labels.program(current)
        : (account['plan'] == LocalAccount.free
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
    // Latest workout finished today (local date), for the completed state.
    final finishedToday = active != null
        ? null
        : workouts.history().where((h) {
            final done = h.finishedAt?.toLocal();
            return done != null &&
                done.year == now.year &&
                done.month == now.month &&
                done.day == now.day;
          }).firstOrNull;
    final finishedSets = finishedToday == null
        ? 0
        : [
            for (final x in workouts.exercises(finishedToday.id))
              ...workouts.sets(x.id),
          ].where((x) => x.completed).length;
    final finishedMinutes = finishedToday?.finishedAt == null
        ? 0
        : finishedToday!.finishedAt!
              .difference(finishedToday.startedAt)
              .inMinutes;
    // Next scheduled session after today, as a hint under the completed
    // state (and on rest days).
    String? nextHint;
    if (current != null) {
      final templates = {
        for (final x in programs.templates(current.id)) x.id: x,
      };
      final slots = programs.slots(current.id);
      if (current.schedule == ProgramSchedule.weekly) {
        for (var ahead = 1; ahead <= 7 && nextHint == null; ahead++) {
          final date = DateTime(now.year, now.month, now.day + ahead);
          final next = slots
              .where((x) => x.weekday == date.weekday && !x.isRest)
              .firstOrNull;
          final template = templates[next?.templateId];
          if (template != null) {
            nextHint =
                '${t('Next', '下一堂')} · ${_weekdayName(context, date.weekday)} · ${labels.day(template)}';
          }
        }
      } else if (current.schedule == ProgramSchedule.rotating &&
          slots.isNotEmpty) {
        final ordered = [...slots]
          ..sort((a, b) => a.position.compareTo(b.position));
        final start = ordered.indexWhere(
          (x) => x.position == current.cyclePosition,
        );
        for (var step = 1; step <= ordered.length; step++) {
          final next = ordered[(start + step) % ordered.length];
          final template = templates[next.templateId];
          if (!next.isRest && template != null) {
            nextHint = '${t('Next', '下一堂')} · ${labels.day(template)}';
            break;
          }
        }
      }
    }
    final nickname = (account['nickname'] ?? '').trim();
    final greeting = now.hour < 12
        ? t('Good morning', '早安')
        : now.hour < 18
        ? t('Good afternoon', '午安')
        : t('Good evening', '晚安');
    final theme = Theme.of(context), c = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final purple = dark ? const Color(0xffc1acff) : const Color(0xff6746ab);
    final small = theme.textTheme.bodySmall;
    SleepLogState? log;
    try {
      log = SleepLogRepository(db).read();
    } catch (_) {}
    final last = log?.sessions.firstOrNull;
    final anchor = now;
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
    // Most recent weight before today, for the weight card's delta.
    num? previousKg;
    for (var back = 1; back <= 60 && previousKg == null; back++) {
      final past = DateTime(now.year, now.month, now.day - back);
      previousKg =
          repo.metrics(WellnessRepository.dateKey(past))['weight'] as num?;
    }
    void nutrition([String? action]) {
      visit(
        NutritionPage(database: db, initialAction: action),
        t('Nutrition', '營養'),
      );
    }

    // Training card main button: resume/choose when there is no scheduled
    // session to start directly.
    void startWorkout() {
      if (opening) return;
      if (active != null || scheduled == null || finishedToday != null) {
        choose();
      } else {
        train(
          scheduled.id,
          items: [
            for (final x in plan)
              (
                x.id,
                movementLabel(context, x.exerciseId, x.name),
                x.targetSets,
              ),
          ],
        );
      }
    }

    Widget card(
      int bg,
      VoidCallback tap,
      List<Widget> children, {
      bool ridge = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: .09)
                : c.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: dark
                  ? [Color.lerp(Color(bg), Colors.white, .045)!, Color(bg)]
                  : [c.surface, c.surfaceContainerLow],
            ),
          ),
          child: InkWell(
            splashColor: Colors.transparent,
            highlightColor: Colors.transparent,
            onTap: tap,
            child: Stack(
              children: [
                if (ridge)
                  const Positioned(
                    right: -22,
                    top: 0,
                    width: 224,
                    height: 133,
                    child: IgnorePointer(
                      child: CustomPaint(painter: RidgeArt()),
                    ),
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
      ),
    );
    Widget label(
      IconData icon,
      String title,
      Color color, {
      Widget? action,
    }) => Row(
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: dark ? .16 : .12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: dark ? .28 : .2)),
          ),
          child: Icon(icon, color: color, size: 17),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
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
              _Entrance(
                index: 0,
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      height: 58,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [c.primary, c.primary.withValues(alpha: .25)],
                        ),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nickname.isEmpty
                                ? greeting
                                : '$greeting${t(', ', '，')}$nickname',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.primary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: .4,
                            ),
                          ),
                          Text(
                            t('Today', '今天'),
                            style: const TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1.4,
                              height: 1.05,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.primary.withValues(
                                alpha: dark ? .13 : .1,
                              ),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: c.primary.withValues(alpha: .25),
                              ),
                            ),
                            child: Text(
                              local.formatMediumDate(now),
                              style: small?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ProfileAvatar(database: widget.database, radius: 20),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: t('Settings', '設定'),
                      icon: const Icon(Icons.settings_outlined),
                      onPressed: () async {
                        await widget.openSettings();
                        if (mounted) setState(() {});
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _Entrance(
                index: 1,
                child: card(0xff181918, () => weight(repo, day, kg), [
                  label(
                    Icons.monitor_weight_outlined,
                    t('Body weight', '體重'),
                    c.primary,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              kg == null
                                  ? t('Log weight', '記錄體重')
                                  : '${number(kg)} kg',
                              style: const TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.8,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              kg == null
                                  ? t("Tap to log today's weight", '點一下記錄今天的體重')
                                  : previousKg == null
                                  ? t(
                                      'Logged today · Tap to update',
                                      '今天已記錄 · 點一下修改',
                                    )
                                  : '${kg >= previousKg ? '+' : ''}${number(kg - previousKg)} kg ${t('vs last log', '較上次')} · ${t('Tap to update', '點一下修改')}',
                              style: small,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: c.primary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              kg == null ? Icons.add : Icons.edit_outlined,
                              size: 16,
                              color: c.onPrimary,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              kg == null ? t('Log', '記錄') : t('Update', '修改'),
                              style: TextStyle(
                                color: c.onPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ]),
              ),
              _Entrance(
                index: 2,
                child: card(0xff191f15, choose, [
                  label(Icons.fitness_center, s.training, c.primary),
                  const SizedBox(height: 12),
                  if (programName.isNotEmpty || goal.isNotEmpty)
                    Text(
                      [
                        programName,
                        goal,
                      ].where((x) => x.isNotEmpty).join(' · '),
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
                            _plural(
                              context,
                              int.tryParse(account['weeks']!) ?? 0,
                              'week',
                              'weeks',
                              '週',
                            ),
                            style: small,
                          ),
                      ],
                    ),
                    if (duration > 0) ...[
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          SizedBox(
                            width: 62,
                            height: 62,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                TweenAnimationBuilder<double>(
                                  tween: Tween(
                                    begin: 0,
                                    end: (progress / duration)
                                        .clamp(0.0, 1.0)
                                        .toDouble(),
                                  ),
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 700),
                                  curve: Curves.easeOutCubic,
                                  builder: (_, v, _) =>
                                      CircularProgressIndicator(
                                        value: v,
                                        strokeWidth: 6,
                                        strokeCap: StrokeCap.round,
                                        backgroundColor: c.outlineVariant
                                            .withValues(alpha: .55),
                                        color: c.primary,
                                      ),
                                ),
                                Text(
                                  '${((progress / duration).clamp(0.0, 1.0) * 100).round()}%',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  progress <= 0
                                      ? t('Upcoming', '尚未開始')
                                      : progress > duration
                                      ? t('Completed', '已結束')
                                      : t(
                                          'Day $progress of $duration',
                                          '第 $progress 天，共 $duration 天',
                                        ),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  progress <= 0
                                      ? t(
                                          'Starts ${account["start"]}',
                                          '${account["start"]} 開始',
                                        )
                                      : progress > duration
                                      ? t(
                                          'Nice work — pick what is next.',
                                          '辛苦了，選下一個目標吧。',
                                        )
                                      : t(
                                          '${duration - progress} days left in this block',
                                          '這個週期還剩 ${duration - progress} 天',
                                        ),
                                  style: small,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                  if (programName.isNotEmpty ||
                      goal.isNotEmpty ||
                      begin != null)
                    const SizedBox(height: 12),
                  if (finishedToday != null)
                    Row(
                      children: [
                        Icon(Icons.check_circle, color: c.primary, size: 20),
                        const SizedBox(width: 6),
                        Text(
                          t('Completed today', '今日已完成'),
                          style: TextStyle(
                            color: c.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  Text(
                    active != null
                        ? active.templateName ?? t('Free workout', '自由訓練')
                        : finishedToday != null
                        ? finishedToday.templateName ??
                              t('Free workout', '自由訓練')
                        : scheduled != null
                        ? (current?.schedule == ProgramSchedule.weekly
                              ? '${_weekdayName(context, now.weekday)} · ${labels.day(scheduled)}'
                              : labels.day(scheduled))
                        : (slot?.isRest == true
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
                        : finishedToday != null
                        ? '${_plural(context, finishedSets, 'set', 'sets', '組')} · $finishedMinutes ${t('min', '分鐘')}'
                        : plan.isEmpty
                        ? t('From program or free workout', '課表或自由訓練')
                        : '${_plural(context, plan.length, 'exercise', 'exercises', '個動作')} · ${_plural(context, plan.fold<int>(0, (a, x) => a + x.targetSets), 'set', 'sets', '組')}',
                    style: small,
                  ),
                  if (active == null &&
                      finishedToday == null &&
                      plan.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    for (final (i, x) in plan.take(3).indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: Row(
                          children: [
                            Container(
                              width: 22,
                              height: 22,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: c.primary.withValues(
                                  alpha: dark ? .16 : .12,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(
                                  color: c.primary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                movementLabel(context, x.exerciseId, x.name),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              _plural(
                                context,
                                x.targetSets,
                                'set',
                                'sets',
                                '組',
                              ),
                              style: small,
                            ),
                          ],
                        ),
                      ),
                    if (plan.length > 3)
                      Padding(
                        padding: const EdgeInsets.only(left: 32),
                        child: Text(
                          t(
                            '+${plan.length - 3} more exercises',
                            '還有 ${plan.length - 3} 個動作',
                          ),
                          style: small,
                        ),
                      ),
                  ],
                  if (nextHint != null &&
                      (finishedToday != null || slot?.isRest == true)) ...[
                    const SizedBox(height: 4),
                    Text(nextHint, style: small),
                  ],
                  const SizedBox(height: 16),
                  if (finishedToday != null)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      onPressed: opening ? null : choose,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(t('Choose workout', '選擇訓練')),
                    )
                  else ...[
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      onPressed: opening ? null : startWorkout,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(
                        active != null
                            ? s.resumeWorkout
                            : scheduled != null
                            ? '${t('Start', '開始')} ${labels.day(scheduled)}'
                            : t('Choose workout', '選擇訓練'),
                      ),
                    ),
                    if (scheduled != null)
                      TextButton(
                        onPressed: opening ? null : choose,
                        child: Text(t('Choose workout', '選擇訓練')),
                      ),
                  ],
                ], ridge: true),
              ),
              _Entrance(
                index: 3,
                child: card(0xff181918, () => nutrition(), [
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
                  PlanSummary(
                    repo: repo,
                    date: now,
                    compact: true,
                    open: () => nutrition('wizard'),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            text: number(total.kcal),
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.8,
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
                      ),
                      if (target != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color:
                                (target.kcal - total.kcal >= 0
                                        ? c.primary
                                        : c.error)
                                    .withValues(alpha: dark ? .17 : .12),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                              color:
                                  (target.kcal - total.kcal >= 0
                                          ? c.primary
                                          : c.error)
                                      .withValues(alpha: .35),
                            ),
                          ),
                          child: Text(
                            target.kcal - total.kcal >= 0
                                ? t(
                                    '${number(target.kcal - total.kcal)} kcal left',
                                    '還可吃 ${number(target.kcal - total.kcal)} kcal',
                                  )
                                : t(
                                    '${number(total.kcal - target.kcal)} kcal over',
                                    '超出 ${number(total.kcal - target.kcal)} kcal',
                                  ),
                            style: TextStyle(
                              color: target.kcal - total.kcal >= 0
                                  ? c.primary
                                  : c.error,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (target != null && target.kcal > 0) ...[
                    const SizedBox(height: 10),
                    TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: 0,
                        end: (total.kcal / target.kcal)
                            .clamp(0.0, 1.0)
                            .toDouble(),
                      ),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 700),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => LinearProgressIndicator(
                        value: v,
                        minHeight: 8,
                        color: total.kcal > target.kcal ? c.error : c.primary,
                        backgroundColor: c.outlineVariant.withValues(
                          alpha: .55,
                        ),
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ],
                  if (total.kcal == 0) ...[
                    const SizedBox(height: 8),
                    Text(
                      t(
                        'Nothing logged yet today — your first meal sets the tone.',
                        '今天還沒記錄，第一餐就從現在開始。',
                      ),
                      style: small,
                    ),
                  ],
                  const SizedBox(height: 14),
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
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        m.$1,
                                        style: small,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if ((m.$3 ?? 0) > 0)
                                      Text(
                                        '${(m.$2 / m.$3! * 100).round()}%',
                                        style: small?.copyWith(
                                          color: Color(m.$4),
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                  ],
                                ),
                                Text(
                                  m.$3 == null
                                      ? '${number(m.$2)} g'
                                      : '${number(m.$2)} / ${number(m.$3!)} g',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 7),
                                LinearProgressIndicator(
                                  value: (m.$3 ?? 0) <= 0
                                      ? 0
                                      : (m.$2 / m.$3!)
                                            .clamp(0.0, 1.0)
                                            .toDouble(),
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
                  if (target == null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => nutrition('wizard'),
                      icon: const Icon(Icons.flag_outlined, size: 17),
                      label: Text(t('Set nutrition targets', '設定營養目標')),
                    ),
                  ],
                ]),
              ),
              _Entrance(
                index: 4,
                child: card(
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
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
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
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => today();
}
