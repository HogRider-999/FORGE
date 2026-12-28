import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../core/strings.dart';
import '../../../infrastructure/forge_database.dart';
import '../application/phase_plan.dart';
import '../data/weekly_plan.dart';
import 'metrics_page.dart';
import 'nutrition_page.dart';

/// One color per goal everywhere a phase is shown: bulk teal, cut
/// indigo, maintain neutral (never the lime accent, which means
/// "primary action" elsewhere).
Color phaseGoalColor(BuildContext context, PhaseGoal goal) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (goal) {
    PhaseGoal.bulk => dark ? const Color(0xff2dd4bf) : const Color(0xff0f766e),
    PhaseGoal.cut => dark ? const Color(0xffa5b4fc) : const Color(0xff4f46e5),
    PhaseGoal.maintain => Theme.of(context).colorScheme.onSurfaceVariant,
  };
}

/// Confirmed phases in timeline order: by start day, then end day.
/// Returns a new list; the input order is left untouched.
List<WeeklyPlan> sortedPhaseTimeline(List<WeeklyPlan> plans) =>
    [...plans]..sort((a, b) {
      final byStart = a.phase.start.compareTo(b.phase.start);
      return byStart != 0 ? byStart : a.end.compareTo(b.end);
    });

/// Whether [today] falls inside the phase's actual span, inclusive of
/// both the start day and the (possibly early-terminated) end day.
/// Purely a label for display: nothing switches or is written.
bool phaseIsCurrent(WeeklyPlan plan, DateTime today) => plan.contains(today);

/// Weeks the phase actually spans. An early-terminated phase shows the
/// weeks it ran, not the weeks it was planned for.
int phaseSpanWeeks(WeeklyPlan plan) =>
    plan.end.difference(plan.phase.start).inDays ~/ 7 + 1;

String _kg(double v) => v.toStringAsFixed(1);

/// Read-only preview of every confirmed phase as one timeline
/// (Bulk → Maintain → Cut …), in start order. It only displays what is
/// already saved: no creation flow, no automatic switching between
/// phases, and tapping a segment does nothing.
class PhaseTimeline extends StatelessWidget {
  const PhaseTimeline({
    super.key,
    required this.plans,
    required this.today,
    this.versions = const [],
  });

  /// Confirmed phases (latest version per start day), any order.
  final List<WeeklyPlan> plans;

