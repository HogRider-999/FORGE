import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../infrastructure/forge_database.dart';
import 'forge_components.dart';
import 'strings.dart';

/// A daily log the user can mark as skipped for a given day, so an
/// intentionally empty day stops looking like a missed one. Each kind
/// is independent: skipping nutrition says nothing about weight.
enum SkipKind { workout, nutrition, weight, sleep }

/// Skipped days per kind, stored as one JSON preference
/// (`{"weight":["2026-12-25"],...}`). No schema change; a corrupt or
/// foreign value reads as "nothing skipped" instead of crashing.
/// Skipping never touches real records — callers only offer it while
/// the day is unlogged, and logged data always wins over a skip.
class SkipLog {
  SkipLog(this.db);
  final ForgeDatabase db;
  static const key = 'skip_log_v1';

  Map<String, Set<String>> _read() {
    try {
      final raw = db.preference(key);
      if (raw == null) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return {
        for (final e in decoded.entries)
          if (e.key is String && e.value is List)
            e.key as String: {
              for (final d in e.value as List)
                if (d is String) d,
            },
      };
    } catch (_) {
      return {};
    }
  }

  void _write(Map<String, Set<String>> all) {
    db.setPreference(
      key,
      jsonEncode({
        for (final e in all.entries)
          if (e.value.isNotEmpty) e.key: e.value.toList()..sort(),
      }),
    );
  }

  bool isSkipped(SkipKind kind, String day) =>
      _read()[kind.name]?.contains(day) ?? false;

  Set<String> skippedDays(SkipKind kind) => _read()[kind.name] ?? const {};

  void skip(SkipKind kind, String day) {
    final all = _read();
    (all[kind.name] ??= {}).add(day);
    _write(all);
  }

  void unskip(SkipKind kind, String day) {
    final all = _read();
    all[kind.name]?.remove(day);
    _write(all);
  }

  /// Three-state reading of one day. A real record always wins over a
  /// stale skip, so [logged] is checked first.
  DayLogState stateFor(SkipKind kind, String day, {required bool logged}) =>
      dayLogState(logged: logged, skipped: isSkipped(kind, day));
}

/// How one day reads on a record chart: it has data, the user marked
/// it skipped (intentionally empty, shown grey), or nothing happened.
enum DayLogState { logged, skipped, empty }

DayLogState dayLogState({required bool logged, required bool skipped}) => logged
    ? DayLogState.logged
    : skipped
    ? DayLogState.skipped
    : DayLogState.empty;

/// Chart color for a day state. Skipped is a mid grey that stays
/// readable on both themes; empty is the faintest outline. Pass
/// [loggedColor] when a chart's recorded color is not the primary
/// (e.g. sleep lavender) so logged keeps that chart's identity.
Color dayStateColor(
  BuildContext context,
  DayLogState state, {
  Color? loggedColor,
}) {
  final c = Theme.of(context).colorScheme;
  return switch (state) {
    DayLogState.logged => loggedColor ?? c.primary,
    DayLogState.skipped => c.onSurfaceVariant,
    DayLogState.empty => c.outlineVariant,
  };
}

String dayStateLabel(BuildContext context, DayLogState state) {
  final s = ForgeStrings.of(context);
  return switch (state) {
    DayLogState.logged => s.loggedDay,
    DayLogState.skipped => s.skippedDay,
    DayLogState.empty => s.noRecordDay,
  };
}

/// One day's marker, distinct by shape as well as color: a filled dot
/// for logged, a grey disc with a minus bar for skipped, and a hollow
/// ring for empty. Small enough to sit under a calendar cell or a bar.
class DayStateMarker extends StatelessWidget {
  const DayStateMarker({
    super.key,
    required this.state,
    this.size = 14,
    this.loggedColor,
  });
  final DayLogState state;
  final double size;
  final Color? loggedColor;

