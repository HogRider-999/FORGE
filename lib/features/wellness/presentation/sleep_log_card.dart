import 'dart:async';
import 'dart:ui' show FontFeature;
import 'package:material_ui/material_ui.dart';
import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';
import 'sleep_owl_images.dart';

class SleepLogCard extends StatefulWidget {
  const SleepLogCard({super.key, required this.database, required this.onChanged,
    required this.onSelectDay, this.selectedDay});
  final ForgeDatabase database;
  final VoidCallback onChanged;
  final ValueChanged<String> onSelectDay;
  final String? selectedDay;

  @override
  State<SleepLogCard> createState() => _SleepLogCardState();
}

class _SleepLogCardState extends State<SleepLogCard> with SingleTickerProviderStateMixin {
  late final AnimationController _breath = AnimationController(vsync: this,
    duration: const Duration(seconds: 2));
  late final Animation<double> _scale = _breath.drive(CurveTween(curve: Curves.easeInOut))
      .drive(Tween<double>(begin: 1, end: 1.035));
  Timer? _ticker;
  SleepLogState? _data;
  bool get _active => _data?.startedAt != null;
  SleepLogRepository get _repo => SleepLogRepository(widget.database);

  @override
  void initState() {
    super.initState();
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _active && TickerMode.of(context)) setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animate();
  }

  @override
  void didUpdateWidget(covariant SleepLogCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
    _animate();
  }

  void _load() {
    try { _data = _repo.read(); } catch (_) { _data = null; }
  }

  void _animate() {
    if (_active && !MediaQuery.of(context).disableAnimations && TickerMode.of(context)) {
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
    } else {
      _breath.stop();
      _breath.value = 0;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _breath.dispose();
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
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(context,
            'Sleep saved; existing daily duration retained.', '睡眠已儲存；保留原有每日時數。'))));
        }
      } else {
        _repo.start(now);
      }
      setState(_load);
      _animate();
      final day = stopping ? _data?.sessions.firstOrNull?.day : _data?.activeDay;
      if (day != null) widget.onSelectDay(day);
      widget.onChanged();
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr(context,
        'Could not save sleep. Check device time and retry.', '無法儲存睡眠，請檢查裝置時間後重試。'))));
    }
  }

  static String _clock(Duration duration) {
    final s = duration.isNegative ? 0 : duration.inSeconds;
    return [s ~/ 3600, (s ~/ 60) % 60, s % 60].map((n) => n.toString().padLeft(2, '0')).join(':');
  }

  String _date(String day) => MaterialLocalizations.of(context).formatMediumDate(DateTime.parse(day));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final data = _data;
    if (data == null) return ForgePanel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tr(context, 'Sleep log unavailable. Existing data was not changed.', '無法讀取睡眠紀錄，既有資料未被修改。')),
      TextButton(onPressed: () { setState(_load); _animate(); }, child: Text(tr(context, 'Retry', '重試'))),
    ]));
    final day = widget.selectedDay ?? data.sessions.firstOrNull?.day ?? WellnessRepository.dateKey(DateTime.now());
    final sessions = data.sessions.where((s) => s.day == day);
    final recorded = sessions.fold<Duration>(Duration.zero, (sum, s) => sum + s.duration);
    final raw = _active ? DateTime.now().toUtc().difference(data.startedAt!) : recorded;
    final elapsed = raw.isNegative ? Duration.zero : raw;
    final progress = (elapsed.inMilliseconds / const Duration(hours: 8).inMilliseconds).clamp(0.0, 1.0).toDouble();
    final action = _active ? tr(context, 'Stop sleep timer', '停止睡眠計時') : tr(context, 'Start sleep timer', '開始睡眠計時');
    final status = _active ? tr(context, 'Sleeping', '睡眠中') : tr(context, 'Ready', '待命');
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    final activeDay = data.activeDay ?? (data.startedAt == null ? day : WellnessRepository.dateKey(data.startedAt!.toLocal()));

    Widget owl(double size) => Semantics(button: true, label: action, onTap: _toggle,
      child: ExcludeSemantics(child: Material(color: Colors.transparent, child: InkWell(
        key: const ValueKey('sleep-owl'), customBorder: const CircleBorder(), onTap: _toggle,
        child: SizedBox.square(dimension: size, child: Stack(alignment: Alignment.center, children: [
          Positioned.fill(child: CircularProgressIndicator(value: progress, strokeWidth: 4,
            backgroundColor: colors.outlineVariant, color: colors.primary)),
          ScaleTransition(scale: _scale, child: SizedBox.square(dimension: size * .75,
            child: RepaintBoundary(child: AnimatedSwitcher(duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
              child: Image.memory(_active ? SleepOwlImages.asleep : SleepOwlImages.awake,
                key: ValueKey(_active), fit: BoxFit.contain, gaplessPlayback: true,
                excludeFromSemantics: true, filterQuality: FilterQuality.medium))))),
        ])),
      ))));

    Widget copy(bool centered) => Column(crossAxisAlignment: centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min, children: [
        Text(status, style: theme.textTheme.bodySmall?.copyWith(color: _active ? colors.primary : colors.onSurfaceVariant,
          fontWeight: FontWeight.w600), textAlign: centered ? TextAlign.center : TextAlign.start),
        const SizedBox(height: 5),
        FittedBox(fit: BoxFit.scaleDown, alignment: centered ? Alignment.center : AlignmentDirectional.centerStart,
          child: Text(_clock(elapsed), style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()]))),
        const SizedBox(height: 4),
        Text(_active ? tr(context, 'Tap owl to wake up', '點擊貓頭鷹結束睡眠') : tr(context, 'Tap owl to sleep', '點擊貓頭鷹開始睡眠'),
          style: theme.textTheme.bodySmall?.copyWith(color: colors.primary), textAlign: centered ? TextAlign.center : TextAlign.start),
        const SizedBox(height: 6),
        Text(tr(context, '8h goal', '8 小時目標'), style: theme.textTheme.bodySmall),
        if (_active && activeDay != day) Text('${tr(context, 'Started', '入睡')} · ${_date(activeDay)}', style: theme.textTheme.bodySmall),
      ]);

    return ForgePanel(padding: const EdgeInsets.all(14), child: LayoutBuilder(builder: (context, constraints) {
      final scaled = MediaQuery.textScalerOf(context).scale(14);
      final stack = constraints.maxWidth < 250 || scaled > 21;
      final size = (constraints.maxWidth * .35).clamp(82.0, 112.0).toDouble();
      if (stack) return Column(mainAxisSize: MainAxisSize.min, children: [owl(100), const SizedBox(height: 12), copy(true)]);
      return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [owl(size), const SizedBox(width: 14), Expanded(child: copy(false))]);
    }));
  }
}