  /// Every saved version in apply order, for the history entry.
  /// Empty hides the entry.
  final List<WeeklyPlan> versions;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    // Plans a newer plan fully replaced stay visible, muted, so the
    // timeline honestly shows what was overwritten. Only the latest
    // version per start counts, matching [plans] deduping.
    final latest = {for (final v in versions) v.phase.start: v};
    final replaced = latest.values.where((v) => v.superseded);
    final segments = sortedPhaseTimeline([...plans, ...replaced]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr(context, 'Phase timeline', '階段時間軸'),
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (versions.isNotEmpty)
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  padding: EdgeInsets.zero,
                ),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => PhaseHistoryPage(versions: versions),
                  ),
                ),
                child: Text(tr(context, 'History', '歷史版本')),
              ),
          ],
        ),
        const SizedBox(height: 4),
        if (segments.isEmpty)
          Text(
            tr(context, 'No phases yet', '尚無階段'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: c.onSurfaceVariant,
            ),
          )
        else
          for (final (i, plan) in segments.indexed)
            _segment(context, plan, last: i == segments.length - 1),
      ],
    );
  }

  Widget _segment(BuildContext context, WeeklyPlan plan, {required bool last}) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final goal = plan.phase.goal;
    final replaced = plan.superseded;
    final color = replaced ? c.onSurfaceVariant : phaseGoalColor(context, goal);
    final current = !replaced && phaseIsCurrent(plan, today);
    final weeks = phaseSpanWeeks(plan);
    final endedEarly = plan.end.isBefore(plan.phase.end);
    final delta = plan.phase.finalKg - plan.phase.initialKg;
    final dates = '${dayKey(plan.phase.start)} – ${dayKey(plan.end)}';
    final weekText = tr(context, weeks == 1 ? '1 wk' : '$weeks wk', '$weeks 週');
    final kgText =
        '${_kg(plan.phase.initialKg)} → ${_kg(plan.phase.finalKg)} kg'
        '${delta == 0 ? '' : ' (${delta > 0 ? '+' : '−'}${_kg(delta.abs())})'}'
        '${replaced
            ? ' · ${tr(context, 'Replaced by a newer plan', '已被新計畫取代')}'
            : plan.shortened
            ? ' · ${tr(context, 'Shortened by a newer plan', '已被新計畫縮短')}'
            : endedEarly
            ? ' · ${tr(context, 'Ended early', '提前結束')}'
            : ''}';
    return Semantics(
      label:
          '${goalTitle(context, goal)}'
          '${current ? ', ${tr(context, 'current', '目前')}' : ''}'
          ', $dates, $weekText, $kgText',
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 20,
              child: Column(
                children: [
                  const SizedBox(height: 5),
                  Container(
                    width: current ? 13 : 11,
                    height: current ? 13 : 11,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: current ? color : Colors.transparent,
                      border: Border.all(color: color, width: 2),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      width: 2,
                      color: last ? Colors.transparent : c.outlineVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(bottom: last ? 0 : 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            goalTitle(context, goal),
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: color,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (current) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              tr(context, 'Current', '目前'),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: color,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                        const Spacer(),
                        Text(
                          weekText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: c.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dates,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      kgText,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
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
}

/// Every saved phase version, newest first, read-only. Versions are
/// stored in apply order with no timestamp, so they are numbered by
/// that order (v1, v2, …) rather than shown with an invented date.
/// The latest version of each start day is the one in use; earlier
/// versions of the same start were superseded by a revision.
class PhaseHistoryPage extends StatelessWidget {
  const PhaseHistoryPage({super.key, required this.versions});

  /// All versions in apply order, as stored.
  final List<WeeklyPlan> versions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final latest = <DateTime, int>{};
    for (final (i, v) in versions.indexed) {
      latest[v.phase.start] = i;
    }
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Phase history', '階段歷史'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: versions.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      tr(context, 'No phase history yet', '尚無歷史版本'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                    children: [
                      for (var i = versions.length - 1; i >= 0; i--)
                        _row(context, i, latest[versions[i].phase.start] == i),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, int index, bool inUse) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final plan = versions[index];
    final color = phaseGoalColor(context, plan.phase.goal);
    final kcals = [for (final t in plan.targets) t.kcal.round()];
    final lo = kcals.reduce((a, b) => a < b ? a : b);
    final hi = kcals.reduce((a, b) => a > b ? a : b);
    final weeks = phaseSpanWeeks(plan);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 3, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${goalTitle(context, plan.phase.goal)} · v${index + 1}',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        plan.superseded
                            ? tr(context, 'Replaced by a newer plan', '已被新計畫取代')
                            : inUse
                            ? plan.shortened
                                  ? tr(
                                      context,
                                      'In use · shortened',
                                      '使用中 · 已縮短',
                                    )
                                  : tr(context, 'In use', '使用中')
                            : tr(context, 'Superseded', '已取代'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: inUse && !plan.superseded
                              ? color
                              : c.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${dayKey(plan.phase.start)} – ${dayKey(plan.end)} · '
                    '${tr(context, weeks == 1 ? '1 wk' : '$weeks wk', '$weeks 週')}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: c.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    '${_kg(plan.phase.initialKg)} → ${_kg(plan.phase.finalKg)} kg · '
                    '${lo == hi ? '$lo' : '$lo–$hi'} kcal',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Weeks of phase graph that cover a day range (0 = whole phase):
/// 7 days -> 1 week, 30 -> 5, 90 -> 13. Phase weeks are aligned to the
/// phase start, so this is the smallest whole-week window that covers
/// the selected range.
int phaseGraphWeeksForRangeDays(int days) => days <= 0 ? 0 : (days + 6) ~/ 7;

class PlanProgress extends StatefulWidget {
  const PlanProgress({super.key, required this.repo, this.rangeDays});
  final WellnessRepository repo;

  /// When set (Progress page's single range selector), the weight
  /// graph follows it and shows no range choices of its own.
  final int? rangeDays;
  @override
  State<PlanProgress> createState() => _Progress();
}

class _Progress extends State<PlanProgress> with WidgetsBindingObserver {
  Timer? rollover;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    schedule();
  }

  void schedule() {
    rollover?.cancel();
    final d = DateTime.now();
    rollover = Timer(
      DateTime(d.year, d.month, d.day + 1).difference(d),
      () => setState(schedule),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(schedule);
    }
  }

  @override
  void dispose() {
    rollover?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  DateTime? selection;
  @override
  Widget build(BuildContext context) {
    final repo = widget.repo, plans = repo.plans, now = DateTime.now();
    if (plans.isEmpty) {
      // No phase yet: say so and offer creation instead of showing
      // nothing (or a fabricated target). Manual targets, if set,
      // still apply outside phases via targetsForDay.
      final s = ForgeStrings.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr(context, 'Weekly weight · kg', '每週體重 · kg'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            repo.targets == null ? s.noPhaseYet : s.manualTargetsNoPhase,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: EdgeInsets.zero,
            ),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => PlanEditor(repo: repo, day: now),
                ),
              );
              if (mounted) setState(() {});
            },
            child: Text(s.createNutritionPlan),
          ),
        ],
      );
    }
    final p =
        plans.where((p) => p.phase.start == selection).firstOrNull ??
        repo.planForDay(now) ??
        plans.last;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr(context, 'Weekly weight · kg', '每週體重 · kg'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            Text(
              goalTitle(context, p.phase.goal),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: phaseGoalColor(context, p.phase.goal),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (plans.length > 1)
          Wrap(
            spacing: 16,
            children: [
              for (final x in plans)
                _TextChoice(
                  label: dayKey(x.phase.start),
                  selected: x == p,
                  onTap: () => setState(() => selection = x.phase.start),
                ),
            ],
          ),
        Text(
          '${dayKey(p.phase.start)} – ${dayKey(p.end)}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        PhaseGraph(
          key: ValueKey(p.phase.start),
          plan: p.phase,
          today: now,
          logs: repo.weights(now),
          skippedDays: SkipLog(repo.database).skippedDays(SkipKind.weight),
          onUndoSkippedDays: (days) {
            final log = SkipLog(repo.database);
            for (final d in days) {
              log.unskip(SkipKind.weight, d);
            }
            setState(() {});
          },
          through: p.end,
          targets: repo.targetsForDay,
          rangeWeeks: widget.rangeDays == null
              ? null
              : phaseGraphWeeksForRangeDays(widget.rangeDays!),
        ),
        TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: EdgeInsets.zero,
          ),
          onPressed: () async {
            await Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: Text(tr(context, 'Weight', '體重'))),
                  body: MetricsPage(database: repo.database, recovery: false),
                ),
              ),
            );
            if (mounted) {
              setState(() {});
            }
          },
          child: Text(tr(context, 'Log weight', '記錄體重')),
        ),
        const SizedBox(height: 10),
        PhaseTimeline(plans: plans, versions: repo.versions, today: now),
      ],
    );
  }
}

