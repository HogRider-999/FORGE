import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../core/skip_log.dart';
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
  Widget build(BuildContext context) => content(context);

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
                      tooltip: tr(context, 'Previous day', '前一天'),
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
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: pickDate,
                        child: Text(
                          MaterialLocalizations.of(context)
                              .formatMediumDate(date),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => edit(),
                      tooltip: tr(context, 'Log measurements', '記錄數據'),
                      icon: const Icon(Icons.add),
                    ),
                    IconButton(
                      tooltip: tr(context, 'Next day', '後一天'),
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
              const SizedBox(height: 4),
              LayoutBuilder(
                builder: (ctx, b) {
                  final columns =
                      b.maxWidth < 255 ||
                          MediaQuery.textScalerOf(ctx).scale(14) > 21
                      ? 1
                      : 2;
                  Widget cell(_Metric f) {
                    // Delta vs previous record, plain colored text.
                    Widget? delta;
                    if (!widget.recovery && values[f.$1] is num) {
                      final prev = history
                          .where(
                            (r) =>
                                (r['day'] as String).compareTo(day) < 0 &&
                                r[f.$1] is num,
                          )
                          .firstOrNull;
                      if (prev != null) {
                        final d =
                            (values[f.$1] as num).toDouble() -
                            (prev[f.$1] as num).toDouble();
                        final sign = d > 0
                            ? '+'
                            : d < 0
                            ? '−'
                            : '±';
                        delta = Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            '$sign${d.abs().toStringAsFixed(1)} ${f.$4} ${tr(ctx, 'vs previous', '較上次')} (${prev['day']})',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: d == 0
                                  ? theme.colorScheme.onSurfaceVariant
                                  : theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        );
                      }
                    }
                    // Tap a value to edit just that field; the full
                    // form stays on the button below.
                    return Semantics(
                      button: true,
                      label: '${tr(ctx, f.$2, f.$3)} ${_value(values[f.$1])}',
                      child: InkWell(
                        splashColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => edit(only: [f]),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 56),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr(ctx, f.$2, f.$3),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_value(values[f.$1])}${values[f.$1] == null ? '' : ' ${f.$4}'}',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: values[f.$1] == null
                                        ? theme.colorScheme.onSurfaceVariant
                                        : null,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                ?delta,
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: [
                      for (
                        var i = 0;
                        i < visibleFields.length;
                        i += columns
                      ) ...[
                        if (i > 0) const Divider(height: 1),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var j = 0; j < columns; j++)
                              Expanded(
                                child: i + j < visibleFields.length
                                    ? cell(visibleFields[i + j])
                                    : const SizedBox.shrink(),
                              ),
                          ],
                        ),
                      ],
                    ],
                  );
                },
              ),
              if (widget.recovery) ...[
                const SizedBox(height: 16),
                ForgeSection(title: tr(context, 'Daily notes', '每日備註')),
                InkWell(
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => edit(),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        (values['note'] as String? ?? '').isEmpty
                            ? tr(context, 'Add a note…', '加一則備註…')
                            : values['note'] as String,
                        style: (values['note'] as String? ?? '').isEmpty
                            ? theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              )
                            : theme.textTheme.bodyMedium?.copyWith(
                                height: 1.45,
                              ),
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => edit(),
                child: Text(tr(context, 'Log / edit measurements', '新增／編輯紀錄')),
              ),
              if (!widget.recovery) ...[
                const SizedBox(height: 24),
                ForgeSection(title: tr(context, 'Last 7 days', '近 7 天')),
                // Weight day strip: logged (lime dot), skipped (grey
                // minus disc), empty (hollow ring). Tapping opens
                // that day's weight editor; skipped days offer undo
                // first.
                Row(
                  children: [
                    for (var i = 6; i >= 0; i--)
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final now = DateTime.now();
                            final d = DateTime(
                              now.year,
                              now.month,
                              now.day - i,
                            );
                            final key = WellnessRepository.dateKey(d);
                            final kg = repo.metrics(key)['weight'];
                            final state = SkipLog(
                              widget.database,
                            ).stateFor(SkipKind.weight, key, logged: kg is num);
                            final local = MaterialLocalizations.of(context);
                            void openDay() {
                              selectDate(d);
                              edit(only: [_physique.first]);
                            }

                            return Semantics(
                              button: true,
                              label:
                                  '${local.formatMediumDate(d)} ${kg is num ? '${_value(kg)} kg' : dayStateLabel(context, state)}',
                              child: InkWell(
                                splashColor: Colors.transparent,
                                highlightColor: Colors.transparent,
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  if (state == DayLogState.skipped) {
                                    showSkipDaySheet(
                                      context,
                                      db: widget.database,
                                      kind: SkipKind.weight,
                                      day: key,
                                      onChanged: () {
                                        if (mounted) setState(() {});
                                      },
                                      onOpenDay: openDay,
                                    );
                                  } else {
                                    openDay();
                                  }
                                },
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 56,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        local.narrowWeekdays[d.weekday % 7],
                                        maxLines: 1,
                                        softWrap: false,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: theme
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${d.day}',
                                        maxLines: 1,
                                        softWrap: false,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  state == DayLogState.skipped
                                                  ? theme
                                                        .colorScheme
                                                        .onSurfaceVariant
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
              ],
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
                  Widget stat(String label, String value, {Color? color}) =>
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              label,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: color,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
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
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                stat(
                                  tr(context, 'Change', '變化'),
                                  '${change > 0
                                      ? '+'
                                      : change < 0
                                      ? '−'
                                      : '±'}${_value(change.abs())} ${field.$4}',
                                  color: change == 0
                                      ? null
                                      : theme.colorScheme.primary,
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
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                      ] else if (points.isEmpty) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton(
                            onPressed: () => edit(only: [field]),
                            child: Text(tr(context, 'Add a record', '新增一筆紀錄')),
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
                  tr(context, 'Nothing logged yet.', '尚無紀錄。'),
                  style: theme.textTheme.bodySmall,
                ),
                if (!widget.recovery) ...[
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => edit(only: [_physique.first]),
                    child: Text(tr(context, 'Log weight', '記錄體重')),
                  ),
                ],
              ],
              for (final row in history) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 56,
                  title: Text(
                    row['day'] as String,
                    style: row['day'] == day
                        ? TextStyle(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w700,
                          )
                        : null,
                  ),
                  subtitle: Text(
                    () {
                      final parts = fields
                          .where((f) => row[f.$1] != null)
                          .map(
                            (f) =>
                                '${tr(context, f.$2, f.$3)} ${_value(row[f.$1])} ${f.$4}',
                          )
                          .join(' · ');
                      final note = (row['note'] as String? ?? '').trim();
                      return parts.isEmpty ? note : parts;
                    }(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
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
    // Keep Save reachable above the keyboard on small screens.
    insetPadding: EdgeInsets.fromLTRB(
      20,
      24,
      20,
      16 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    title: Text(tr(context, 'Daily measurements', '每日測量')),
    content: Form(
      key: form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(context, 'Leave blank if not measured.', '沒測的欄位留空即可。'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            for (final f in widget.fields)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextFormField(
                  controller: controllers[f.$1],
                  keyboardType: TextInputType.numberWithOptions(decimal: !f.$7),
                  textInputAction: TextInputAction.next,
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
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
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  controller: note,
                  maxLines: 3,
                  textInputAction: TextInputAction.newline,
                  decoration: InputDecoration(
                    labelText: tr(context, 'Notes', '備註'),
                  ),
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
