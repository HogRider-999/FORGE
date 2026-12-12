import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/strings.dart';
import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';

abstract class BackupFileAccess {
  Future<bool> save(Uint8List bytes, {required String fileName});
  Future<Uint8List?> pick();
  Future<Directory> safetyDirectory();
  Future<Uint8List?> latestSafety();
}

class SystemBackupFileAccess implements BackupFileAccess {
  @override
  Future<bool> save(Uint8List bytes, {required String fileName}) async =>
      await FilePicker.saveFile(
        fileName: fileName,
        mimeType: 'application/zip',
        bytes: bytes,
      ) !=
      null;

  @override
  Future<Uint8List?> pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (file == null) return null;
    const maxBytes = 10 * 1024 * 1024;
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
  Future<Directory> safetyDirectory() async {
    final root = await getApplicationSupportDirectory();
    return Directory(p.join(root.path, 'restore_safety'));
  }

  @override
  Future<Uint8List?> latestSafety() async =>
      readLatestSafety(await safetyDirectory());
}

/// Finds the newest valid safety copy in the application's safety directory.
Future<Uint8List?> readLatestSafety(Directory root) async {
  if (!await root.exists()) return null;
  final files = <File>[];
  await for (final entity in root.list(followLinks: false)) {
    if (entity is! Directory ||
        !p.basename(entity.path).startsWith('forge-safety-')) {
      continue;
    }
    final candidate = File(p.join(entity.path, 'backup.zip'));
    if (await FileSystemEntity.type(candidate.path, followLinks: false) ==
            FileSystemEntityType.file &&
        await candidate.length() <= 10 * 1024 * 1024) {
      files.add(candidate);
    }
  }
  final dated = <(File, DateTime)>[];
  for (final file in files) {
    dated.add((file, await file.lastModified()));
  }
  dated.sort((a, b) => b.$2.compareTo(a.$2));
  for (final (file, _) in dated) {
    try {
      final bytes = await file.readAsBytes();
      const BackupValidator().validate(bytes);
      return bytes;
    } catch (_) {
      /* Try an earlier verified safety copy. */
    }
  }
  return null;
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

  Future<void> _export() async {
    setState(() => busy = true);
    try {
      final bytes = BackupExporter(widget.database)
          .export(createdAt: DateTime.now());
      if (await widget.files.save(bytes, fileName: 'forge-backup.zip') &&
          mounted) {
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
      final bytes = await widget.files.pick();
      if (!mounted || bytes == null) return;
      final preview = const BackupValidator().validate(bytes);
      final strings = ForgeStrings.of(context);
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(strings.importData),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  strings.backupCounts(
                    preview.counts['exercises']!,
                    preview.counts['workout_sessions']!,
                    preview.counts['training_sets']!,
                  ),
                ),
                Text('${tr(context,'Food entries','飲食紀錄')}: ${preview.counts['food_entries']??0}'),
                Text('${tr(context,'Daily metrics','每日測量')}: ${preview.counts['daily_metrics']??0}'),
                const SizedBox(height: 16),
                Text(strings.importConfirm),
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
      final safety = await widget.files.safetyDirectory();
      if (!mounted) return;
      await BackupRestorer(widget.database).replace(
        bytes,
        confirmed: true,
        safetyDirectory: safety,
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
          padding: const EdgeInsets.all(24),
          children: [
            Text(s.backupNotice),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : _export,
              child: Text(s.exportData),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: busy ? null : _import,
              child: Text(s.importData),
            ),
            if (safetyAvailable) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: busy ? null : _exportSafety,
                child: Text(s.exportSafety),
              ),
            ],
            if (busy)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Center(child: Text(s.working)),
              ),
          ],
        ),
      ),
    );
  }
}
