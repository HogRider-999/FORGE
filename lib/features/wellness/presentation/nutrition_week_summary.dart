import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../core/skip_log.dart';
import '../../../infrastructure/forge_database.dart';
import '../data/weekly_plan.dart';

/// One day of the week view. A null [total] means nothing was logged
/// that day; it is excluded from every average, never counted as 0.
typedef NutritionWeekDay = ({
  DateTime day,
  NutritionTargets? total,
  NutritionTargets? target,
});

class NutritionWeekData {
  const NutritionWeekData({
    required this.recordedDays,
    required this.average,
    required this.targetAverage,
  });

  /// Days with at least one food entry, out of the 7 shown.
  final int recordedDays;

  /// Mean of the recorded days only; null when nothing was logged.
  final NutritionTargets? average;

  /// Mean daily target over the recorded days that had a target, so the
  /// comparison is like-for-like even if the target changed mid-week.
  /// Null when no recorded day had a target.
  final NutritionTargets? targetAverage;
}

NutritionWeekData computeNutritionWeek(List<NutritionWeekDay> days) {
  final recorded = days.where((d) => d.total != null).toList();
  NutritionTargets? mean(List<NutritionTargets> rows) => rows.isEmpty
      ? null
      : NutritionTargets(
          rows.fold(0.0, (a, r) => a + r.kcal) / rows.length,
          rows.fold(0.0, (a, r) => a + r.protein) / rows.length,
          rows.fold(0.0, (a, r) => a + r.carbs) / rows.length,
          rows.fold(0.0, (a, r) => a + r.fat) / rows.length,
        );
  return NutritionWeekData(
    recordedDays: recorded.length,
    average: mean([for (final d in recorded) d.total!]),
    targetAverage: mean([
      for (final d in recorded)
        if (d.target != null) d.target!,
    ]),
  );
}

/// Read-only 7-day average ending on [endDay] (the day selected on the
/// nutrition page). Writes nothing; targets come from
/// [WellnessRepository.targetsForDay] via the weekly-plan extension.
class NutritionWeekSummary extends StatefulWidget {
  const NutritionWeekSummary({
    super.key,
    required this.repo,
    required this.endDay,
    this.onSelectDay,
  });
  final WellnessRepository repo;
  final DateTime endDay;

  /// Jump to a day's food log. When null (current nutrition page),
  /// logged days are display-only and skipped/empty days still offer
  /// undo/skip from the sheet, so no state is a dead end.
  final ValueChanged<DateTime>? onSelectDay;

  @override
  State<NutritionWeekSummary> createState() => _NutritionWeekSummaryState();
}

