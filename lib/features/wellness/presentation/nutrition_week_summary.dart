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
    required this.proteinGoalDays,
    required this.proteinGoalEligibleDays,
    required this.kcalOnTargetDays,
    required this.kcalEligibleDays,
    required this.bestDay,
  });

  /// Days with at least one food entry, out of the 7 shown.
  final int recordedDays;

  /// Mean of the recorded days only; null when nothing was logged.
  final NutritionTargets? average;

  /// Mean daily target over the recorded days that had a target, so the
  /// comparison is like-for-like even if the target changed mid-week.
  /// Null when no recorded day had a target.
  final NutritionTargets? targetAverage;

  /// Recorded days that met their protein target, out of
  /// [proteinGoalEligibleDays] (recorded days that had a target).
  /// Days without a record or a target count in neither number.
  final int proteinGoalDays;
  final int proteinGoalEligibleDays;

  /// Recorded days whose calories landed within ±10% of that day's
  /// target, out of [kcalEligibleDays] (recorded days with a positive
  /// kcal target). A weekly average can hide wild swings; this counts
  /// how often a single day actually landed near the goal.
  final int kcalOnTargetDays;
  final int kcalEligibleDays;

  /// The recorded day that landed closest to its own target: smallest
  /// calorie deviation plus protein shortfall (protein over target is
  /// never penalised), each as a fraction of that day's target. Null
  /// unless at least two recorded days had kcal and protein targets —
  /// with one day there is nothing to be "best" among. Ties go to the
  /// most recent day.
  final NutritionWeekDay? bestDay;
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
  final eligible = [
    for (final d in recorded)
      if (d.target != null) d,
  ];
  return NutritionWeekData(
    recordedDays: recorded.length,
    average: mean([for (final d in recorded) d.total!]),
    targetAverage: mean([for (final d in eligible) d.target!]),
    proteinGoalDays: eligible
        .where((d) => d.total!.protein >= d.target!.protein)
        .length,
    proteinGoalEligibleDays: eligible.length,
    kcalOnTargetDays: eligible
        .where(
          (d) =>
              d.target!.kcal > 0 &&
              (d.total!.kcal - d.target!.kcal).abs() <= d.target!.kcal * 0.1,
        )
        .length,
    kcalEligibleDays: eligible.where((d) => d.target!.kcal > 0).length,
    bestDay: () {
      final candidates = [
        for (final d in eligible)
          if (d.target!.kcal > 0 && d.target!.protein > 0) d,
      ];
      if (candidates.length < 2) return null;
      double score(NutritionWeekDay d) {
        final total = d.total!, target = d.target!;
        final proteinShort = target.protein - total.protein;
        return (total.kcal - target.kcal).abs() / target.kcal +
            (proteinShort > 0 ? proteinShort / target.protein : 0);
      }

      var best = candidates.first;
      for (final d in candidates.skip(1)) {
        if (score(d) <= score(best)) best = d;
      }
      return best;
    }(),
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
    // Bar scale for days without a target: the fullest logged day.
    final maxDayKcal = days.fold(
      0.0,
      (m, d) => (d.total?.kcal ?? 0) > m ? d.total!.kcal : m,
    );
    String n(double v) =>
        v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    String md(DateTime d) => '${d.month}/${d.day}';
    final rows = <(String, double, double?, String, Color, bool)>[
      if (avg != null) ...[
        ('kcal', avg.kcal, goal?.kcal, 'kcal', c.primary, false),
        (
          tr(context, 'Protein', '蛋白質'),
          avg.protein,
          goal?.protein,
          'g',
          dark ? const Color(0xffb2ee61) : const Color(0xff4d7c0f),
          true,
        ),
        (
          tr(context, 'Carbs', '碳水'),
          avg.carbs,
          goal?.carbs,
          'g',
          dark ? const Color(0xffe1b56b) : const Color(0xffb45309),
          false,
        ),
        (
          tr(context, 'Fat', '脂肪'),
          avg.fat,
          goal?.fat,
          'g',
          dark ? const Color(0xffa8baf9) : const Color(0xff1d4ed8),
          false,
        ),
      ],
    ];
    return ForgePanel(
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
                      final isToday =
                          WellnessRepository.dateKey(d.day) ==
                          WellnessRepository.dateKey(DateTime.now());
                      return Semantics(
                        button: true,
                        label:
                            '${local.formatMediumDate(d.day)} ${dayStateLabel(context, state)}'
                            '${d.total == null ? '' : tr(context, ', ${d.total!.kcal.round()} kcal, protein ${d.total!.protein.round()} g', '，${d.total!.kcal.round()} kcal，蛋白質 ${d.total!.protein.round()} g')}',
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
                                        : isToday
                                        ? c.primary
                                        : null,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 5),
                                // Daily kcal bar against that day's
                                // target (fullest day when no target);
                                // over target turns red, empty and
                                // skipped days show the bare track.
                                Builder(
                                  builder: (context) {
                                    const barHeight = 30.0;
                                    final total = d.total;
                                    final targetKcal = d.target?.kcal;
                                    final fraction = total == null
                                        ? 0.0
                                        : targetKcal != null && targetKcal > 0
                                        ? total.kcal / targetKcal
                                        : maxDayKcal > 0
                                        ? total.kcal / maxDayKcal
                                        : 0.0;
                                    final over =
                                        targetKcal != null &&
                                        targetKcal > 0 &&
                                        total != null &&
                                        total.kcal > targetKcal;
                                    return SizedBox(
                                      height: barHeight,
                                      child: Stack(
                                        alignment: Alignment.bottomCenter,
                                        children: [
                                          Container(
                                            width: 14,
                                            height: barHeight,
                                            decoration: BoxDecoration(
                                              color: c.outlineVariant
                                                  .withValues(alpha: .4),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                          ),
                                          if (fraction > 0)
                                            Container(
                                              width: 14,
                                              height: (barHeight * fraction)
                                                  .clamp(3.0, barHeight),
                                              decoration: BoxDecoration(
                                                color: over
                                                    ? c.error
                                                    : c.primary,
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                            ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                                const SizedBox(height: 5),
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
            const SizedBox(height: 12),
            Text(
              tr(context, 'No food logged in the last 7 days.', '近 7 天尚無飲食紀錄。'),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              tr(
                context,
                'Log a meal and this shows your daily average against target — empty days are never counted as 0.',
                '記錄一餐後，這裡會顯示每日平均與目標的差距；空白日不會以 0 計算。',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: c.onSurfaceVariant,
                height: 1.45,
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
                    // Percent plus signed gap to target. Over target
                    // is red except protein, where meeting or passing
                    // the goal is the point and reads lime instead.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Builder(
                          builder: (context) {
                            final delta = r.$2 - r.$3!;
                            final signed = delta > 0
                                ? '+${n(delta)}'
                                : delta < 0
                                ? '−${n(-delta)}'
                                : '0';
                            final good = r.$6 && delta >= 0;
                            final bad = !r.$6 && delta > 0;
                            return Text(
                              '${(r.$2 / r.$3! * 100).round()}% ($signed)',
                              maxLines: 1,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: bad
                                    ? c.error
                                    : good
                                    ? c.primary
                                    : c.onSurfaceVariant,
                                fontWeight: bad || good
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            );
                          },
                        ),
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
                  color: !r.$6 && r.$2 > r.$3! ? c.error : r.$5,
                  backgroundColor: c.outlineVariant.withValues(alpha: .55),
                  borderRadius: BorderRadius.circular(6),
                ),
              ],
            ],
            if (data.proteinGoalEligibleDays > 0) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 16,
                    color: data.proteinGoalDays > 0
                        ? c.primary
                        : c.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tr(
                        context,
                        'Protein goal met ${data.proteinGoalDays}/${data.proteinGoalEligibleDays} logged days',
                        '蛋白質達標 ${data.proteinGoalDays}/${data.proteinGoalEligibleDays} 天（有紀錄且有目標）',
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (data.kcalEligibleDays > 0) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.track_changes_outlined,
                    size: 16,
                    color: data.kcalOnTargetDays > 0
                        ? c.primary
                        : c.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tr(
                        context,
                        'Calories close to target (±10%) ${data.kcalOnTargetDays}/${data.kcalEligibleDays} logged days',
                        '熱量接近目標（±10% 內）${data.kcalOnTargetDays}/${data.kcalEligibleDays} 天（有紀錄且有目標）',
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (data.bestDay != null) ...[
              const SizedBox(height: 8),
              Builder(
                builder: (context) {
                  final best = data.bestDay!;
                  final zh =
                      Localizations.localeOf(context).languageCode == 'zh';
                  final weekday = (zh
                      ? const ['一', '二', '三', '四', '五', '六', '日']
                      : const [
                          'Mon',
                          'Tue',
                          'Wed',
                          'Thu',
                          'Fri',
                          'Sat',
                          'Sun',
                        ])[best.day.weekday - 1];
                  final label = zh
                      ? '${md(best.day)}（週$weekday）'
                      : '$weekday ${md(best.day)}';
                  final row = Row(
                    children: [
                      Icon(Icons.star_outline, size: 16, color: c.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          tr(
                            context,
                            'Closest to target: $label · '
                                '${n(best.total!.kcal)} kcal · '
                                'protein ${n(best.total!.protein)} g',
                            '最接近目標：$label · '
                                '${n(best.total!.kcal)} kcal · '
                                '蛋白質 ${n(best.total!.protein)} g',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: c.onSurfaceVariant,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      if (widget.onSelectDay != null)
                        Icon(
                          Icons.chevron_right,
                          size: 16,
                          color: c.onSurfaceVariant,
                        ),
                    ],
                  );
                  if (widget.onSelectDay == null) return row;
                  return InkWell(
                    splashColor: Colors.transparent,
                    highlightColor: Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => widget.onSelectDay!(best.day),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: row,
                    ),
                  );
                },
              ),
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
