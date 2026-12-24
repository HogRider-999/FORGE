import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';
import '../application/phase_plan.dart';
import '../data/weekly_plan.dart';
import 'metrics_page.dart';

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
      return const SizedBox.shrink();
    }
    final p =
        plans.where((p) => p.phase.start == selection).firstOrNull ??
        repo.planForDay(now) ??
        plans.last;
    return ForgePanel(
      child: Column(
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
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary
                      .withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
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
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (plans.length > 1)
            Wrap(
              children: [
                for (final x in plans)
                  ChoiceChip(
                    label: Text(dayKey(x.phase.start)),
                    selected: x == p,
                    onSelected: (_) =>
                        setState(() => selection = x.phase.start),
                  ),
              ],
            ),
          Text('${dayKey(p.phase.start)} – ${dayKey(p.end)}'),
          PhaseGraph(
            key: ValueKey(p.phase.start),
            plan: p.phase,
            today: now,
            logs: repo.weights(now),
            through: p.end,
            targets: repo.targetsForDay,
          ),
          TextButton.icon(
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
            icon: const Icon(Icons.add),
            label: Text(tr(context, 'Log weight', '記錄體重')),
          ),
        ],
      ),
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
    final color = switch (p.goal) {
      PhaseGoal.bulk => Colors.teal,
      PhaseGoal.cut => Colors.indigoAccent,
      PhaseGoal.maintain => c.primary,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.targets != null)
          Wrap(
            spacing: 6,
            children: [
              for (final r in [4, 12, 0])
                ChoiceChip(
                  label: Text(r == 0 ? t('All', '全期') : t('$r weeks', '$r 週')),
                  selected: range == r,
                  onSelected: (_) => setState(() => range = r),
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
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, b) => GestureDetector(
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
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              onPressed: i > 0 ? () => setState(() => selected = i - 1) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Text(t('Week ${i + 1}', '第 ${i + 1} 週')),
            IconButton(
              onPressed: i < weeks.length - 1
                  ? () => setState(() => selected = i + 1)
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Text(
          '${dayKey(w.start)} – ${dayKey(w.end.isAfter(end) ? end : w.end)} · ${w.targetKg.toStringAsFixed(2)} kg',
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: color.withValues(alpha: .35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  w.averageKg == null
                      ? Icons.hourglass_empty
                      : (w.averageKg! - w.targetKg).abs() < .05
                      ? Icons.check_circle_outline
                      : w.averageKg! > w.targetKg
                      ? Icons.arrow_upward
                      : Icons.arrow_downward,
                  size: 14,
                  color: color,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    w.averageKg == null
                        ? t('No actual average yet this week', '本週尚無實測平均')
                        : t(
                            'Actual ${w.averageKg!.toStringAsFixed(2)} kg · Δ ${(w.averageKg! - w.targetKg) >= 0 ? '+' : '−'}${(w.averageKg! - w.targetKg).abs().toStringAsFixed(2)} kg vs target',
                            '實測 ${w.averageKg!.toStringAsFixed(2)} kg · 較目標 Δ ${(w.averageKg! - w.targetKg) >= 0 ? '+' : '−'}${(w.averageKg! - w.targetKg).abs().toStringAsFixed(2)} kg',
                          ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (widget.targets != null) ...[
          Text(
            '${w.current && !calendarDay(widget.today).isAfter(end) ? t("Provisional · ", "暫定 · ") : ""}${w.samples} ${t("days", "天")} · ${w.averageKg == null ? "—" : "${w.averageKg!.toStringAsFixed(2)} kg (Δ ${(w.averageKg! - w.targetKg).toStringAsFixed(2)} kg)"}',
          ),
          if (next != null)
            Text(
              '${t("Next week", "下週")} · ${weeks[i + 1].targetKg.toStringAsFixed(2)} kg · ${next.kcal.round()} kcal',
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
    // Soft area under the actual-average line (per contiguous run).
    var run = <Offset>[];
    void flushRun() {
      if (run.length > 1) {
        final fill = Path()..moveTo(run.first.dx, size.height - 4);
        for (final pt in run) {
          fill.lineTo(pt.dx, pt.dy);
        }
        fill
          ..lineTo(run.last.dx, size.height - 4)
          ..close();
        canvas.drawPath(
          fill,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                actual.withValues(alpha: .16),
                actual.withValues(alpha: 0),
              ],
            ).createShader(Offset.zero & size),
        );
      }
      run = [];
    }

    for (final (i, w) in rows.indexed) {
      if (w.averageKg == null) {
        flushRun();
      } else {
        run.add(xy(i + 1, w.averageKg!));
      }
    }
    flushRun();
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
      if (i == selected) {
        canvas.drawCircle(pt, 8, Paint()..color = goal.withValues(alpha: .28));
      }
      canvas.drawCircle(pt, i == selected ? 4.5 : 3.5, pen);
      prev = pt;
    }
  }

  @override
  bool shouldRepaint(_Lines old) => true;
}
