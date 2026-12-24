import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';
import 'sleep_insight_section.dart';
import 'sleep_session_editor.dart';

typedef _Metric = (
  String key,
  String en,
  String zh,
  String unit,
  double min,
  double max,
  bool integer,
);
const _physique = <_Metric>[
  ('weight', 'Weight', '體重', 'kg', 1, 500, false),
  ('body_fat', 'Body fat', '體脂率', '%', 0, 100, false),
  ('waist', 'Waist', '腰圍', 'cm', 1, 500, false),
];
const _recovery = <_Metric>[
  ('sleep', 'Sleep duration', '睡眠時長', 'h', 0, 24, false),
  ('sleep_quality', 'Sleep quality', '睡眠品質', '/5', 1, 5, true),
  ('energy', 'Energy', '精神', '/5', 1, 5, true),
  ('fatigue', 'Fatigue', '疲勞', '/5', 1, 5, true),
  ('stress', 'Stress', '壓力', '/5', 1, 5, true),
  ('soreness', 'Muscle soreness', '肌肉痠痛', '/5', 1, 5, true),
  ('heart_rate', 'Resting heart rate', '靜息心率', 'bpm', 1, 300, true),
  ('hrv', 'HRV', '心率變異度', 'ms', 0, 1000, false),
  ('steps', 'Steps', '步數', '', 0, 1000000, true),
  ('water', 'Water intake', '飲水量', 'L', 0, 100, false),
];
IconData _metricIcon(String key) => switch (key) {
  'weight' => Icons.monitor_weight_outlined,
  'body_fat' => Icons.percent_outlined,
  'waist' => Icons.straighten_outlined,
  'sleep' || 'sleep_quality' => Icons.bedtime_outlined,
  'energy' => Icons.bolt_outlined,
  'fatigue' => Icons.battery_2_bar_outlined,
  'stress' => Icons.psychology_outlined,
  'soreness' => Icons.healing_outlined,
  'heart_rate' => Icons.favorite_border,
  'hrv' => Icons.show_chart,
  'steps' => Icons.directions_walk,
  'water' => Icons.water_drop_outlined,
  _ => Icons.insights_outlined,
};
String _value(Object? value) => value is num
    ? value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1)
    : '—';

class MetricsPage extends StatefulWidget {
  const MetricsPage({
    super.key,
    required this.database,
    required this.recovery,
  });
  final ForgeDatabase database;
  final bool recovery;
  @override
  State<MetricsPage> createState() => _MetricsPageState();
}

class _MetricsPageState extends State<MetricsPage> with WidgetsBindingObserver {
  late final repo = WellnessRepository(widget.database);
  DateTime date = DateTime.now();
  String? selectedMetric;
  List<_Metric> get fields => widget.recovery ? _recovery : _physique;
  String get day => WellnessRepository.dateKey(date);
  bool followToday = true;
  Timer? dayTicker;
  void refreshToday() {
    if (!mounted || !followToday) return;
    final now = DateTime.now();
    if (WellnessRepository.dateKey(now) != day) {
      setState(() => date = now);
    }
  }

