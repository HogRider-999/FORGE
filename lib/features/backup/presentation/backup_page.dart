import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../../../core/strings.dart';
import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';

abstract class BackupFileAccess {
  Future<bool> save(Uint8List bytes, {required String fileName});
  Future<Uint8List?> pick();
  Future<SafetyBackupStore> safetyStore();
  Future<Uint8List?> latestSafety();
}

class SystemBackupFileAccess implements BackupFileAccess {
  @override
  Future<bool> save(Uint8List bytes, {required String fileName}) async {
    final result = await FilePicker.saveFile(
      fileName: fileName,
      mimeType: fileName.endsWith('.json')
          ? 'application/json'
          : 'application/zip',
      bytes: bytes,
    );
    return kIsWeb || result != null;
  }

  @override
  Future<Uint8List?> pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['zip', 'json'],
    );
    if (file == null) return null;
    const maxBytes = 20 * 1024 * 1024;
    final length = file.lengthSync();
    if (length != null && length > maxBytes) {
      throw const FormatException('File too large');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      if (builder.length + chunk.length > maxBytes) {
        throw const FormatException('File too large');
      }
      builder.add(chunk);
    }
    return builder.takeBytes();
  }

  @override
  Future<SafetyBackupStore> safetyStore() => ForgeDatabase.defaultSafetyStore();

  @override
  Future<Uint8List?> latestSafety() async {
    final store = await safetyStore();
    return store.readLatest((bytes) {
      try {
        const BackupValidator().validate(bytes);
        return true;
      } catch (_) {
        return false;
      }
    });
  }
}

class BackupPage extends StatefulWidget {
  const BackupPage({
    super.key,
    required this.database,
    required this.files,
    required this.onRestored,
  });
  final ForgeDatabase database;
  final BackupFileAccess files;
  final VoidCallback onRestored;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool busy = false;
  bool safetyAvailable = false;

  @override
  void initState() {
    super.initState();
    _checkSafety();
  }