class _NutritionWeekSummaryState extends State<NutritionWeekSummary> {
  @override
  Widget build(BuildContext context) {
    final repo = widget.repo, endDay = widget.endDay;
    final theme = Theme.of(context), c = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final end = DateTime(endDay.year, endDay.month, endDay.day);
    final days = <NutritionWeekDay>[
      for (var i = 6; i >= 0; i--)
        () {
          final day = DateTime(end.year, end.month, end.day - i);
          final key = WellnessRepository.dateKey(day);
          return (
            day: day,
            // totals() returns 0 for an empty day, so existence of an
            // entry is what marks a day as recorded.
            total: repo.foods(key).isEmpty ? null : repo.totals(key),
            target: repo.targetsForDay(day),
          );
        }(),
    ];
    final data = computeNutritionWeek(days);
    final avg = data.average, goal = data.targetAverage;
    String n(double v) =>
        v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    String md(DateTime d) => '${d.month}/${d.day}';
    final rows = <(String, double, double?, String, Color)>[
      if (avg != null) ...[
        ('kcal', avg.kcal, goal?.kcal, 'kcal', c.primary),
        (
          tr(context, 'Protein', '蛋白質'),
          avg.protein,
          goal?.protein,
          'g',
          dark ? const Color(0xffb2ee61) : const Color(0xff4d7c0f),
        ),
        (
          tr(context, 'Carbs', '碳水'),
          avg.carbs,
          goal?.carbs,
          'g',
          dark ? const Color(0xffe1b56b) : const Color(0xffb45309),
        ),
        (
          tr(context, 'Fat', '脂肪'),
          avg.fat,
          goal?.fat,
          'g',
          dark ? const Color(0xffa8baf9) : const Color(0xff1d4ed8),
        ),
      ],
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        // Same flat surface as the rest of the nutrition page.
        color: dark ? const Color(0xff151815) : c.surface,
        border: Border.all(color: c.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  tr(context, 'Last 7 days · daily average', '近 7 天 · 每日平均'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    '${data.recordedDays}/7 ${tr(context, 'days logged', '天有紀錄')}',
                    maxLines: 1,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: c.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${md(days.first.day)} – ${md(days.last.day)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: c.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 10),
          // Seven day cells, three states: logged (lime dot), skipped
          // (grey minus disc), empty (hollow ring). Tapping a skipped
          // or empty day opens undo/skip; a logged day jumps to its
          // log when the host wires onSelectDay.
          Row(
            children: [
              for (final d in days)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final key = WellnessRepository.dateKey(d.day);
                      final state = SkipLog(repo.database).stateFor(
                        SkipKind.nutrition,
                        key,
                        logged: d.total != null,
                      );
                      final local = MaterialLocalizations.of(context);
                      return Semantics(
                        button: true,
                        label:
                            '${local.formatMediumDate(d.day)} ${dayStateLabel(context, state)}',
                        child: InkWell(
                          splashColor: Colors.transparent,
                          highlightColor: Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          onTap: () {
                            final now = DateTime.now();
                            if (d.day.isAfter(
                              DateTime(now.year, now.month, now.day),
                            )) {
                              return;
                            }
                            if (state == DayLogState.logged) {
                              widget.onSelectDay?.call(d.day);
                            } else {
                              showSkipDaySheet(
                                context,
                                db: repo.database,
                                kind: SkipKind.nutrition,
                                day: key,
                                onChanged: () => setState(() {}),
                                onOpenDay: widget.onSelectDay == null
                                    ? null
                                    : () => widget.onSelectDay!(d.day),
                              );
                            }
                          },
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 56),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  local.narrowWeekdays[d.day.weekday % 7],
                                  maxLines: 1,
                                  softWrap: false,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: c.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${d.day.day}',
                                  maxLines: 1,
                                  softWrap: false,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: state == DayLogState.skipped
                                        ? c.onSurfaceVariant
                                        : null,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 4),
                                DayStateMarker(state: state),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const DayStateLegend(),
          if (avg == null) ...[
            const SizedBox(height: 10),
            Text(
              tr(context, 'No food logged in the last 7 days.', '近 7 天尚無飲食紀錄。'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: c.onSurfaceVariant,
              ),
            ),
          ] else ...[
            const SizedBox(height: 12),
            for (final (i, r) in rows.indexed) ...[
              if (i > 0) const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  SizedBox(
                    width:
                        64 *
                        MediaQuery.textScalerOf(context)
                            .scale(1)
                            .clamp(1.0, 1.6),
                    child: Text(
                      r.$1,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${n(r.$2)} ${r.$4}',
                        maxLines: 1,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  if (r.$3 != null) ...[
                    const SizedBox(width: 6),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '/ ${n(r.$3!)} ${r.$4}',
                          maxLines: 1,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: c.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${(r.$2 / r.$3! * 100).round()}%',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: r.$2 > r.$3! ? c.error : c.onSurfaceVariant,
                        fontWeight: r.$2 > r.$3!
                            ? FontWeight.w700
                            : FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
              if (r.$3 != null && r.$3! > 0) ...[
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value: (r.$2 / r.$3!).clamp(0.0, 1.0).toDouble(),
                  minHeight: 5,
                  color: r.$2 > r.$3! ? c.error : r.$5,
                  backgroundColor: c.outlineVariant.withValues(alpha: .55),
                  borderRadius: BorderRadius.circular(6),
                ),
              ],
            ],
            if (data.recordedDays < 7) ...[
              const SizedBox(height: 12),
              Text(
                tr(
                  context,
                  'Average of logged days only — empty days are not counted as 0.',
                  '僅平均有紀錄的日子，空白日不以 0 計算。',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
