import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../core/skip_log.dart';
import '../../../infrastructure/forge_database.dart';

class SleepLogCard extends StatefulWidget {
  const SleepLogCard({
    super.key,
    required this.database,
    required this.onChanged,
    required this.onSelectDay,
    this.selectedDay,
  });
  final ForgeDatabase database;
  final VoidCallback onChanged;
  final ValueChanged<String> onSelectDay;
  final String? selectedDay;

  @override
  State<SleepLogCard> createState() => _SleepLogCardState();
}

class _SleepLogCardState extends State<SleepLogCard> {
  Timer? _ticker;

  SleepLogState? _data;
  bool get _active => _data?.startedAt != null;
  SleepLogRepository get _repo => SleepLogRepository(widget.database);

  @override
  void initState() {
    super.initState();
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _active && TickerMode.valuesOf(context).enabled) {
        setState(() {});
      }
    });
  }

  @override
  void didUpdateWidget(covariant SleepLogCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
  }

  void _load() {
    try {
      _data = _repo.read();
    } catch (_) {
      _data = null;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();

    super.dispose();
  }

  void _toggle() {
    if (_data == null) return;
    try {
      final stopping = _active;
      final now = DateTime.now();
      if (stopping) {
        final synced = _repo.stop(now);
        if (!synced) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                tr(
                  context,
                  'Sleep saved; existing daily duration retained.',
                  '睡眠已儲存；保留原有每日時數。',
                ),
              ),
            ),
          );
        }
      } else {
        _repo.start(now);
      }
      setState(_load);

      final day = stopping
          ? _data?.sessions.firstOrNull?.day
          : _data?.activeDay;
      if (day != null) widget.onSelectDay(day);
      widget.onChanged();
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              context,
              'Could not save sleep. Check device time and retry.',
              '無法儲存睡眠，請檢查裝置時間後重試。',
            ),
          ),
        ),
      );
    }
  }

  static String _clock(Duration duration) {
    final s = duration.isNegative ? 0 : duration.inSeconds;
    return [
      s ~/ 3600,
      (s ~/ 60) % 60,
      s % 60,
    ].map((n) => n.toString().padLeft(2, '0')).join(':');
  }

  String _date(String day) =>
      MaterialLocalizations.of(context).formatMediumDate(DateTime.parse(day));

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) {
      return ForgePanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                context,
                'Sleep log unavailable. Existing data was not changed.',
                '無法讀取睡眠紀錄，既有資料未被修改。',
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () {
                setState(_load);
              },
              child: Text(tr(context, 'Retry', '重試')),
            ),
          ],
        ),
      );
    }
    final day =
        widget.selectedDay ?? WellnessRepository.dateKey(DateTime.now());
    final sessions = data.sessions.where((s) => s.day == day);
    final recorded = sessions.fold<Duration>(
      Duration.zero,
      (sum, s) => sum + s.duration,
    );
    final raw = _active
        ? DateTime.now().toUtc().difference(data.startedAt!)
        : recorded;
    final elapsed = raw.isNegative ? Duration.zero : raw;

    final action = _active
        ? tr(context, 'Stop timer', '停止計時')
        : tr(context, 'Start sleep', '開始睡眠');
    final metric = WellnessRepository(widget.database).metrics(day)['sleep'];
    final minutes = metric is num ? (metric * 60).round() : recorded.inMinutes;
    final latest = sessions.firstOrNull;

    String clock(DateTime d) =>
        MaterialLocalizations.of(context)
            .formatTimeOfDay(TimeOfDay.fromDateTime(d.toLocal()));
    final bed = widget.database.preference('rhythm_bed') ?? '';
    final wake = widget.database.preference('rhythm_wake') ?? '';
    final theme = Theme.of(context), c = theme.colorScheme;
    final shownMinutes = _active ? elapsed.inMinutes : minutes;
    final hasData = _active || metric != null || sessions.isNotEmpty;
    return ForgePanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color:
                      (theme.brightness == Brightness.dark
                              ? const Color(0xff8b7cf6)
                              : const Color(0xff6d5bd0))
                          .withValues(alpha: .16),
                ),
                child: Icon(
                  Icons.nightlight_round,
                  // Pale lavender reads on dark; deepen it on light.
                  color: theme.brightness == Brightness.dark
                      ? const Color(0xffb7a8ff)
                      : const Color(0xff6d5bd0),
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  _active ? tr(context, 'Sleeping', '睡眠計時') : _date(day),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              _active
                  ? _clock(elapsed)
                  : !hasData
                  ? '—'
                  : '${minutes ~/ 60} h ${minutes % 60} min',
              style: const TextStyle(
                fontSize: 34,
                fontWeight: FontWeight.w700,
                letterSpacing: -1,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (!hasData)
            Text(
              SkipLog(widget.database).isSkipped(SkipKind.sleep, day)
                  ? tr(
                      context,
                      'Skipped — undo below, or log a session anyway.',
                      '已跳過 — 可在下方復原，或照常記錄。',
                    )
                  : tr(
                      context,
                      'Nothing logged yet — start the timer, or tap + to add a session.',
                      '尚無紀錄 — 開始計時，或點 + 手動新增。',
                    ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: c.onSurfaceVariant,
              ),
            )
          else ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: (shownMinutes / 480).clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: c.surfaceContainerHighest,
                color: theme.brightness == Brightness.dark
                    ? const Color(0xff8b7cf6)
                    : const Color(0xff6d5bd0),
                semanticsLabel: tr(context, 'Sleep goal progress', '睡眠目標進度'),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              tr(
                context,
                '${(shownMinutes / 480 * 100).clamp(0, 999).round()}% of 8h goal',
                '8 小時目標的 ${(shownMinutes / 480 * 100).clamp(0, 999).round()}%',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: c.onSurfaceVariant,
              ),
            ),
          ],
          if (!hasData &&
              day.compareTo(WellnessRepository.dateKey(DateTime.now())) <= 0)
            SkipLogRow(
              db: widget.database,
              kind: SkipKind.sleep,
              day: day,
              logged: false,
              onChanged: () {
                setState(_load);
                widget.onChanged();
              },
            ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              overlayColor: Colors.transparent,
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            key: const ValueKey('sleep-owl'),
            onPressed: _toggle,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _active ? Icons.stop_rounded : Icons.bedtime_outlined,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Flexible(child: Text(action, textAlign: TextAlign.center)),
              ],
            ),
          ),
          if (bed.isNotEmpty || wake.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                if (bed.isNotEmpty)
                  Text(
                    '${tr(context, "Target bedtime", "預計就寢")} $bed',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                if (wake.isNotEmpty)
                  Text(
                    '${tr(context, "Target wake-up", "預計起床")} $wake',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final x in [
                (
                  tr(context, 'Latest bedtime', '最近入睡'),
                  _active ? data.startedAt : latest?.startedAt,
                ),
                (
                  tr(context, 'Wake up', '起床'),
                  _active ? null : latest?.endedAt,
                ),
              ])
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        x.$1,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: c.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        x.$2 == null ? '—' : clock(x.$2!),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