  Future<void> _checkSafety() async {
    try {
      final available = await widget.files.latestSafety() != null;
      if (mounted) setState(() => safetyAvailable = available);
    } catch (_) {
      if (mounted) _message(ForgeStrings.of(context).backupError);
    }
  }

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _export({bool json = false}) async {
    setState(() => busy = true);
    try {
      final bytes = BackupExporter(widget.database)
          .export(createdAt: DateTime.now());
      if (await widget.files.save(
            json ? PortableJson.encode(bytes) : bytes,
            fileName: json ? 'forge-backup.json' : 'forge-backup.zip',
          ) &&
          mounted) {
        widget.database.setPreference(
          'last_backup_export_at',
          DateTime.now().toIso8601String(),
        );
        setState(() {});
        _message(ForgeStrings.of(context).exportSuccess);
      }
    } catch (_) {
      if (mounted) _message(ForgeStrings.of(context).backupError);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _exportSafety() async {
    setState(() => busy = true);
    try {
      final bytes = await widget.files.latestSafety();
      if (bytes == null) throw StateError('No valid safety backup');
      if (await widget.files.save(bytes, fileName: 'forge-safety-backup.zip') &&
          mounted) {
        _message(ForgeStrings.of(context).exportSuccess);
      }
    } catch (_) {
      if (mounted) _message(ForgeStrings.of(context).backupError);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _import() async {
    setState(() => busy = true);
    try {
      final picked = await widget.files.pick();
      final bytes = picked == null ? null : PortableJson.toArchive(picked);
      if (!mounted || bytes == null) return;
      final preview = const BackupValidator().validate(bytes);
      final strings = ForgeStrings.of(context);
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          title: Text(strings.importData),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.backupCounts(
                    preview.counts['exercises']!,
                    preview.counts['workout_sessions']!,
                    preview.counts['training_sets']!,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${tr(context, 'Food entries', '飲食紀錄')}: ${preview.counts['food_entries'] ?? 0}',
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  '${tr(context, 'Daily metrics', '每日測量')}: ${preview.counts['daily_metrics'] ?? 0}',
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  strings.importConfirm,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontWeight: FontWeight.w600,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(strings.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(strings.restore),
            ),
          ],
        ),
      );
      if (!mounted || accepted != true) return;
      final safety = await widget.files.safetyStore();
      if (!mounted) return;
      await BackupRestorer(widget.database).replace(
        bytes,
        confirmed: true,
        safetyStore: safety,
        now: DateTime.now(),
      );
      if (!mounted) return;
      _message(ForgeStrings.of(context).restoreSuccess);
      setState(() => safetyAvailable = true);
      widget.onRestored();
    } catch (_) {
      if (mounted) _message(ForgeStrings.of(context).backupError);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ForgeStrings.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            Builder(
              builder: (ctx) {
                final raw = widget.database.preference('last_backup_export_at');
                final last = raw == null ? null : DateTime.tryParse(raw);
                final stale =
                    last == null ||
                    DateTime.now().difference(last).inDays >= 30;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: ForgePanel(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Icon(
                            stale
                                ? Icons.warning_amber_outlined
                                : Icons.check_circle_outline,
                            size: 22,
                            color: stale
                                ? (Theme.of(ctx).brightness == Brightness.dark
                                      ? const Color(0xfffbbf24)
                                      : const Color(0xffb45309))
                                : Theme.of(ctx).colorScheme.primary,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tr(ctx, 'Backup status', '備份狀態'),
                                style: Theme.of(ctx).textTheme.titleSmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                last == null
                                    ? tr(
                                        ctx,
                                        'No backup yet — export one to protect your data.',
                                        '尚無備份 — 匯出一份保護資料。',
                                      )
                                    : stale
                                    ? tr(
                                        ctx,
                                        'Over 30 days old (${last.year}/${last.month}/${last.day}). Export a fresh one.',
                                        '已超過 30 天（${last.year}/${last.month}/${last.day}），建議重新匯出。',
                                      )
                                    : tr(
                                        ctx,
                                        'Last backup: ${last.year}/${last.month}/${last.day}',
                                        '上次備份：${last.year}/${last.month}/${last.day}',
                                      ),
                                style: Theme.of(ctx).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: Theme.of(ctx)
                                          .colorScheme
                                          .onSurfaceVariant,
                                      height: 1.45,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            ForgePanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tr(
                            context,
                            'Your data stays on this device',
                            '資料只留在這台裝置',
                          ),
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    s.backupNotice,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  if (kIsWeb) ...[
                    const SizedBox(height: 6),
                    Text(
                      tr(
                        context,
                        'Safari can clear website data — keep a backup outside the browser.',
                        'Safari 可能清除網站資料，請把備份存到瀏覽器之外。',
                      ),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  // One clear primary action; the readable-JSON variant
                  // is a quiet secondary, not a competing first choice.
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: busy ? null : _export,
                    icon: const Icon(Icons.file_upload_outlined, size: 18),
                    label: Text(s.exportData),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: busy ? null : _import,
                    icon: const Icon(Icons.file_download_outlined, size: 18),
                    label: Text(s.importData),
                  ),
                  if (safetyAvailable) ...[
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                      ),
                      onPressed: busy ? null : _exportSafety,
                      icon: const Icon(Icons.shield_outlined, size: 18),
                      label: Text(s.exportSafety),
                    ),
                  ],
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size.fromHeight(44),
                    ),
                    onPressed: busy ? null : () => _export(json: true),
                    child: Text(
                      tr(
                        context,
                        'Export JSON (readable copy)',
                        '匯出 JSON（可讀副本）',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (busy)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    // Indeterminate motion only when the user allows it.
                    if (!MediaQuery.disableAnimationsOf(context)) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          minHeight: 5,
                          semanticsLabel: s.working,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    Text(s.working),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
