import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../core/skip_log.dart';
import '../../../infrastructure/forge_database.dart';
import 'sleep_log_card.dart';
import 'sleep_session_editor.dart';

/// Average bedtime (minutes after midnight, local) over the longest
/// session of each day in [sessions] — a short nap must not drag the
/// average. Times after midnight count as past 24:00 before averaging,
/// so 23:30 and 00:30 average to 00:00, not noon. Null when empty.
int? averageBedtimeMinutes(List<SleepSession> sessions) {
  final longest = <String, SleepSession>{};
  for (final s in sessions) {
    final old = longest[s.day];
    if (old == null || s.hours > old.hours) longest[s.day] = s;
  }
  if (longest.isEmpty) return null;
  var total = 0;
  for (final s in longest.values) {
    final start = s.startedAt.toLocal();
    var minutes = start.hour * 60 + start.minute;
    if (minutes < 12 * 60) minutes += 24 * 60;
    total += minutes;
  }
  return (total / longest.length).round() % (24 * 60);
}

/// Total hours slept short of the 8h goal across [loggedNights] only.
/// Unlogged nights are unknown, never counted as zero sleep.
double sleepShortfallHours(List<double> loggedNights) =>
    loggedNights.fold(0.0, (sum, h) => sum + (h < 8 ? 8 - h : 0));

class SleepInsightSection extends StatelessWidget {
  const SleepInsightSection({
    super.key,
    required this.database,
    required this.date,
    required this.onSelect,
    required this.onChanged,
    required this.onPickDate,
    required this.onEditWeight,
  });
  final ForgeDatabase database;
  final DateTime date;
  final ValueChanged<DateTime> onSelect;
  final VoidCallback onChanged, onPickDate, onEditWeight;

  static DateTime shift(DateTime d, int offset) =>
      DateTime(d.year, d.month, d.day + offset);
  static String keyFor(DateTime d) => WellnessRepository.dateKey(d);
  static String duration(double h) {
    final minutes = (h * 60).round();
    return '${minutes ~/ 60}h ${minutes % 60}m';
  }

