import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../infrastructure/forge_database.dart';
import 'forge_components.dart';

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
