import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/forge_components.dart';
import 'github_stub.dart' if (dart.library.io) 'github_io.dart';
import 'update_downloader.dart';
import 'update_download_stub.dart'
    if (dart.library.io) 'update_download_io.dart';

class AndroidRelease {
  const AndroidRelease(
    this.code,
    this.version,
    this.bytes, [
    this.notes = '',
    this.commitChanges = const [],
  ]);
  final int code;
  final String version;
  final int bytes;
  final String notes;

  /// Real change lines for this update, from the commits between the
  /// installed build's tag and this build's tag. Empty until fetched.
  final List<String> commitChanges;

  String get downloadUrl =>
      'https://github.com/HogRider-999/FORGE/releases/download/android-$code/FORGE.apk';

  AndroidRelease withCommitChanges(List<String> changes) =>
      AndroidRelease(code, version, bytes, notes, changes);

  /// What's changed for this specific update: commit subjects when we
  /// could fetch them, otherwise the release-notes body lines.
  List<String> get changes => commitChanges.isNotEmpty
      ? commitChanges
      : notes
            .split('\n')
            .map((line) => line.trim().replaceFirst(RegExp(r'^[-*•#]+\s*'), ''))
            .where((line) => line.isNotEmpty)
            .take(6)
            .toList();

  /// Extract change lines from a GitHub compare response
  /// (`compare/android-<from>...android-<to>`): commit subject lines,
  /// newest first, deduplicated, conventional-commit prefixes stripped,
  /// merge commits skipped, at most 6.
  static List<String> parseCompare(Object? data) {
    if (data is! Map || data['commits'] is! List) return const [];
    final seen = <String>{};
    final changes = <String>[];
    // Compare returns oldest first; newest changes matter most.
    for (final entry in (data['commits'] as List).reversed) {
      if (entry is! Map) continue;
      final commit = entry['commit'];
      if (commit is! Map || commit['message'] is! String) continue;
      var subject = (commit['message'] as String).split('\n').first.trim();
      if (subject.toLowerCase().startsWith('merge ')) continue;
      subject = subject.replaceFirst(
        RegExp(
          r'^(feat|fix|chore|docs|style|refactor|perf|test|build|ci)(\([^)]*\))?!?:\s*',
          caseSensitive: false,
        ),
        '',
      );
      if (subject.isEmpty) continue;
      subject = subject[0].toUpperCase() + subject.substring(1);
      if (!seen.add(subject.toLowerCase())) continue;
      changes.add(subject);
      if (changes.length >= 6) break;
    }
    return changes;
  }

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
              return AndroidRelease(
                code,
                version,
                bytes,
                data['body'] is String ? data['body'] as String : '',
              );
            }
          }
        }
      }
    }
    throw const FormatException('Invalid FORGE release');
  }
}

class AppUpdates {
  AppUpdates({
    this.fetch = latestRelease,
    this.fetchChanges = compareCommits,
    this.navigatorKey,
    UpdateDownloader Function()? downloader,
  }) : downloader = downloader ?? createUpdateDownloader;

  /// Root navigator, when provided. The cold-launch check runs with the
  /// Navigator's own context (above every route), so route-current checks
  /// would discard the prompt; showing through the navigator puts the
  /// dialog on top of whatever is visible, reliably, on app open.
  final GlobalKey<NavigatorState> Function()? navigatorKey;
  final Future<Object?> Function() fetch;
  final Future<Object?> Function(int fromCode, int toCode) fetchChanges;
  final UpdateDownloader Function() downloader;
  static const channel = MethodChannel('forge/updates');
  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  DateTime? _lastSuccess;
  DateTime? _lastAttempt;
  Future<AndroidRelease>? _pending;
  AndroidRelease? _knownNext;
  ({String version, int code})? _knownCurrent;
  int? _shownCode;
  bool _dialogOpen = false;

  Future<({String version, int code})> installed() async {
    final info = await channel.invokeMapMethod<String, Object?>('installed');
    return (version: info!['version'] as String, code: info['code'] as int);
  }

  BuildContext? _effectiveContext(BuildContext context) =>
      navigatorKey?.call().currentState?.context ??
      (context.mounted ? context : null);

