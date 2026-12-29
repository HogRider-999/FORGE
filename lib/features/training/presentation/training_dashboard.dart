import 'equipment_icon.dart';
import '../../wellness/application/weight_trend.dart';
import '../../wellness/data/weekly_plan.dart';
import 'exercise_picker.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/strings.dart';
import '../../../core/forge_components.dart';
import '../../../core/profile_avatar.dart';
import '../../../core/skip_log.dart';
import '../../../infrastructure/forge_database.dart';
import 'workout_page.dart';
import '../../wellness/presentation/nutrition_page.dart';
import '../../wellness/presentation/macro_display.dart';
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
  late final CurvedAnimation _anim = CurvedAnimation(
    parent: _c,
    curve: Interval(
      (widget.index * .09).clamp(0.0, .45),
      1,
      curve: Curves.easeOutCubic,
    ),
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
    _anim.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _anim,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .035),
          end: Offset.zero,
        ).animate(_anim),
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
                    const SizedBox(height: 4),
                    Text(
                      '${_plural(c, items.length, 'exercise', 'exercises', '個動作')} · ${_plural(c, items.fold<int>(0, (sum, x) => sum + x.$3), 'set', 'sets', '組')}',
                      style: Theme.of(c).textTheme.bodySmall,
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
                                Expanded(
                                  child: Text(
                                    x.$2,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                IconButton(
                                  tooltip: t(
                                    'Fewer sets for ${x.$2}',
                                    '減少 ${x.$2} 的組數',
                                  ),
                                  onPressed: x.$3 <= 1
                                      ? null
                                      : () => adjust(i, -1),
                                  icon: const Icon(Icons.remove),
                                ),
                                SizedBox(
                                  width: 28,
                                  child: Text(
                                    '${x.$3}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: t(
                                    'More sets for ${x.$2}',
                                    '增加 ${x.$2} 的組數',
                                  ),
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
              textInputAction: TextInputAction.done,
              onChanged: (v) => update(() => value = v),
              onFieldSubmitted: (_) {
                if (n != null && n.isFinite && n >= 1 && n <= 500) {
                  Navigator.pop(c, n);
                }
              },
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
                '${t('Next', '下一次')} · ${_weekdayName(context, date.weekday)} · ${labels.day(template)}';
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
            nextHint = '${t('Next', '下一次')} · ${labels.day(template)}';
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
    final skippedNights = SkipLog(db).skippedDays(SkipKind.sleep);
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
    // 7-day average vs the 7 days before: one morning reading swings
    // with water, the average shows the real direction.
    final weightTrend = computeWeightTrend([
      for (var back = 13; back >= 0; back--)
        (repo.metrics(
                  WellnessRepository.dateKey(
                    DateTime(now.year, now.month, now.day - back),
                  ),
                )['weight']
                as num?)
            ?.toDouble(),
    ]);
    final trendAvg = weightTrend.recentAverage;
    final trendChange = weightTrend.change;
    String signed1(double v) =>
        '${v > 0
            ? '+'
            : v < 0
            ? '−'
            : ''}${v.abs().toStringAsFixed(1)}';
    final weightSubtitle = trendAvg == null
        ? null
        : trendChange != null
        ? t(
            '7-day average ${trendAvg.toStringAsFixed(1)} kg · ${signed1(trendChange)} kg vs prior 7 days',
            '近 7 天平均 ${trendAvg.toStringAsFixed(1)} kg · 較前 7 天 ${signed1(trendChange)} kg',
          )
        : t(
            '7-day average ${trendAvg.toStringAsFixed(1)} kg · ${weightTrend.recentCount} weigh-ins',
            '近 7 天平均 ${trendAvg.toStringAsFixed(1)} kg · ${weightTrend.recentCount} 天紀錄',
          );
    // Distance to the phase goal weight, for the weight card detail.
    // Basis is the 7-day average when there is one (one morning
    // reading swings with water), else today's reading; the detail
    // says which. No phase or no reading: no row, nothing invented.
    final phase = repo.planForDay(now);
    final goalBasis = trendAvg ?? kg?.toDouble();
    final goalGap = phase == null || goalBasis == null
        ? null
        : phase.phase.finalKg - goalBasis;
    // Detail-area data, all from the same records the faces summarise.
    final weightHistory = [
      for (var back = 6; back >= 0; back--)
        (
          DateTime(now.year, now.month, now.day - back),
          repo.metrics(
                WellnessRepository.dateKey(
                  DateTime(now.year, now.month, now.day - back),
                ),
              )['weight']
              as num?,
        ),
    ];
    final foodsToday = repo.foods(day);
    final mealTotals = <String, (double, double)>{
      for (final meal in WellnessRepository.meals)
        if (foodsToday.any((f) => f.meal == meal))
          meal: (
            foodsToday
                .where((f) => f.meal == meal)
                .fold(0.0, (a, f) => a + f.kcal),
            foodsToday
                .where((f) => f.meal == meal)
                .fold(0.0, (a, f) => a + f.protein),
          ),
    };
    String mealLabel(String meal) => t(meal, switch (meal) {
      'Breakfast' => '早餐',
      'Lunch' => '午餐',
      'Dinner' => '晚餐',
      'Snack' => '點心',
      'Pre-workout' => '訓練前',
      'Post-workout' => '訓練後',
      _ => meal,
    });
    final finishedExercises = finishedToday == null
        ? <WorkoutExercise>[]
        : workouts.exercises(finishedToday.id);
    final loggedNights = nights.whereType<double>().toList();
    final sleepAverage = loggedNights.isEmpty
        ? null
        : loggedNights.fold(0.0, (a, b) => a + b) / loggedNights.length;
    String hoursLabel(double h) {
      final m = (h * 60).round();
      return '${m ~/ 60} h ${m % 60} min';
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

    // Expandable Today cards: the title row toggles the detail area,
    // tapping the card body keeps its original action (open the page /
    // log weight), and buttons inside keep theirs. Open state is
    // remembered per card; every card starts collapsed so the whole
    // day fits on one screen, with the main numbers on the face.
    bool cardOpen(String id) => db.preference('today_card_${id}_open') == '1';
    void toggleCard(String id) {
      db.setPreference('today_card_${id}_open', cardOpen(id) ? '0' : '1');
      setState(() {});
    }

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    // Flat surface, hairline border: hierarchy from type and spacing.
    Widget card({
      required String id,
      required String title,
      required VoidCallback tap,
      bool accent = false,
      Widget? headerAction,
      required List<Widget> children,
      required List<Widget> detail,
    }) {
      final open = cardOpen(id);
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: c.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: accent
                  ? c.primary.withValues(alpha: .4)
                  : c.outlineVariant,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                explicitChildNodes: true,
                label: open
                    ? t('Collapse $title details', '收起$title詳情')
                    : t('Expand $title details', '展開$title詳情'),
                child: InkWell(
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  onTap: () => toggleCard(id),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 6, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        ?headerAction,
                        SizedBox(
                          width: 32,
                          height: 44,
                          child: AnimatedRotation(
                            turns: open ? .5 : 0,
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            child: Icon(
                              Icons.expand_more,
                              size: 18,
                              color: c.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              InkWell(
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                onTap: tap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...children,
                      AnimatedSize(
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 260),
                        curve: Curves.easeInOutCubic,
                        alignment: Alignment.topCenter,
                        child: open
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const SizedBox(height: 8),
                                  Divider(
                                    height: 1,
                                    color: c.outlineVariant.withValues(
                                      alpha: .6,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  ...detail,
                                ],
                              )
                            : const SizedBox(width: double.infinity, height: 0),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // One quiet detail row: name left, value right, tabular figures.
    Widget detailRow(String name, String value, {bool muted = false}) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: muted ? small : const TextStyle(fontSize: 13),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: muted ? c.onSurfaceVariant : null,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        );
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              14,
              10,
              14,
              // Tracks the floating bar height (size setting).
              MediaQuery.paddingOf(context).bottom + 20,
            ),
            children: [
              _Entrance(
                index: 0,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            nickname.isEmpty
                                ? '$greeting · ${local.formatMediumDate(now)}'
                                : '$greeting${t(', ', '，')}$nickname · ${local.formatMediumDate(now)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.onSurfaceVariant,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            t('Today', '今天'),
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                              height: 1.05,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ProfileAvatar(database: widget.database, radius: 20),
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: t('Settings', '設定'),
                      icon: const Icon(Icons.settings_outlined, size: 20),
                      onPressed: () async {
                        await widget.openSettings();
                        if (mounted) setState(() {});
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              _Entrance(
                index: 1,
                child: card(
                  id: 'weight',
                  title: t('Body weight', '體重'),
                  tap: () => weight(repo, day, kg),
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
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
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.8,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                weightSubtitle ??
                                    (kg == null
                                        ? t('Not logged yet', '尚未記錄')
                                        : previousKg == null
                                        ? t('Logged today', '今天已記錄')
                                        : '${kg >= previousKg ? '+' : ''}${number(kg - previousKg)} kg ${t('vs last', '較上次')}'),
                                style: small,
                              ),
                            ],
                          ),
                        ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                          ),
                          onPressed: () => weight(repo, day, kg),
                          icon: Icon(
                            kg == null ? Icons.add : Icons.edit_outlined,
                            size: 15,
                          ),
                          label: Text(
                            kg == null ? t('Log', '記錄') : t('Update', '修改'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  detail: [
                    if (goalGap != null && phase != null) ...[
                      detailRow(
                        t('To goal weight', '距目標體重'),
                        goalGap.abs() < 0.05
                            ? t(
                                'Reached · ${number(phase.phase.finalKg)} kg',
                                '已達目標 · ${number(phase.phase.finalKg)} kg',
                              )
                            : '${goalGap.abs().toStringAsFixed(1)} kg '
                                  '${goalGap > 0 ? t('to gain', '待增加') : t('to lose', '待減少')}'
                                  ' · ${t('goal', '目標')} ${number(phase.phase.finalKg)} kg',
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          trendAvg != null
                              ? t('Based on your 7-day average.', '以近 7 天平均計算。')
                              : t("Based on today's weight.", '以今天體重計算。'),
                          style: small,
                        ),
                      ),
                    ],
                    if (weightSubtitle == null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          t(
                            'Log a few more days to see your 7-day average.',
                            '多記錄幾天就能看到近 7 天平均。',
                          ),
                          style: small,
                        ),
                      ),
                    for (final (date, value) in weightHistory.reversed)
                      detailRow(
                        '${_weekdayName(context, date.weekday)} · ${local.formatShortDate(date)}',
                        value == null ? '—' : '${number(value)} kg',
                        muted: value == null,
                      ),
                    SkipLogRow(
                      db: db,
                      kind: SkipKind.weight,
                      day: day,
                      logged: kg != null,
                      onChanged: () => setState(() {}),
                    ),
                  ],
                ),
              ),
              _Entrance(
                index: 2,
                child: card(
                  id: 'training',
                  title: s.training,
                  tap: choose,
                  accent: true,
                  children: [
                    if (programName.isNotEmpty || goal.isNotEmpty)
                      Text(
                        [
                          programName,
                          goal,
                          if (duration > 0 &&
                              progress >= 1 &&
                              progress <= duration)
                            t(
                              'Day $progress/$duration',
                              '第 $progress/$duration 天',
                            ),
                        ].where((x) => x.isNotEmpty).join(' · '),
                        style: small?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    if (programName.isNotEmpty ||
                        goal.isNotEmpty ||
                        begin != null)
                      const SizedBox(height: 4),
                    if (finishedToday != null)
                      Row(
                        children: [
                          Icon(Icons.check_circle, color: c.primary, size: 17),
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
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.8,
                        fontFeatures: [FontFeature.tabularFigures()],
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
                    const SizedBox(height: 8),
                    if (finishedToday != null)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: opening ? null : choose,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(t('Choose workout', '選擇訓練')),
                      )
                    else ...[
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: opening ? null : startWorkout,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(
                          active != null
                              ? s.resumeWorkout
                              : scheduled != null
                              ? '${t('Start', '開始')} ${labels.day(scheduled)}'
                              : t('Choose workout', '選擇訓練'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                  detail: [
                    if (active != null && exercises.isNotEmpty)
                      for (final x in exercises)
                        detailRow(
                          movementLabel(context, x.exerciseId, x.name),
                          '${workouts.sets(x.id).where((y) => y.completed).length} / ${workouts.sets(x.id).length} ${t('sets', '組')}',
                        )
                    else if (finishedToday != null &&
                        finishedExercises.isNotEmpty)
                      for (final x in finishedExercises)
                        detailRow(
                          movementLabel(context, x.exerciseId, x.name),
                          _plural(
                            context,
                            workouts
                                .sets(x.id)
                                .where((y) => y.completed)
                                .length,
                            'set',
                            'sets',
                            '組',
                          ),
                        )
                    else if (plan.isNotEmpty)
                      for (final x in plan)
                        detailRow(
                          movementLabel(context, x.exerciseId, x.name),
                          [
                            _plural(context, x.targetSets, 'set', 'sets', '組'),
                            if (x.targetRepsMin != null)
                              '${x.repsLabel} ${t('reps', '次')}',
                          ].join(' · '),
                        )
                    else
                      Text(
                        slot?.isRest == true
                            ? (nextHint ??
                                  t(
                                    'Rest day — nothing scheduled.',
                                    '休息日，今天沒有安排訓練。',
                                  ))
                            : t('No workout scheduled today.', '今天沒有安排訓練。'),
                        style: small,
                      ),
                    if (nextHint != null) ...[
                      const SizedBox(height: 6),
                      Text(nextHint, style: small),
                    ],
                    if (scheduled != null && finishedToday == null)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(0, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          onPressed: opening ? null : choose,
                          child: Text(t('Choose workout', '選擇訓練')),
                        ),
                      ),
                    SkipLogRow(
                      db: db,
                      kind: SkipKind.workout,
                      day: day,
                      logged:
                          finishedToday != null ||
                          active != null ||
                          slot?.isRest == true,
                      onChanged: () => setState(() {}),
                    ),
                  ],
                ),
              ),
              _Entrance(
                index: 3,
                child: card(
                  id: 'nutrition',
                  title: t('Nutrition', '營養'),
                  tap: () => nutrition(),
                  headerAction: TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    onPressed: () => nutrition('manual'),
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(t('Log food', '記錄食品')),
                  ),
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              text: number(total.kcal),
                              style: const TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -.8,
                                fontFeatures: [FontFeature.tabularFigures()],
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
                          Flexible(
                            child: Text(
                              target.kcal - total.kcal >= 0
                                  ? t(
                                      '${number(target.kcal - total.kcal)} kcal left',
                                      '還剩 ${number(target.kcal - total.kcal)} kcal',
                                    )
                                  : t(
                                      '${number(total.kcal - target.kcal)} kcal over',
                                      '超出 ${number(total.kcal - target.kcal)} kcal',
                                    ),
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: target.kcal - total.kcal >= 0
                                    ? c.primary
                                    : c.error,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (nutritionDisplayOf(db) == NutritionDisplay.donut) ...[
                      const SizedBox(height: 6),
                      MacroDisplay(
                        total: total,
                        target: target,
                        display: NutritionDisplay.donut,
                        donutSize: 84,
                        // Kcal total is already in the row above; the
                        // ring centre shows progress toward the target
                        // instead of repeating it.
                        centerText: target == null || target.kcal <= 0
                            ? null
                            : '${(total.kcal / target.kcal * 100).round()}%',
                        centerSub: target == null || target.kcal <= 0
                            ? null
                            : t('of target', '目標'),
                      ),
                    ] else ...[
                      if (target != null && target.kcal > 0) ...[
                        const SizedBox(height: 6),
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
                            minHeight: 4,
                            color: total.kcal > target.kcal
                                ? c.error
                                : c.primary,
                            backgroundColor: c.outlineVariant.withValues(
                              alpha: .55,
                            ),
                            borderRadius: BorderRadius.circular(99),
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (final (mi, m) in [
                            (
                              t('Protein', '蛋白質'),
                              total.protein,
                              target?.protein,
                            ),
                            (t('Carbs', '碳水'), total.carbs, target?.carbs),
                            (t('Fat', '脂肪'), total.fat, target?.fat),
                          ].indexed)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 6),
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
                                              color: macroDisplayColor(
                                                context,
                                                mi,
                                              ),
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
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    LinearProgressIndicator(
                                      minHeight: 4,
                                      value: (m.$3 ?? 0) <= 0
                                          ? 0
                                          : (m.$2 / m.$3!)
                                                .clamp(0.0, 1.0)
                                                .toDouble(),
                                      color: macroDisplayColor(context, mi),
                                      backgroundColor: c.outlineVariant,
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if (target == null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => nutrition('wizard'),
                        icon: const Icon(Icons.flag_outlined, size: 16),
                        label: Text(s.setTargetsPrompt),
                      ),
                    ],
                  ],
                  detail: [
                    Text(
                      t('Meals', '餐別'),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    if (mealTotals.isEmpty)
                      Text(
                        t('No food logged yet today.', '今天尚未記錄食物。'),
                        style: small,
                      )
                    else
                      for (final e in mealTotals.entries)
                        detailRow(
                          mealLabel(e.key),
                          '${number(e.value.$1)} kcal · ${t('Protein', '蛋白質')} ${number(e.value.$2)} g',
                        ),
                    SkipLogRow(
                      db: db,
                      kind: SkipKind.nutrition,
                      day: day,
                      logged: foodsToday.isNotEmpty,
                      onChanged: () => setState(() {}),
                    ),
                  ],
                ),
              ),
              _Entrance(
                index: 4,
                child: card(
                  id: 'sleep',
                  title: t('Sleep', '睡眠'),
                  tap: () => visit(
                    MetricsPage(database: db, recovery: true),
                    t('Sleep', '睡眠'),
                  ),
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color:
                                (theme.brightness == Brightness.dark
                                        ? const Color(0xff8b7cf6)
                                        : const Color(0xff6d28d9))
                                    .withValues(alpha: .16),
                          ),
                          child: Icon(
                            Icons.nightlight_round,
                            color: theme.brightness == Brightness.dark
                                ? const Color(0xffb7a8ff)
                                : const Color(0xff6d28d9),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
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
                                  fontSize: 21,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.5,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                log?.startedAt != null
                                    ? time(log!.startedAt!)
                                    : last != null &&
                                          last.day ==
                                              WellnessRepository.dateKey(anchor)
                                    ? '${time(last.startedAt)} – ${time(last.endedAt)}'
                                    : mins == null
                                    ? t('Tap to log sleep', '點按記錄睡眠')
                                    : local.formatMediumDate(anchor),
                                style: small,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: MediaQuery.textScalerOf(context).scale(1) > 1.3
                              ? 76
                              : 96,
                          child: ExcludeSemantics(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                for (final (i, h) in nights.indexed)
                                  Expanded(
                                    child: Column(
                                      children: [
                                        Container(
                                          // Three states: logged lime,
                                          // skipped a taller grey stub,
                                          // empty a faint 3px tick.
                                          height: h == null
                                              ? (skippedNights.contains(
                                                      WellnessRepository.dateKey(
                                                        days[i],
                                                      ),
                                                    )
                                                    ? 12
                                                    : 3)
                                              : (h * 3.2)
                                                    .clamp(3.0, 40.0)
                                                    .toDouble(),
                                          width: 8,
                                          decoration: BoxDecoration(
                                            color: h == null
                                                ? (skippedNights.contains(
                                                        WellnessRepository.dateKey(
                                                          days[i],
                                                        ),
                                                      )
                                                      ? c.onSurfaceVariant
                                                      : c.outlineVariant)
                                                : c.primary.withValues(
                                                    alpha: i == 6 ? 1.0 : .45,
                                                  ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        FittedBox(
                                          child: Text(
                                            local.narrowWeekdays[days[i]
                                                    .weekday %
                                                7],
                                            style:
                                                h == null &&
                                                    skippedNights.contains(
                                                      WellnessRepository.dateKey(
                                                        days[i],
                                                      ),
                                                    )
                                                ? small?.copyWith(
                                                    color: c.onSurfaceVariant,
                                                    decoration: TextDecoration
                                                        .lineThrough,
                                                    decorationColor:
                                                        c.onSurfaceVariant,
                                                  )
                                                : small,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (mins != null) ...[
                      const SizedBox(height: 6),
                      LinearProgressIndicator(
                        value: (mins / 480).clamp(0.0, 1.0),
                        minHeight: 4,
                        color: theme.brightness == Brightness.dark
                            ? const Color(0xff8b7cf6)
                            : const Color(0xff6d28d9),
                        backgroundColor: c.outlineVariant.withValues(
                          alpha: .55,
                        ),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        t(
                          '${(mins / 480 * 100).round()}% of 8h goal',
                          '8 小時目標 ${(mins / 480 * 100).round()}%',
                        ),
                        style: small,
                      ),
                    ],
                    SkipLogRow(
                      db: db,
                      kind: SkipKind.sleep,
                      day: day,
                      logged: mins != null || log?.startedAt != null,
                      onChanged: () => setState(() {}),
                    ),
                  ],
                  detail: [
                    if (sleepAverage != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          t(
                            'Average ${hoursLabel(sleepAverage)} over ${loggedNights.length} logged nights',
                            '已記錄 ${loggedNights.length} 晚平均 ${hoursLabel(sleepAverage)}',
                          ),
                          style: small,
                        ),
                      ),
                    for (var i = 6; i >= 0; i--)
                      detailRow(
                        '${_weekdayName(context, days[i].weekday)} · ${local.formatShortDate(days[i])}',
                        nights[i] != null
                            ? hoursLabel(nights[i]!)
                            : skippedNights.contains(
                                WellnessRepository.dateKey(days[i]),
                              )
                            ? t('Skipped', '已跳過')
                            : '—',
                        muted: nights[i] == null,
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