  @override
  Widget build(BuildContext context) {
    final color = dayStateColor(context, state, loggedColor: loggedColor);
    final surface = Theme.of(context).colorScheme.surface;
    return Semantics(
      label: dayStateLabel(context, state),
      child: SizedBox(
        width: size,
        height: size,
        child: switch (state) {
          DayLogState.logged => Center(
            child: Container(
              width: size * .62,
              height: size * .62,
              decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            ),
          ),
          DayLogState.skipped => Container(
            decoration: BoxDecoration(shape: BoxShape.circle, color: color),
            child: Center(
              child: Container(
                width: size * .52,
                height: size * .14,
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(size),
                ),
              ),
            ),
          ),
          DayLogState.empty => Center(
            child: Container(
              width: size * .62,
              height: size * .62,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 1.4),
              ),
            ),
          ),
        },
      ),
    );
  }
}

/// Short three-state legend for a record chart. One quiet row; wraps
/// instead of overflowing at 320px or large text.
class DayStateLegend extends StatelessWidget {
  const DayStateLegend({super.key, this.loggedColor});
  final Color? loggedColor;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Wrap(
      spacing: 14,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final state in DayLogState.values)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DayStateMarker(state: state, loggedColor: loggedColor),
              const SizedBox(width: 5),
              Text(dayStateLabel(context, state), style: style),
            ],
          ),
      ],
    );
  }
}

/// Edit entry for a tapped chart day that is skipped (undo it, or open
/// the day to log after all) or empty (mark it skipped). Logged days
/// never come here — tapping one goes straight to its record.
/// [onChanged] fires after a skip/undo so the host chart rebuilds;
/// [onOpenDay], when given, is offered as "Open this day" and runs
/// after the sheet closes (it does not undo the skip by itself — a
/// record logged there wins over the skip everywhere).
Future<void> showSkipDaySheet(
  BuildContext context, {
  required ForgeDatabase db,
  required SkipKind kind,
  required String day,
  required VoidCallback onChanged,
  VoidCallback? onOpenDay,
}) {
  final log = SkipLog(db);
  final skipped = log.isSkipped(kind, day);
  final s = ForgeStrings.of(context);
  final date = DateTime.tryParse(day);
  final title = date == null
      ? day
      : MaterialLocalizations.of(context).formatMediumDate(date);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheet) {
      final c = Theme.of(sheet).colorScheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  DayStateMarker(
                    state: skipped ? DayLogState.skipped : DayLogState.empty,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(sheet).textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    skipped ? s.skippedDay : s.noRecordDay,
                    style: Theme.of(sheet).textTheme.bodySmall
                        ?.copyWith(color: c.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (onOpenDay != null) ...[
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: () {
                    Navigator.pop(sheet);
                    onOpenDay();
                  },
                  child: Text(s.openDay),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: () {
                  if (skipped) {
                    log.unskip(kind, day);
                  } else {
                    log.skip(kind, day);
                  }
                  Navigator.pop(sheet);
                  onChanged();
                },
                child: Text(skipped ? s.undoSkip : s.skipDay),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Low-key Skip / Skipped+Undo row for a card whose day is unlogged.
/// Renders nothing once the day has a real record ([logged]), so a
/// skip can never cover up data. [onChanged] lets the host rebuild.
class SkipLogRow extends StatelessWidget {
  const SkipLogRow({
    super.key,
    required this.db,
    required this.kind,
    required this.day,
    required this.logged,
    required this.onChanged,
  });
  final ForgeDatabase db;
  final SkipKind kind;
  final String day;
  final bool logged;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    if (logged) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    final log = SkipLog(db);
    final skipped = log.isSkipped(kind, day);
    final style = TextButton.styleFrom(
      minimumSize: const Size(0, 44),
      foregroundColor: c.onSurfaceVariant,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
    );
    if (!skipped) {
      return Align(
        alignment: Alignment.centerRight,
        child: TextButton(
          style: style,
          onPressed: () {
            log.skip(kind, day);
            onChanged();
          },
          child: Text(tr(context, 'Skip', '跳過')),
        ),
      );
    }
    return Row(
      children: [
        Icon(Icons.remove_circle_outline, size: 16, color: c.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            tr(context, 'Skipped', '已跳過'),
            style: TextStyle(
              color: c.onSurfaceVariant,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextButton(
          style: style,
          onPressed: () {
            log.unskip(kind, day);
            onChanged();
          },
          child: Text(tr(context, 'Undo', '復原')),
        ),
      ],
    );
  }
}