  void selectDate(DateTime value) {
    setState(() {
      date = value;
      followToday =
          WellnessRepository.dateKey(value) ==
          WellnessRepository.dateKey(DateTime.now());
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.recovery) {
      WidgetsBinding.instance.addObserver(this);
      dayTicker = Timer.periodic(
        const Duration(minutes: 1),
        (_) => refreshToday(),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refreshToday();
  }

  @override
  void dispose() {
    dayTicker?.cancel();
    if (widget.recovery) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (mounted && picked != null) selectDate(picked);
  }

  Future<void> edit({List<_Metric>? only}) async {
    final targetDay = day;
    final result = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => _MetricDialog(
        fields: only ?? fields,
        initial: repo.metrics(targetDay),
        notes: widget.recovery && only == null,
      ),
    );
    if (!mounted || result == null) return;
    try {
      repo.saveMetrics(targetDay, result);
      setState(() {});
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(tr(context, 'Could not save measurements', '無法儲存測量資料')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.recovery) return content(context);
    final palette =
        ColorScheme.fromSeed(
          seedColor: const Color(0xffb99aff),
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xffc2a5ff),
          surface: const Color(0xff1c172b),
          outlineVariant: const Color(0xff392e4f),
        );
    return Theme(
      data: ThemeData(colorScheme: palette, useMaterial3: true),
      child: Material(
        color: const Color(0xff100d1a),
        child: Builder(builder: content),
      ),
    );
  }

  Widget content(BuildContext context) {
    final visibleFields = widget.recovery
        ? fields.where((f) => f.$1 != 'sleep').toList()
        : fields;
    final values = repo.metrics(day),
        history = repo
            .history()
            .where(
              (r) =>
                  fields.any((f) => r[f.$1] != null) ||
                  (widget.recovery && (r['note'] as String? ?? '').isNotEmpty),
            )
            .toList(),
        theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              if (widget.recovery) ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr(context, 'Sleep log', '睡眠日誌'),
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: tr(context, 'Add sleep session', '新增睡眠紀錄'),
                      onPressed: () async {
                        final result = await showSleepSessionEditor(
                          context,
                          widget.database,
                          date,
                        );
                        if (mounted && result != null) {
                          selectDate(DateTime.parse(result));
                        }
                      },
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SleepInsightSection(
                  database: widget.database,
                  date: date,
                  onSelect: (value) {
                    if (mounted) selectDate(value);
                  },
                  onChanged: () {
                    if (mounted) setState(() {});
                  },
                  onPickDate: pickDate,
                  onEditWeight: () => edit(only: [_physique.first]),
                ),
                const SizedBox(height: 24),
                ForgeSection(title: tr(context, 'Recovery metrics', '恢復指標')),
              ] else ...[
                Row(
                  children: [
                    IconButton(
                      onPressed: () => setState(
                        () => date = DateTime(
                          date.year,
                          date.month,
                          date.day - 1,
                        ),
                      ),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: TextButton(
                        onPressed: pickDate,
                        child: Text(
                          MaterialLocalizations.of(context)
                              .formatMediumDate(date),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => edit(),
                      tooltip: tr(context, 'Log measurements', '記錄數據'),
                      icon: const Icon(Icons.add),
                    ),
                    IconButton(
                      onPressed: () => setState(
                        () => date = DateTime(
                          date.year,
                          date.month,
                          date.day + 1,
                        ),
                      ),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (ctx, b) => Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final f in visibleFields)
                      SizedBox(
                        width:
                            b.maxWidth < 255 ||
                                MediaQuery.textScalerOf(ctx).scale(14) > 21
                            ? b.maxWidth
                            : (b.maxWidth - 12) / 2,
                        child: ForgePanel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 28,
                                    height: 28,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: .14),
                                    ),
                                    child: Icon(
                                      _metricIcon(f.$1),
                                      size: 16,
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      tr(ctx, f.$2, f.$3),
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '${_value(values[f.$1])}${values[f.$1] == null ? '' : ' ${f.$4}'}',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (!widget.recovery && values[f.$1] is num) ...[
                                Builder(
                                  builder: (ctx) {
                                    final prev = history
                                        .where(
                                          (r) =>
                                              (r['day'] as String).compareTo(
                                                    day,
                                                  ) <
                                                  0 &&
                                              r[f.$1] is num,
                                        )
                                        .firstOrNull;
                                    if (prev == null) {
                                      return const SizedBox.shrink();
                                    }
                                    final delta =
                                        (values[f.$1] as num).toDouble() -
                                        (prev[f.$1] as num).toDouble();
                                    final sign = delta > 0
                                        ? '+'
                                        : delta < 0
                                        ? '−'
                                        : '±';
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: delta == 0
                                                ? theme
                                                      .colorScheme
                                                      .surfaceContainerHighest
                                                : theme.colorScheme.primary
                                                      .withValues(alpha: .14),
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                delta > 0
                                                    ? Icons.arrow_upward
                                                    : delta < 0
                                                    ? Icons.arrow_downward
                                                    : Icons.remove,
                                                size: 13,
                                                color:
                                                    theme.colorScheme.primary,
                                              ),
                                              const SizedBox(width: 3),
                                              Flexible(
                                                child: Text(
                                                  '$sign${delta.abs().toStringAsFixed(1)} ${f.$4} ${tr(ctx, 'vs previous', '較上次')} (${prev['day']})',
                                                  style:
                                                      theme.textTheme.bodySmall,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (widget.recovery) ...[
                const SizedBox(height: 16),
                ForgeSection(title: tr(context, 'Daily notes', '每日備註')),
                Text(
                  (values['note'] as String? ?? '').isEmpty
                      ? tr(context, 'No notes', '沒有備註')
                      : values['note'] as String,
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => edit(),
                child: Text(tr(context, 'Log / edit measurements', '新增／編輯紀錄')),
              ),
              const SizedBox(height: 24),
              ForgeSection(title: tr(context, 'Trend', '趨勢')),
              DropdownButtonFormField<String>(
                initialValue: selectedMetric ?? fields.first.$1,
                isExpanded: true,
                items: [
                  for (final f in fields)
                    DropdownMenuItem(
                      value: f.$1,
                      child: Text(tr(context, f.$2, f.$3)),
                    ),
                ],
                onChanged: (v) => setState(() => selectedMetric = v),
                decoration: InputDecoration(
                  labelText: tr(context, 'Measurement', '測量項目'),
                ),
              ),
              const SizedBox(height: 10),
              Builder(
                builder: (context) {
                  final field = fields.firstWhere(
                    (f) => f.$1 == (selectedMetric ?? fields.first.$1),
                  );
                  final points = <(DateTime, double)>[
                    for (final row in history)
                      if (row[field.$1] is num)
                        (
                          DateTime.parse(row['day'] as String),
                          (row[field.$1] as num).toDouble(),
                        ),
                  ]..sort((a, b) => a.$1.compareTo(b.$1));
                  Widget stat(String label, String value, {IconData? icon}) =>
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: theme.textTheme.bodySmall),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                if (icon != null) ...[
                                  Icon(
                                    icon,
                                    size: 16,
                                    color: theme.colorScheme.primary,
                                  ),
                                  const SizedBox(width: 2),
                                ],
                                Flexible(
                                  child: Text(
                                    value,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (points.length >= 2) ...[
                        Builder(
                          builder: (context) {
                            final change = points.last.$2 - points.first.$2;
                            final avg =
                                points.fold<double>(0, (a, e) => a + e.$2) /
                                points.length;
                            final lo = points
                                .map((e) => e.$2)
                                .reduce((a, b) => a < b ? a : b);
                            final hi = points
                                .map((e) => e.$2)
                                .reduce((a, b) => a > b ? a : b);
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    theme.colorScheme.primary.withValues(
                                      alpha: .16,
                                    ),
                                    theme.colorScheme.primary.withValues(
                                      alpha: .04,
                                    ),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: theme.colorScheme.primary.withValues(
                                    alpha: .35,
                                  ),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  stat(
                                    tr(context, 'Change', '變化'),
                                    '${change > 0
                                        ? '+'
                                        : change < 0
                                        ? '−'
                                        : '±'}${_value(change.abs())} ${field.$4}',
                                    icon: change > 0
                                        ? Icons.trending_up
                                        : change < 0
                                        ? Icons.trending_down
                                        : Icons.trending_flat,
                                  ),
                                  stat(
                                    tr(context, 'Average', '平均'),
                                    '${_value(avg)} ${field.$4}',
                                  ),
                                  stat(
                                    tr(context, 'Range', '範圍'),
                                    '${_value(lo)}–${_value(hi)} ${field.$4}',
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                      ] else if (points.isEmpty) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            onPressed: () => edit(only: [field]),
                            icon: const Icon(Icons.add),
                            label: Text(tr(context, 'Add a record', '新增一筆紀錄')),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      ForgeTrendCard(
                        points: points,
                        unit: field.$4,
                        description: tr(
                          context,
                          'Latest recorded measurements',
                          '最近測量紀錄',
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
              ForgeSection(title: tr(context, 'History', '歷史紀錄')),
              if (history.isEmpty) ...[
                Text(
                  tr(
                    context,
                    'Your real measurements will appear here.',
                    '實際紀錄將顯示在這裡。',
                  ),
                  style: theme.textTheme.bodySmall,
                ),
                if (!widget.recovery) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => edit(only: [_physique.first]),
                    icon: const Icon(Icons.monitor_weight_outlined),
                    label: Text(tr(context, 'Log weight', '記錄體重')),
                  ),
                ],
              ],
              for (final row in history) ...[
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  tileColor: row['day'] == day
                      ? theme.colorScheme.primary.withValues(alpha: .10)
                      : null,
                  title: Text(row['day'] as String),
                  subtitle: Text(
                    fields
                        .where((f) => row[f.$1] != null)
                        .map(
                          (f) =>
                              '${tr(context, f.$2, f.$3)} ${_value(row[f.$1])} ${f.$4}',
                        )
                        .join(' · '),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    selectDate(DateTime.parse(row['day'] as String));
                    edit();
                  },
                ),
                const Divider(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricDialog extends StatefulWidget {
  const _MetricDialog({
    required this.fields,
    required this.initial,
    required this.notes,
  });
  final List<_Metric> fields;
  final Map<String, Object?> initial;
  final bool notes;
  @override
  State<_MetricDialog> createState() => _MetricDialogState();
}

class _MetricDialogState extends State<_MetricDialog> {
  final form = GlobalKey<FormState>();
  late final controllers = {
    for (final f in widget.fields)
      f.$1: TextEditingController(text: widget.initial[f.$1]?.toString() ?? ''),
  };
  late final note = TextEditingController(
    text: widget.initial['note'] as String? ?? '',
  );
  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr(context, 'Daily measurements', '每日測量')),
    content: Form(
      key: form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(
                context,
                'Leave a field blank if it was not measured.',
                '未測量的欄位請留空。',
              ),
            ),
            for (final f in widget.fields)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextFormField(
                  controller: controllers[f.$1],
                  keyboardType: TextInputType.numberWithOptions(decimal: !f.$7),
                  decoration: InputDecoration(
                    labelText: '${tr(context, f.$2, f.$3)} (${f.$4})',
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final n = f.$7 ? int.tryParse(v) : double.tryParse(v);
                    return n == null || !n.isFinite || n < f.$5 || n > f.$6
                        ? tr(context, 'Invalid measurement', '數值無效')
                        : null;
                  },
                ),
              ),
            if (widget.notes)
              TextField(
                controller: note,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: tr(context, 'Notes', '備註'),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr(context, 'Cancel', '取消')),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          Navigator.pop(context, <String, Object?>{
            for (final f in widget.fields)
              f.$1: controllers[f.$1]!.text.trim().isEmpty
                  ? null
                  : f.$7
                  ? int.parse(controllers[f.$1]!.text)
                  : double.parse(controllers[f.$1]!.text),
            if (widget.notes) 'note': note.text,
          });
        },
        child: Text(tr(context, 'Save', '儲存')),
      ),
    ],
  );
}
