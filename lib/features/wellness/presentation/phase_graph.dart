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

class PlanProgress extends StatefulWidget {
  const PlanProgress({super.key, required this.repo});
  final WellnessRepository repo;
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
              switch (p.phase.goal) {
                PhaseGoal.bulk => tr(context, 'Bulk', '增肌'),
                PhaseGoal.cut => tr(context, 'Cut', '減脂'),
                PhaseGoal.maintain => tr(context, 'Maintain', '維持'),
              },
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.primary,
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
          through: p.end,
          targets: repo.targetsForDay,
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
  });
  final PhasePlan plan;
  final Map<DateTime, double> logs;
  final DateTime today;
  final DateTime? through;
  final NutritionTargets? Function(DateTime)? targets;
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
    final w = weeks[i],
        n = range == 0 ? weeks.length : math.min(range, weeks.length);
    final start = (i - n + 1).clamp(0, weeks.length - n);
    final next = i + 1 < weeks.length
        ? widget.targets?.call(weeks[i + 1].start)
        : null;
    final c = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = switch (p.goal) {
      PhaseGoal.bulk =>
        dark ? const Color(0xff2dd4bf) : const Color(0xff0f766e),
      PhaseGoal.cut => dark ? const Color(0xffa5b4fc) : const Color(0xff4f46e5),
      PhaseGoal.maintain => c.primary,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.targets != null)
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
              'Week ${i + 1}, target ${w.targetKg.toStringAsFixed(1)} kg${w.averageKg == null ? '' : ', actual ${w.averageKg!.toStringAsFixed(1)} kg'}',
              '第 ${i + 1} 週，目標 ${w.targetKg.toStringAsFixed(1)} kg${w.averageKg == null ? '' : '，實測 ${w.averageKg!.toStringAsFixed(1)} kg'}',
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
  });
  final double first;
  final List<PhaseWeek> rows;
  final Color goal, actual, grid;
  final int selected;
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
