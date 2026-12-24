import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';

Future<String?> showSleepSessionEditor(
  BuildContext context,
  ForgeDatabase database,
  DateTime day, {
  SleepSession? session,
}) => showDialog<String>(
  context: context,
  builder: (_) =>
      _SleepSessionEditor(database: database, day: day, session: session),
);

class _SleepSessionEditor extends StatefulWidget {
  const _SleepSessionEditor({
    required this.database,
    required this.day,
    this.session,
  });
  final ForgeDatabase database;
  final DateTime day;
  final SleepSession? session;
  @override
  State<_SleepSessionEditor> createState() => _SleepSessionEditorState();
}

class _SleepSessionEditorState extends State<_SleepSessionEditor> {
  late DateTime start =
      widget.session?.startedAt.toLocal() ??
      DateTime(widget.day.year, widget.day.month, widget.day.day - 1, 23);
  late DateTime end =
      widget.session?.endedAt.toLocal() ?? start.add(const Duration(hours: 8));
  String? error;
  Future<void> pick(bool bedtime, bool chooseDate) async {
    final old = bedtime ? start : end;
    DateTime? value;
    if (chooseDate) {
      final d = await showDatePicker(
        context: context,
        initialDate: old,
        firstDate: DateTime(1900),
        lastDate: DateTime(2200, 12, 31),
      );
      if (d != null) {
        value = DateTime(d.year, d.month, d.day, old.hour, old.minute);
      }
    } else {
      final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(old),
      );
      if (t != null) {
        value = DateTime(old.year, old.month, old.day, t.hour, t.minute);
      }
    }
    if (!mounted || value == null) return;
    final chosen = value;
    setState(() {
      if (bedtime) {
        start = chosen;
      } else {
        end = chosen;
      }
      error = null;
    });
  }

  void save() {
    if (!end.isAfter(start) ||
        end.difference(start) > const Duration(hours: 24) ||
        end.isAfter(DateTime.now())) {
      setState(
        () => error = tr(
          context,
          'Choose a completed interval of 24 hours or less.',
          '請選擇已結束且不超過 24 小時的睡眠區間。',
        ),
      );
      return;
    }
    try {
      final s = SleepLogRepository(widget.database)
          .saveSession(original: widget.session, start: start, end: end);
      Navigator.pop(context, s.day);
    } catch (_) {
      setState(
        () => error = tr(
          context,
          'Could not save. Check overlapping sessions and daily totals.',
          '無法儲存，請檢查區間是否重疊及每日總時數。',
        ),
      );
    }
  }

  Future<void> remove() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Delete this session?', '刪除此睡眠紀錄？')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(ctx, 'Cancel', '取消')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(ctx, 'Delete', '刪除')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      SleepLogRepository(widget.database).deleteSession(widget.session!);
      Navigator.pop(context, widget.session!.day);
    } catch (_) {
      setState(
        () => error = tr(context, 'Could not delete session.', '無法刪除紀錄。'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context), theme = Theme.of(context);
    Widget controls(String label, DateTime value, bool bedtime) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        const SizedBox(height: 6),
        OutlinedButton(
          onPressed: () => pick(bedtime, true),
          child: Text(
            local.formatMediumDate(value),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 6),
        OutlinedButton(
          onPressed: () => pick(bedtime, false),
          child: Text(local.formatTimeOfDay(TimeOfDay.fromDateTime(value))),
        ),
      ],
    );
    final d = end.difference(start);
    return AlertDialog(
      title: Text(
        widget.session == null
            ? tr(context, 'Add sleep session', '新增睡眠紀錄')
            : tr(context, 'Edit sleep session', '編輯睡眠紀錄'),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            controls(tr(context, 'Bedtime', '入睡時間'), start, true),
            const SizedBox(height: 16),
            controls(tr(context, 'Wake up', '醒來時間'), end, false),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: .10),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: theme.colorScheme.primary.withValues(alpha: .3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.bedtime_outlined,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Icon(
                          Icons.arrow_forward,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Icon(
                        Icons.wb_sunny_outlined,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    d.isNegative ? '—' : '${d.inHours}h ${d.inMinutes % 60}m',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (!d.isNegative) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: (d.inMinutes / 480).clamp(0.0, 1.0),
                        minHeight: 6,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tr(
                        context,
                        '${(d.inMinutes / 480 * 100).round()}% of 8h goal',
                        '8 小時目標的 ${(d.inMinutes / 480 * 100).round()}%',
                      ),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            Text(
              tr(
                context,
                'Saved under the wake-up date. Conflicting manual daily durations are retained.',
                '依起床日期歸檔；有衝突的手動每日時數會保留。',
              ),
              style: theme.textTheme.bodySmall,
            ),
            if (error != null) ...[
              const SizedBox(height: 8),
              Text(error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            if (widget.session != null)
              TextButton(
                onPressed: remove,
                child: Text(
                  tr(context, 'Delete session', '刪除睡眠紀錄'),
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr(context, 'Cancel', '取消')),
        ),
        FilledButton(onPressed: save, child: Text(tr(context, 'Save', '儲存'))),
      ],
    );
  }
}
