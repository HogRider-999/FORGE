import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/forge_components.dart';
import 'github_stub.dart' if (dart.library.io) 'github_io.dart';

class AndroidRelease {
  const AndroidRelease(this.code, this.version, this.bytes);
  final int code;
  final String version;
  final int bytes;

  static AndroidRelease parse(Object? data) {
    if (data case {
      'tag_name': String tag,
      'name': String name,
      'draft': false,
      'prerelease': false,
      'assets': List<Object?> assets,
    }) {
      final match = RegExp(r'^android-([1-9][0-9]{0,9})$').firstMatch(tag);
      final code = int.tryParse(match?.group(1) ?? '');
      final version = RegExp(r'^FORGE (\d+\.\d+\.\d+[a-zA-Z0-9.-]*) ')
          .firstMatch(name)
          ?.group(1);
      if (code != null && code <= 2100000000 && version != null) {
        for (final asset in assets) {
          if (asset case {
            'name': 'FORGE.apk',
            'state': 'uploaded',
            'size': int bytes,
            'browser_download_url': String url,
          }) {
            if (bytes > 0 &&
                url ==
                    'https://github.com/HogRider-999/FORGE/releases/download/$tag/FORGE.apk') {
              return AndroidRelease(code, version, bytes);
            }
          }
        }
      }
    }
    throw const FormatException('Invalid FORGE release');
  }
}

class AppUpdates {
  AppUpdates({this.fetch = latestRelease});
  final Future<Object?> Function() fetch;
  static const channel = MethodChannel('forge/updates');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  DateTime? _lastAutomatic;
  Future<AndroidRelease>? _pending;

  Future<({String version, int code})> installed() async {
    final info = await channel.invokeMapMethod<String, Object?>('installed');
    return (version: info!['version'] as String, code: info['code'] as int);
  }

  Future<void> check(BuildContext context, {bool manual = false}) async {
    if (!supported) return;
    final now = DateTime.now();
    final elapsed = now.difference(_lastAutomatic ?? DateTime(1970));
    if (!manual && !elapsed.isNegative && elapsed < const Duration(hours: 6)) {
      return;
    }
    _lastAutomatic = now;
    try {
      final current = await installed();
      final next = await (_pending ??= fetch()
          .then(AndroidRelease.parse)
          .whenComplete(() => _pending = null));
      if (!context.mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (next.code <= current.code) {
        if (manual) {
          _notice(context, tr(context, 'FORGE is up to date.', '已是最新版本。'));
        }
        return;
      }
      final mb = (next.bytes / 1048576).toStringAsFixed(1);
      final accepted = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(tr(ctx, 'Update available', '有新版本可用')),
          content: Text(
            tr(
              ctx,
              'FORGE ${next.version} (#${next.code}) · $mb MB\nInstalled: ${current.version} (#${current.code})\n\nOpen the APK from the notification or Downloads. Android may ask you to allow this source. Confirm the update without uninstalling FORGE.',
              'FORGE ${next.version}（建置 ${next.code}）· $mb MB\n目前版本 ${current.version}（建置 ${current.code}）\n\n下載完成後，從通知或下載資料夾開啟 APK。首次更新時，Android 可能會詢問是否允許此來源安裝。請直接更新，勿解除安裝。',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr(ctx, 'Skip this time', '跳過這次')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr(ctx, 'Download now', '現在下載')),
            ),
          ],
        ),
      );
      if (!context.mounted || accepted != true) return;
      try {
        final queued = await channel.invokeMethod<bool>('download', next.code);
        if (context.mounted && queued == true) {
          _notice(
            context,
            tr(
              context,
              'Downloading FORGE in the background.',
              '已開始在背景下載 FORGE。',
            ),
            downloads: true,
          );
        }
      } catch (_) {
        if (context.mounted) {
          _notice(
            context,
            tr(
              context,
              'Cannot start download. Check your browser or download manager.',
              '無法下載，請檢查瀏覽器或下載管理員。',
            ),
          );
        }
      }
    } catch (_) {
      if (manual && context.mounted) {
        _notice(
          context,
          tr(
            context,
            'Cannot check for updates. Please try again later.',
            '暫時無法檢查更新，請稍後再試。',
          ),
        );
      }
    }
  }

  void _notice(BuildContext context, String message, {bool downloads = false}) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          persist: false,
          duration: const Duration(seconds: 4),
          content: Text(message),
          action: downloads
              ? SnackBarAction(
                  label: tr(context, 'Downloads', '查看下載'),
                  onPressed: () async {
                    try {
                      await channel.invokeMethod<void>('downloads');
                    } catch (_) {
                      if (context.mounted) {
                        _notice(
                          context,
                          tr(
                            context,
                            'Open Downloads in your file manager.',
                            '請在檔案管理員開啟下載資料夾。',
                          ),
                        );
                      }
                    }
                  },
                )
              : null,
        ),
      );
  }
}

class UpdateTile extends StatefulWidget {
  const UpdateTile(this.updates, {super.key});
  final AppUpdates updates;
  @override
  State<UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends State<UpdateTile> {
  bool checking = false;
  late final installed = widget.updates.installed();
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.system_update),
    title: Text(
      checking
          ? tr(context, 'Checking for updates…', '正在檢查更新…')
          : tr(context, 'Check for updates', '檢查更新'),
    ),
    subtitle: FutureBuilder(
      future: installed,
      builder: (context, snapshot) {
        final v = snapshot.data;
        return Text(v == null ? 'FORGE' : 'FORGE ${v.version} (#${v.code})');
      },
    ),
    trailing: Icon(checking ? Icons.hourglass_top : Icons.refresh),
    onTap: checking
        ? null
        : () async {
            setState(() => checking = true);
            await widget.updates.check(context, manual: true);
            if (mounted) setState(() => checking = false);
          },
  );
}