class PhaseGraph extends StatefulWidget {
  const PhaseGraph({
    super.key,
    required this.plan,
    required this.logs,
    required this.today,
    this.through,
    this.targets,
    this.rangeWeeks,
    this.skippedDays = const {},
    this.onUndoSkippedDays,
  });
  final PhasePlan plan;
  final Map<DateTime, double> logs;
  final DateTime today;
  final DateTime? through;
  final NutritionTargets? Function(DateTime)? targets;

  /// Controlled window in weeks (0 = whole phase). When null the
  /// graph keeps its own 4/12/all choices.
  final int? rangeWeeks;

  /// Weight days the user marked skipped ('yyyy-MM-dd'). A week
  /// containing one gets a grey minus disc on the axis, whether or
  /// not it also has an actual average.
  final Set<String> skippedDays;

  /// Undo every skipped day in the selected week.
  final ValueChanged<List<String>>? onUndoSkippedDays;
  @override
  State<PhaseGraph> createState() => _Graph();
}

class _Graph extends State<PhaseGraph> {
  int range = 12;
  int? selected;
  @override
  Widget build(BuildContext context) {
    String t(String a, String b) => tr(context, a, b);
    final p = widget.plan, end = widget.through ?? p.end;
    final weeks = p
        .schedule(
          today: widget.today,
          dailyKg: Map.fromEntries(
            widget.logs.entries.where((e) => !calendarDay(e.key).isAfter(end)),
          ),
        )
        .where((w) => !w.start.isAfter(end))
        .toList();
    final current = weeks.indexWhere((w) => w.current);
    final i =
        (selected ??
                (current >= 0
                    ? current
                    : calendarDay(widget.today).isBefore(p.start)
                    ? 0
                    : weeks.length - 1))
            .clamp(0, weeks.length - 1);
    final effectiveRange = widget.rangeWeeks ?? range;
    final w = weeks[i],
        n = effectiveRange == 0
            ? weeks.length
            : math.min(effectiveRange, weeks.length);
    final start = (i - n + 1).clamp(0, weeks.length - n);
    final next = i + 1 < weeks.length
        ? widget.targets?.call(weeks[i + 1].start)
        : null;
    final c = Theme.of(context).colorScheme;
    final color = phaseGoalColor(context, p.goal);
    // A skipped day that later got a real weight no longer counts:
    // logged always wins over a stale skip.
    final loggedDays = {for (final d in widget.logs.keys) dayKey(d)};
    List<String> skippedIn(PhaseWeek week) => [
      for (final d in widget.skippedDays)
        if (!loggedDays.contains(d))
          if (DateTime.tryParse(d) case final day?)
            if (!calendarDay(day).isBefore(calendarDay(week.start)) &&
                !calendarDay(day).isAfter(calendarDay(week.end)))
              d,
    ]..sort();
    final selectedSkipped = skippedIn(w);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.targets != null && widget.rangeWeeks == null)
          Wrap(
            spacing: 16,
            children: [
              for (final r in [4, 12, 0])
                _TextChoice(
                  label: r == 0 ? t('All', '全期') : t('$r weeks', '$r 週'),
                  selected: range == r,
                  onTap: () => setState(() => range = r),
                ),
            ],
          ),
        Builder(
          builder: (context) {
            final visible = weeks.sublist(start, start + n);
            final values = [
              p.targetAt(start),
              for (final w in visible) ...[w.targetKg, ?w.averageKg],
            ];
            final lo = values.reduce(math.min), hi = values.reduce(math.max);
            Widget legend(Widget sample, String label) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                sample,
                const SizedBox(width: 6),
                Text(label, style: Theme.of(context).textTheme.bodySmall),
              ],
            );
            return Wrap(
              spacing: 16,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                legend(
                  SizedBox(
                    width: 22,
                    height: 2,
                    child: CustomPaint(painter: _DashSample(color)),
                  ),
                  t('Target', '目標'),
                ),
                legend(
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.onSurface,
                    ),
                  ),
                  t('Actual average', '實測平均'),
                ),
                if (visible.any((week) => skippedIn(week).isNotEmpty))
                  legend(
                    const DayStateMarker(state: DayLogState.skipped),
                    t('Skipped day', '已跳過的日子'),
                  ),
                Text(
                  '${t('Range', '範圍')} ${lo.toStringAsFixed(1)}–${hi.toStringAsFixed(1)} kg',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, b) => Semantics(
            label: t(
              'Week ${i + 1}, target ${w.targetKg.toStringAsFixed(1)} kg${w.averageKg == null ? '' : ', actual ${w.averageKg!.toStringAsFixed(1)} kg'}${selectedSkipped.isEmpty ? '' : ', ${selectedSkipped.length} skipped days'}',
              '第 ${i + 1} 週，目標 ${w.targetKg.toStringAsFixed(1)} kg${w.averageKg == null ? '' : '，實測 ${w.averageKg!.toStringAsFixed(1)} kg'}${selectedSkipped.isEmpty ? '' : '，跳過 ${selectedSkipped.length} 天'}',
            ),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => setState(
                () => selected =
                    start +
                    ((d.localPosition.dx - 8) / (b.maxWidth - 16) * n)
                        .round()
                        .clamp(1, n) -
                    1,
              ),
              child: CustomPaint(
                size: Size(b.maxWidth, 110),
                painter: _Lines(
                  p.targetAt(start),
                  weeks.sublist(start, start + n),
                  color,
                  c.onSurface,
                  grid: c.outlineVariant,
                  selected: i - start,
                  skippedWeeks: {
                    for (final (j, week)
                        in weeks.sublist(start, start + n).indexed)
                      if (skippedIn(week).isNotEmpty) j,
                  },
                  skippedColor: c.onSurfaceVariant,
                  surface: c.surface,
                ),
              ),
            ),
          ),
        ),
        Row(
          children: [
            IconButton(
              tooltip: t('Previous week', '上一週'),
              onPressed: i > 0 ? () => setState(() => selected = i - 1) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                t('Week ${i + 1}', '第 ${i + 1} 週'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            IconButton(
              tooltip: t('Next week', '下一週'),
              onPressed: i < weeks.length - 1
                  ? () => setState(() => selected = i + 1)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Text(
          '${dayKey(w.start)} – ${dayKey(w.end.isAfter(end) ? end : w.end)} · ${t('Target', '目標')} ${w.targetKg.toStringAsFixed(2)} kg',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: c.onSurfaceVariant,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          w.averageKg == null
              ? t('No actual average yet this week', '本週尚無實測平均')
              : t(
                  'Actual ${w.averageKg!.toStringAsFixed(2)} kg · Δ ${(w.averageKg! - w.targetKg) >= 0 ? '+' : '−'}${(w.averageKg! - w.targetKg).abs().toStringAsFixed(2)} kg vs target',
                  '實測 ${w.averageKg!.toStringAsFixed(2)} kg · 較目標 Δ ${(w.averageKg! - w.targetKg) >= 0 ? '+' : '−'}${(w.averageKg! - w.targetKg).abs().toStringAsFixed(2)} kg',
                ),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: w.averageKg == null ? c.onSurfaceVariant : color,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (selectedSkipped.isNotEmpty)
          Row(
            children: [
              const DayStateMarker(state: DayLogState.skipped),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  t(
                    '${selectedSkipped.length} skipped ${selectedSkipped.length == 1 ? 'day' : 'days'} this week',
                    '本週跳過 ${selectedSkipped.length} 天',
                  ),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (widget.onUndoSkippedDays != null)
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => widget.onUndoSkippedDays!(selectedSkipped),
                  child: Text(t('Undo skip', '復原跳過')),
                ),
            ],
          ),
        if (widget.targets != null) ...[
          Text(
            '${w.current && !calendarDay(widget.today).isAfter(end) ? t("Provisional · ", "暫定 · ") : ""}${w.samples} ${t("days", "天")} · ${w.averageKg == null ? "—" : "${w.averageKg!.toStringAsFixed(2)} kg (Δ ${(w.averageKg! - w.targetKg).toStringAsFixed(2)} kg)"}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: c.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (next != null)
            Text(
              '${t("Next week", "下週")} · ${weeks[i + 1].targetKg.toStringAsFixed(2)} kg · ${next.kcal.round()} kcal',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: c.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      ],
    );
  }
}

class _DashSample extends CustomPainter {
  const _DashSample(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (double x = 0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, size.height / 2),
        Offset(math.min(x + 4, size.width), size.height / 2),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DashSample old) => old.color != color;
}

class _Lines extends CustomPainter {
  _Lines(
    this.first,
    this.rows,
    this.goal,
    this.actual, {
    required this.grid,
    required this.selected,
    this.skippedWeeks = const {},
    this.skippedColor = const Color(0xff888888),
    this.surface = const Color(0xffffffff),
  });
  final double first;
  final List<PhaseWeek> rows;
  final Color goal, actual, grid, skippedColor, surface;
  final int selected;

  /// Visible week indexes containing a skipped weight day.
  final Set<int> skippedWeeks;
  @override
  void paint(Canvas canvas, Size size) {
    final values = [
      first,
      for (final w in rows) ...[w.targetKg, ?w.averageKg],
    ];
    final lo = values.reduce(math.min) - .2, hi = values.reduce(math.max) + .2;
    Offset xy(int i, double v) => Offset(
      8 + i * (size.width - 16) / rows.length,
      8 + (hi - v) / (hi - lo) * (size.height - 16),
    );
    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = 8.0 + (size.height - 16) * i / 3;
      canvas.drawLine(Offset(8, y), Offset(size.width - 8, y), gridPaint);
    }
    if (selected >= 0 && selected < rows.length) {
      final x = xy(selected + 1, rows[selected].targetKg).dx;
      canvas.drawLine(
        Offset(x, 4),
        Offset(x, size.height - 4),
        Paint()
          ..color = goal.withValues(alpha: .35)
          ..strokeWidth = 1,
      );
    }
    final pen = Paint()
      ..strokeWidth = 2
      ..color = goal;
    var last = xy(0, first);
    final path = Path()..moveTo(last.dx, last.dy);
    for (final (i, w) in rows.indexed) {
      last = xy(i + 1, w.targetKg);
      path.lineTo(last.dx, last.dy);
    }
    pen.style = PaintingStyle.stroke;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), pen);
      }
    }
    // Grey minus discs along the axis for weeks with a skipped day:
    // shape + color, so they never read as a data point.
    for (final i in skippedWeeks) {
      final center = Offset(xy(i + 1, lo).dx, size.height - 9);
      canvas.drawCircle(center, 5, Paint()..color = skippedColor);
      canvas.drawLine(
        center + const Offset(-2.4, 0),
        center + const Offset(2.4, 0),
        Paint()
          ..color = surface
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
      );
    }
    pen
      ..color = actual
      ..style = PaintingStyle.fill;
    Offset? prev;
    for (final (i, w) in rows.indexed) {
      if (w.averageKg == null) {
        prev = null;
        continue;
      }
      final pt = xy(i + 1, w.averageKg!);
      if (prev != null) {
        canvas.drawLine(prev, pt, pen);
      }
      canvas.drawCircle(pt, i == selected ? 4.5 : 3.5, pen);
      prev = pt;
    }
  }

  @override
  bool shouldRepaint(_Lines old) => true;
}

/// Plain text selector: bold + underline when selected, no pill.
class _TextChoice extends StatelessWidget {
  const _TextChoice({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Center(
            widthFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? c.primary : c.onSurfaceVariant,
                  decoration: selected ? TextDecoration.underline : null,
                  decorationColor: c.primary,
                  decorationThickness: 2,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