  bool _canShow(BuildContext context) =>
      navigatorKey?.call().currentState != null ||
      (context.mounted && ModalRoute.of(context)?.isCurrent == true);

  Future<void> check(
    BuildContext context, {
    bool manual = false,
    bool afterLogin = false,
  }) async {
    if (!supported || _dialogOpen) return;
    final effective = _effectiveContext(context);
    if (effective == null) return;
    context = effective;
    // A known update that was fetched before login (or while another route
    // was current) must still prompt once the user reaches Home, even
    // though the automatic fetch itself is throttled for 6 hours.
    final known = _knownNext;
    final knownCurrent = _knownCurrent;
    if (!manual &&
        known != null &&
        knownCurrent != null &&
        known.code > knownCurrent.code &&
        _shownCode != known.code) {
      await _show(context, known, knownCurrent);
      return;
    }
    final now = DateTime.now();
    // Throttle only successful checks for 6 hours. A failed launch check
    // (offline, DNS not ready) must retry when Home becomes visible, with
    // a short gap so repeated triggers cannot hammer the API.
    final sinceSuccess = now.difference(_lastSuccess ?? DateTime(1970));
    final sinceAttempt = now.difference(_lastAttempt ?? DateTime(1970));
    if (!manual &&
        ((!sinceSuccess.isNegative &&
                sinceSuccess < const Duration(hours: 6)) ||
            (!sinceAttempt.isNegative &&
                sinceAttempt < const Duration(seconds: 30)))) {
      return;
    }
    _lastAttempt = now;
    try {
      final current = await installed();
      var next = await (_pending ??= fetch()
          .then(AndroidRelease.parse)
          .whenComplete(() => _pending = null));
      if (next.code > current.code && next.commitChanges.isEmpty) {
        // Real per-update "What's changed": commits between the two
        // build tags. Any failure falls back to the release notes.
        try {
          final changes = AndroidRelease.parseCompare(
            await fetchChanges(current.code, next.code),
          );
          if (changes.isNotEmpty) next = next.withCommitChanges(changes);
        } catch (_) {}
      }
      _knownNext = next;
      _knownCurrent = current;
      _lastSuccess = DateTime.now();
      if (!context.mounted && navigatorKey?.call().currentState == null) {
        return;
      }
      final fresh = _effectiveContext(context);
      if (fresh == null || !_canShow(fresh)) {
        // Keep the known update cached; the post-login / Home check will
        // prompt with it instead of losing it to the throttle.
        return;
      }
      context = fresh;
      if (!context.mounted) return;
      if (next.code <= current.code) {
        if (manual) {
          _notice(context, tr(context, 'FORGE is up to date.', '已是最新版本。'));
        }
        return;
      }
      if (!manual && _shownCode == next.code) return;
      await _show(context, next, current);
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

  Future<void> _show(
    BuildContext context,
    AndroidRelease next,
    ({String version, int code}) current,
  ) async {
    if (_dialogOpen || !_canShow(context)) return;
    context = _effectiveContext(context) ?? context;
    _dialogOpen = true;
    _shownCode = next.code;
    final mb = (next.bytes / 1048576).toStringAsFixed(1);
    try {
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierLabel: tr(context, 'Skip this time', '跳過這次'),
        barrierColor: Colors.black.withValues(alpha: .35),
        transitionDuration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 260),
        transitionBuilder: (ctx, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
        pageBuilder: (ctx, _, _) => _UpdateGlassDialog(
          release: next,
          currentVersion: current.version,
          currentCode: current.code,
          sizeMb: mb,
          downloader: downloader,
          install: (path) => channel.invokeMethod<bool>('install', path),
          fallback: () async {
            try {
              final queued = await channel.invokeMethod<bool>(
                'download',
                next.code,
              );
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
          },
        ),
      );
    } finally {
      _dialogOpen = false;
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

enum _UpdatePhase { idle, downloading, installing, error }

class _UpdateGlassDialog extends StatefulWidget {
  const _UpdateGlassDialog({
    required this.release,
    required this.currentVersion,
    required this.currentCode,
    required this.sizeMb,
    required this.downloader,
    required this.install,
    required this.fallback,
  });
  final AndroidRelease release;
  final String currentVersion;
  final int currentCode;
  final String sizeMb;
  final UpdateDownloader Function() downloader;
  final Future<bool?> Function(String path) install;
  final Future<void> Function() fallback;

  @override
  State<_UpdateGlassDialog> createState() => _UpdateGlassDialogState();
}

class _UpdateGlassDialogState extends State<_UpdateGlassDialog> {
  _UpdatePhase phase = _UpdatePhase.idle;
  UpdateDownloader? active;
  int received = 0;
  int total = 0;
  bool cancelled = false;

  AndroidRelease get release => widget.release;
  String get sizeMb => widget.sizeMb;
  int get currentCode => widget.currentCode;
  String get currentVersion => widget.currentVersion;
  double get progress => total > 0 ? (received / total).clamp(0, 1) : 0;

  Future<void> start() async {
    final download = active = widget.downloader();
    cancelled = false;
    setState(() {
      phase = _UpdatePhase.downloading;
      received = 0;
      total = release.bytes;
    });
    try {
      final path = await download.run(
        url: release.downloadUrl,
        code: release.code,
        expectedBytes: release.bytes,
        onProgress: (r, t) {
          if (mounted) {
            setState(() {
              received = r;
              total = t;
            });
          }
        },
      );
      if (!mounted) return;
      setState(() => phase = _UpdatePhase.installing);
      final launched = await widget.install(path);
      if (!mounted) return;
      if (launched == true) {
        Navigator.pop(context);
      } else {
        Navigator.pop(context);
        await widget.fallback();
      }
    } catch (_) {
      if (!mounted) return;
      if (cancelled) {
        setState(() => phase = _UpdatePhase.idle);
      } else {
        setState(() => phase = _UpdatePhase.error);
      }
    } finally {
      active = null;
    }
  }

  void cancelDownload() {
    cancelled = true;
    active?.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? Colors.white : const Color(0xff171717);
    final muted = ink.withValues(alpha: dark ? .66 : .72);
    const lime = Color(0xffa3e635);
    final size = MediaQuery.sizeOf(context);
    final changes = release.changes.isEmpty
        ? [
            tr(
              context,
              'Improvements and fixes in this build.',
              '這個版本包含功能改進與修正。',
            ),
          ]
        : release.changes;
    TextStyle style(double fontSize, FontWeight weight, Color color) =>
        TextStyle(
          color: color,
          fontSize: fontSize,
          fontWeight: weight,
          height: 1.35,
          decoration: TextDecoration.none,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    return PopScope(
      canPop: phase != _UpdatePhase.downloading,
      child: Material(
        type: MaterialType.transparency,
        child: DefaultTextStyle(
          style: style(14, FontWeight.w400, ink),
          child: Stack(
            children: [
              Positioned.fill(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: const SizedBox.expand(),
                ),
              ),
              Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: size.width * .88 > 420 ? 420 : size.width * .88,
                    maxHeight: size.height * .66,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: BackdropFilter(
                      filter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: dark
                                ? [
                                    Colors.white.withValues(alpha: .16),
                                    Colors.white.withValues(alpha: .07),
                                  ]
                                : [
                                    Colors.white.withValues(alpha: .72),
                                    Colors.white.withValues(alpha: .48),
                                  ],
                          ),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: dark ? .28 : .65,
                            ),
                            width: .8,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: .28),
                              blurRadius: 36,
                              offset: const Offset(0, 16),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Section 1: heading
                            Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: lime.withValues(alpha: .18),
                                    border: Border.all(
                                      color: lime.withValues(alpha: .45),
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.system_update,
                                    color: lime,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          tr(
                                            context,
                                            'New update is available',
                                            '有新版本可用',
                                          ),
                                          maxLines: 1,
                                          softWrap: false,
                                          style: style(
                                            20,
                                            FontWeight.w700,
                                            ink,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'FORGE ${release.version} (#${release.code}) · $sizeMb MB',
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.ellipsis,
                                        style: style(
                                          12.5,
                                          FontWeight.w500,
                                          muted,
                                        ),
                                      ),
                                      Text(
                                        '${tr(context, 'Installed', '目前版本')} $currentVersion (#$currentCode)',
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.ellipsis,
                                        style: style(
                                          12.5,
                                          FontWeight.w400,
                                          muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            // Section 2: what's changed
                            Text(
                              tr(context, "What's changed", '更新內容'),
                              style: style(15, FontWeight.w600, ink),
                            ),
                            const SizedBox(height: 8),
                            Flexible(
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final change in changes)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 6,
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              margin: const EdgeInsets.only(
                                                top: 7,
                                              ),
                                              width: 6,
                                              height: 6,
                                              decoration: const BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: lime,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Text(
                                                change,
                                                style: style(
                                                  14,
                                                  FontWeight.w400,
                                                  ink.withValues(alpha: .88),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    const SizedBox(height: 4),
                                    Text(
                                      tr(
                                        context,
                                        'Update directly without uninstalling FORGE.',
                                        '請直接更新，勿解除安裝。',
                                      ),
                                      style: style(12, FontWeight.w400, muted),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (phase == _UpdatePhase.downloading ||
                                phase == _UpdatePhase.installing) ...[
                              const SizedBox(height: 16),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  value: phase == _UpdatePhase.installing
                                      ? 1
                                      : progress,
                                  minHeight: 8,
                                  semanticsLabel: tr(
                                    context,
                                    'Download progress',
                                    '下載進度',
                                  ),
                                  backgroundColor: ink.withValues(alpha: .15),
                                  valueColor: const AlwaysStoppedAnimation(
                                    lime,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                phase == _UpdatePhase.installing
                                    ? tr(
                                        context,
                                        'Opening installer… please confirm the install.',
                                        '正在開啟安裝程式…請確認安裝。',
                                      )
                                    : '${tr(context, 'Downloading', '下載中')} ${(progress * 100).toStringAsFixed(0)}% · ${(received / 1048576).toStringAsFixed(1)} / $sizeMb MB',
                                style: style(13, FontWeight.w500, ink),
                              ),
                            ],
                            if (phase == _UpdatePhase.error) ...[
                              const SizedBox(height: 16),
                              Semantics(
                                liveRegion: true,
                                child: Text(
                                  tr(
                                    context,
                                    'Download failed. Check your connection and try again.',
                                    '下載失敗，請檢查網路後再試一次。',
                                  ),
                                  style: style(
                                    13,
                                    FontWeight.w500,
                                    dark
                                        ? const Color(0xfff87171)
                                        : const Color(0xffb91c1c),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            // Section 3: actions
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: FilledButton(
                                      onPressed:
                                          phase == _UpdatePhase.downloading ||
                                              phase == _UpdatePhase.installing
                                          ? null
                                          : start,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: lime,
                                        foregroundColor: const Color(
                                          0xff0a0a0a,
                                        ),
                                        minimumSize: const Size.fromHeight(52),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        textStyle: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          phase == _UpdatePhase.error
                                              ? tr(context, 'Retry', '再試一次')
                                              : tr(
                                                  context,
                                                  'Update now',
                                                  '立即更新',
                                                ),
                                          maxLines: 1,
                                          softWrap: false,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed:
                                          phase == _UpdatePhase.installing
                                          ? null
                                          : phase == _UpdatePhase.downloading
                                          ? cancelDownload
                                          : () => Navigator.pop(context),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: ink,
                                        side: BorderSide(
                                          color: ink.withValues(alpha: .35),
                                        ),
                                        minimumSize: const Size.fromHeight(52),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        textStyle: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          decoration: TextDecoration.none,
                                        ),
                                      ),
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          phase == _UpdatePhase.downloading
                                              ? tr(context, 'Cancel', '取消')
                                              : tr(
                                                  context,
                                                  'Skip this time',
                                                  '跳過這次',
                                                ),
                                          maxLines: 1,
                                          softWrap: false,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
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
    minTileHeight: 60,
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
        return Text(
          v == null ? 'FORGE' : 'FORGE ${v.version} (#${v.code})',
          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
        );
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