  static double? finite(Object? v) =>
      v is num && v.isFinite && v >= 0 ? v.toDouble() : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context),
        c = theme.colorScheme,
        local = MaterialLocalizations.of(context);
    final repo = WellnessRepository(database);
    SleepLogState? sleep;
    try {
      sleep = SleepLogRepository(database).read();
    } catch (_) {
      sleep = null;
    }
    final sessions = sleep?.sessions ?? const <SleepSession>[];
    final selected = keyFor(date);
    final days = List.generate(7, (i) => shift(date, i - 6));
    final rows = [for (final d in days) repo.metrics(keyFor(d))];
    final totals = <String, double>{};
    for (final s in sessions) {
      totals.update(s.day, (h) => h + s.hours, ifAbsent: () => s.hours);
    }
    final values = [
      for (var i = 0; i < 7; i++)
        finite(rows[i]['sleep']) ?? totals[keyFor(days[i])],
    ];
    final skippedDays = SkipLog(database).skippedDays(SkipKind.sleep);
    final logged = values.whereType<double>().toList();
    final average = logged.isEmpty
        ? null
        : logged.fold<double>(0, (a, b) => a + b) / logged.length;
    final daily = values.last, weight = finite(rows.last['weight']);
    final recent = [...sessions]
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    final maxHours = math
        .max(10.0, logged.fold<double>(0, (a, b) => math.max(a, b).toDouble()))
        .toDouble();
    final goal = daily == null ? '—' : '${(daily / 8 * 100).round()}%';
    // Same 7-day window as the trend: average bedtime from the
    // sessions in it, shortfall from the logged nightly totals.
    final weekKeys = {for (final d in days) keyFor(d)};
    final bedtime = averageBedtimeMinutes([
      for (final s in sessions)
        if (weekKeys.contains(s.day)) s,
    ]);
    final shortfall = sleepShortfallHours(logged);
    String fmtDay(DateTime d) => local.formatMediumDate(d);
    String stamp(DateTime d) =>
        local.formatTimeOfDay(TimeOfDay.fromDateTime(d.toLocal()));
    String shortDay(DateTime d) => local.narrowWeekdays[d.weekday % 7];
    Widget metric(
      String name,
      String value, {
      String? note,
      VoidCallback? onTap,
      bool accent = false,
    }) {
      final body = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                value,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: accent ? c.primary : c.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (note != null) ...[
                const SizedBox(height: 3),
                Text(
                  note,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: onTap == null ? c.onSurfaceVariant : c.primary,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
      if (onTap == null) return body;
      return InkWell(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        onTap: onTap,
        child: body,
      );
    }

    Future<void> editSession(SleepSession s) async {
      final result = await showSleepSessionEditor(
        context,
        database,
        DateTime.parse(s.day),
        session: s,
      );
      if (context.mounted && result != null) {
        onSelect(DateTime.parse(result));
        onChanged();
      }
    }

    Widget sessionRow(SleepSession s) => InkWell(
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      onTap: () => editSession(s),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fmtDay(DateTime.parse(s.day)),
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${stamp(s.startedAt)} – ${stamp(s.endedAt)}',
                      style: theme.textTheme.bodySmall,
                    ),
                    if (keyFor(s.startedAt.toLocal()) != s.day)
                      Text(
                        '${tr(context, 'Bedtime', '入睡')} · ${fmtDay(s.startedAt.toLocal())}',
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  duration(s.hours),
                  textAlign: TextAlign.end,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              Icon(Icons.chevron_right, size: 18, color: c.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
    void allSessions() => showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(tr(context, 'Sleep history', '睡眠歷史')),
        content: SizedBox(
          width: 440,
          height: math.min(380.0, MediaQuery.sizeOf(dialogContext).height * .5),
          child: ListView.separated(
            itemCount: recent.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final s = recent[i];
              return ListTile(
                contentPadding: EdgeInsets.zero,
                minTileHeight: 56,
                title: Text(fmtDay(DateTime.parse(s.day))),
                subtitle: Text(
                  '${stamp(s.startedAt)} – ${stamp(s.endedAt)}\n${duration(s.hours)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(dialogContext);
                  editSession(s);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(tr(context, 'Close', '關閉')),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: tr(context, 'Previous day', '前一天'),
              onPressed: () => onSelect(shift(date, -1)),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: TextButton(
                onPressed: onPickDate,
                child: Column(
                  children: [
                    Text(
                      fmtDay(date),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      tr(context, 'Wake-up date', '起床日期'),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: tr(context, 'Next day', '後一天'),
              onPressed: () => onSelect(shift(date, 1)),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SleepLogCard(
          database: database,
          selectedDay: selected,
          onChanged: onChanged,
          onSelectDay: (day) => onSelect(DateTime.parse(day)),
        ),
        const SizedBox(height: 22),
        ForgeSection(title: tr(context, 'Sleep trend', '睡眠趨勢')),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(context, '7-day average · logged nights', '七日平均 · 已記錄日期'),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 5),
            Text(
              average == null ? '—' : duration(average),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 8),
            if (logged.isEmpty)
              Text(
                tr(
                  context,
                  'Log a night to see your pattern.',
                  '記錄一晚，就能開始看規律。',
                ),
                style: theme.textTheme.bodySmall,
              )
            else
              Text(
                [
                  tr(
                    context,
                    '${logged.length}/7 nights logged',
                    '已記錄 ${logged.length}/7 晚',
                  ),
                  tr(
                    context,
                    '${logged.where((h) => h >= 8).length} nights ≥ 8h',
                    '${logged.where((h) => h >= 8).length} 晚達 8 小時',
                  ),
                  tr(
                    context,
                    'Best ${duration(logged.reduce(math.max))}',
                    '最佳 ${duration(logged.reduce(math.max))}',
                  ),
                ].join('  ·  '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                ),
              ),
            if (logged.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                [
                  if (bedtime != null)
                    tr(
                      context,
                      'Avg bedtime ${local.formatTimeOfDay(TimeOfDay(hour: bedtime ~/ 60, minute: bedtime % 60))}',
                      '平均入睡 ${local.formatTimeOfDay(TimeOfDay(hour: bedtime ~/ 60, minute: bedtime % 60))}',
                    ),
                  shortfall > 0
                      ? tr(
                          context,
                          '${duration(shortfall)} short of 8h on logged nights',
                          '已記錄晚上共少睡 ${duration(shortfall)}',
                        )
                      : tr(
                          context,
                          'Every logged night reached 8h',
                          '已記錄的晚上都達 8 小時',
                        ),
                ].join('  ·  '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: c.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
            const SizedBox(height: 12),
            SizedBox(
              height: 103 + 40 * MediaQuery.textScalerOf(context).scale(1),
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 26 + (1 - 8 / maxHours) * 72,
                    child: SizedBox(
                      height: 1,
                      child: CustomPaint(painter: _GoalLine(c.outline)),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: Semantics(
                            button: true,
                            label:
                                '${fmtDay(days[i])} ${values[i] != null
                                    ? duration(values[i]!)
                                    : skippedDays.contains(keyFor(days[i]))
                                    ? tr(context, 'Skipped', '已跳過')
                                    : tr(context, 'No record', '未記錄')}',
                            child: InkWell(
                              splashColor: Colors.transparent,
                              highlightColor: Colors.transparent,
                              onTap: () => onSelect(days[i]),
                              borderRadius: BorderRadius.circular(8),
                              child: Column(
                                children: [
                                  SizedBox(
                                    height: 26,
                                    child: Center(
                                      child:
                                          values[i] == null &&
                                              skippedDays.contains(
                                                keyFor(days[i]),
                                              )
                                          ? Icon(
                                              Icons.remove,
                                              size: 16,
                                              color: c.onSurfaceVariant,
                                            )
                                          : FittedBox(
                                              fit: BoxFit.scaleDown,
                                              child: Text(
                                                values[i]?.toStringAsFixed(1) ??
                                                    '—',
                                                style: theme.textTheme.bodySmall
                                                    ?.copyWith(
                                                      fontFeatures: const [
                                                        FontFeature.tabularFigures(),
                                                      ],
                                                      color: i == 6
                                                          ? c.primary
                                                          : null,
                                                      fontWeight: i == 6
                                                          ? FontWeight.w700
                                                          : null,
                                                    ),
                                              ),
                                            ),
                                    ),
                                  ),
                                  SizedBox(
                                    height: 72,
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: AnimatedContainer(
                                        duration:
                                            MediaQuery.disableAnimationsOf(
                                              context,
                                            )
                                            ? Duration.zero
                                            : const Duration(milliseconds: 450),
                                        curve: Curves.easeOutCubic,
                                        width: 22,
                                        height: values[i] == null
                                            ? (skippedDays.contains(
                                                    keyFor(days[i]),
                                                  )
                                                  ? 14
                                                  : 3)
                                            : math
                                                  .max(
                                                    4.0,
                                                    values[i]! / maxHours * 72,
                                                  )
                                                  .toDouble(),
                                        decoration: BoxDecoration(
                                          color: values[i] == null
                                              ? (skippedDays.contains(
                                                      keyFor(days[i]),
                                                    )
                                                    ? c.onSurfaceVariant
                                                    : c.outlineVariant)
                                              : c.primary.withValues(
                                                  alpha: i == 6 ? 1 : .45,
                                                ),
                                          borderRadius:
                                              const BorderRadius.vertical(
                                                top: Radius.circular(2),
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  SizedBox(
                                    height:
                                        40 *
                                        MediaQuery.textScalerOf(context)
                                            .scale(1),
                                    child: Column(
                                      children: [
                                        Text(
                                          shortDay(days[i]),
                                          maxLines: 1,
                                          softWrap: false,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color:
                                                    keyFor(days[i]) ==
                                                        keyFor(DateTime.now())
                                                    ? c.primary
                                                    : null,
                                                fontWeight:
                                                    keyFor(days[i]) ==
                                                        keyFor(DateTime.now())
                                                    ? FontWeight.w700
                                                    : null,
                                              ),
                                        ),
                                        Text(
                                          '${days[i].day}',
                                          maxLines: 1,
                                          softWrap: false,
                                          style: theme.textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const DayStateLegend(),
                Text(
                  tr(context, 'Dashed line · 8h goal', '虛線 · 八小時目標'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 22),
        ForgeSection(title: tr(context, 'Dashboard', '每日總覽')),
        LayoutBuilder(
          builder: (context, b) {
            final columns =
                b.maxWidth < 255 ||
                    MediaQuery.textScalerOf(context).scale(14) > 21
                ? 1
                : 2;
            final items = [
              metric(
                tr(context, 'Duration', '睡眠時數'),
                daily == null ? '—' : duration(daily),
              ),
              metric(tr(context, 'Goal', '目標'), '8h'),
              metric(
                tr(context, 'Goal status', '目標達成'),
                goal,
                note: daily == null
                    ? tr(context, 'Log sleep to see progress', '記錄睡眠後顯示進度')
                    : daily >= 8
                    ? tr(context, 'Goal reached', '已達目標')
                    : tr(
                        context,
                        '${duration(8 - daily)} to go',
                        '還差 ${duration(8 - daily)}',
                      ),
                accent: daily != null && daily >= 8,
              ),
              metric(
                tr(context, 'Weight', '體重'),
                weight == null ? '—' : '${weight.toStringAsFixed(1)} kg',
                note: weight == null
                    ? tr(context, '+ Log', '＋ 記錄')
                    : tr(context, 'Edit', '編輯'),
                onTap: onEditWeight,
              ),
            ];
            return Column(
              children: [
                for (var i = 0; i < items.length; i += columns) ...[
                  if (i > 0) const Divider(height: 1),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var j = 0; j < columns; j++)
                        Expanded(
                          child: i + j < items.length
                              ? items[i + j]
                              : const SizedBox.shrink(),
                        ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 22),
        ForgeSection(
          title: tr(context, 'Recent sessions', '近期睡眠'),
          action: recent.isEmpty
              ? null
              : TextButton(
                  onPressed: allSessions,
                  child: Text(tr(context, 'See all', '查看全部')),
                ),
        ),
        recent.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(context, 'No sleep sessions yet.', '尚無睡眠區間紀錄。'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: c.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: () async {
                        final result = await showSleepSessionEditor(
                          context,
                          database,
                          date,
                        );
                        if (context.mounted && result != null) {
                          onSelect(DateTime.parse(result));
                          onChanged();
                        }
                      },
                      child: Text(tr(context, 'Log a sleep session', '記錄睡眠區間')),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  for (var i = 0; i < math.min(2, recent.length); i++) ...[
                    if (i > 0) const Divider(height: 1),
                    sessionRow(recent[i]),
                  ],
                ],
              ),
      ],
    );
  }
}

class _GoalLine extends CustomPainter {
  const _GoalLine(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(
        Offset(x, .5),
        Offset(math.min(x + 4, size.width), .5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GoalLine oldDelegate) =>
      oldDelegate.color != color;
}
