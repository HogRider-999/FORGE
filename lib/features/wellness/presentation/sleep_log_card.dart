import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';
import '../../../core/today_art.dart';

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

class _SleepLogCardState extends State<SleepLogCard>
    with SingleTickerProviderStateMixin {
  late final breath = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncBreath();
  }

  void syncBreath() {
    if (_active && !MediaQuery.disableAnimationsOf(context)) {
      if (!breath.isAnimating) {
        breath.repeat(reverse: true);
      }
    } else {
      breath.reset();
    }
  }

  Timer? _ticker;
  int _minute = minuteNow();
  static int minuteNow() {
    final d = DateTime.now();
    return d.hour * 60 + d.minute;
  }

  SleepLogState? _data;
  bool get _active => _data?.startedAt != null;
  SleepLogRepository get _repo => SleepLogRepository(widget.database);

  @override
  void initState() {
    super.initState();
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      final minute = minuteNow();
      if (mounted &&
          (_active || minute != _minute) &&
          TickerMode.valuesOf(context).enabled) {
        setState(() {
          _minute = minute;
        });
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
    breath.dispose();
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
      syncBreath();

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
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: CustomPaint(
            painter: MoonArt(minute: _minute),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 121, 18, 17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _active ? tr(context, 'Sleeping', '睡眠計時') : _date(day),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xffe1d4fa),
                      fontSize: 13,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _active
                          ? _clock(elapsed)
                          : metric == null && sessions.isEmpty
                          ? '—'
                          : '${minutes ~/ 60} h ${minutes % 60} min',
                      style: const TextStyle(
                        fontSize: 38,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1,
                        color: Colors.white,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  if (!_active && metric == null && sessions.isEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      tr(
                        context,
                        'No sleep logged for this day yet',
                        '這天還沒有睡眠紀錄',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xffbbb0d4),
                        fontSize: 12,
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ((_active ? elapsed.inMinutes : minutes) / 480)
                            .clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: Colors.white.withValues(alpha: .16),
                        color: const Color(0xffc2a5ff),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tr(
                        context,
                        '${((_active ? elapsed.inMinutes : minutes) / 480 * 100).clamp(0, 999).round()}% of 8h goal',
                        '8 小時目標的 ${((_active ? elapsed.inMinutes : minutes) / 480 * 100).clamp(0, 999).round()}%',
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xffd9cdf5),
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      overlayColor: Colors.transparent,
                      backgroundColor: const Color(0xffc2a5ff),
                      foregroundColor: const Color(0xff25163d),
                      minimumSize: const Size(0, 46),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    key: const ValueKey('sleep-owl'),
                    onPressed: _toggle,
                    icon: ScaleTransition(
                      scale: Tween<double>(begin: 1, end: 1.08).animate(breath),
                      child: Icon(
                        _active ? Icons.stop_rounded : Icons.bedtime_outlined,
                      ),
                    ),
                    label: Text(action),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (bed.isNotEmpty || wake.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                if (bed.isNotEmpty)
                  Text('${tr(context, "Target bedtime", "預計就寢")} $bed'),
                if (wake.isNotEmpty)
                  Text('${tr(context, "Target wake-up", "預計起床")} $wake'),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xff1c172b),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xff362d49)),
          ),
          child: Row(
            children: [
              for (final x in [
                (
                  tr(context, 'Latest bedtime', '最近入睡'),
                  _active ? data.startedAt : latest?.startedAt,
                  Icons.bedtime_outlined,
                ),
                (
                  tr(context, 'Wake up', '起床'),
                  _active ? null : latest?.endedAt,
                  Icons.wb_sunny_outlined,
                ),
              ])
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(x.$3, size: 14, color: const Color(0xffc2a5ff)),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              x.$1,
                              style: const TextStyle(
                                color: Color(0xffbbb0d4),
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        x.$2 == null ? '—' : clock(x.$2!),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
