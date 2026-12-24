import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/updates/app_updates.dart';
import 'package:forge/features/updates/update_downloader.dart';
import 'package:material_ui/material_ui.dart';

Map<String, Object> release(int code) => {
  'tag_name': 'android-$code',
  'name': 'FORGE 0.5.2 · Android $code',
  'draft': false,
  'body': '- Faster sync\n- UI polish',
  'prerelease': false,
  'assets': [
    {
      'name': 'FORGE.apk',
      'state': 'uploaded',
      'size': 117991379,
      'browser_download_url':
          'https://github.com/HogRider-999/FORGE/releases/download/android-$code/FORGE.apk',
    },
  ],
};

class FakeDownload implements UpdateDownloader {
  @override
  void cancel() {}
  FakeDownload({this.failFirst = false});
  final bool failFirst;
  int attempts = 0;
  @override
  Future<String> run({
    required String url,
    required int code,
    required int expectedBytes,
    required void Function(int received, int total) onProgress,
  }) async {
    attempts++;
    onProgress(expectedBytes ~/ 2, expectedBytes);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    if (failFirst && attempts == 1) throw Exception('network');
    onProgress(expectedBytes, expectedBytes);
    return '/cache/updates/FORGE-$code.apk';
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Only published, version-pinned FORGE APKs are accepted', () {
    expect(AndroidRelease.parse(release(22)).code, 22);
    for (final data in [
      {...release(22), 'draft': true},
      {...release(22), 'prerelease': true},
      {...release(22), 'assets': []},
      {...release(22), 'tag_name': 'android-23'},
      {...release(22), 'tag_name': 'android-22/other'},
      {
        ...release(22),
        'assets': [
          {
            'name': 'FORGE.apk',
            'state': 'uploaded',
            'size': 1,
            'browser_download_url': 'https://example.org/FORGE.apk',
          },
        ],
      },
    ]) {
      expect(() => AndroidRelease.parse(data), throwsFormatException);
    }
  });

  test('Compare commits become per-update change lines', () {
    final changes = AndroidRelease.parseCompare({
      'commits': [
        {
          'commit': {'message': 'feat: glass update dialog\n\nbody'},
        },
        {
          'commit': {'message': 'Merge branch master'},
        },
        {
          'commit': {'message': 'Fix toggles not updating'},
        },
        {
          'commit': {'message': 'fix(ui): fix toggles not updating'},
        },
        {
          'commit': {'message': 'chore: bump version'},
        },
      ],
    });
    // Newest first, prefixes stripped, merge + duplicates removed.
    expect(changes, [
      'Bump version',
      'Fix toggles not updating',
      'Glass update dialog',
    ]);
    expect(AndroidRelease.parseCompare(null), isEmpty);
    expect(AndroidRelease.parseCompare({'commits': 'nope'}), isEmpty);
  });

  final downloads = <Object?>[];
  final installs = <Object?>[];
  setUp(() {
    downloads.clear();
    installs.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppUpdates.channel, (call) async {
          if (call.method == 'installed') {
            return {'version': '0.5.2', 'code': 21};
          }
          if (call.method == 'download') downloads.add(call.arguments);
          if (call.method == 'install') installs.add(call.arguments);
          return true;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppUpdates.channel, null);
  });
  Future<BuildContext> showTile(WidgetTester tester, AppUpdates updates) async {
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: UpdateTile(updates))),
    );
    await tester.pumpAndSettle();
    return tester.element(find.byType(UpdateTile));
  }

  testWidgets('Dismiss, throttle automatic prompts, then download manually', (
    tester,
  ) async {
    var calls = 0;
    final updates = AppUpdates(
      fetch: () async {
        calls++;
        return release(22);
      },
      downloader: () => FakeDownload(),
    );
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final context = await showTile(tester, updates);
    final check = updates.check(context);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('New update is available'), findsOneWidget);
    expect(find.text("What's changed"), findsOneWidget);
    expect(find.text('Faster sync'), findsOneWidget);
    await tester.tap(find.text('Skip this time'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await check;
    await updates.check(context);
    expect(calls, 1);
    expect(downloads, isEmpty);
    await tester.tap(find.text('Check for updates'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Update now'));
    await tester.pump();
    expect(find.textContaining('Downloading 50%'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    expect(installs, ['/cache/updates/FORGE-22.apk']);
    expect(downloads, isEmpty);
    expect(find.text('New update is available'), findsNothing);
  });

  testWidgets('Download error shows retry, then installs', (tester) async {
    final fake = FakeDownload(failFirst: true);
    final updates = AppUpdates(
      fetch: () async => release(22),
      downloader: () => fake,
    );
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final context = await showTile(tester, updates);
    final check = updates.check(context, manual: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Update now'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('Download failed'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 400));
    await check;
    expect(fake.attempts, 2);
    expect(installs, ['/cache/updates/FORGE-22.apk']);
  });

  testWidgets('Known update prompts after login, skip suppresses session', (
    tester,
  ) async {
    var calls = 0;
    final updates = AppUpdates(
      fetch: () async {
        calls++;
        return release(22);
      },
      downloader: () => FakeDownload(),
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final context = await showTile(tester, updates);
    // Cold-launch check completes behind the login route: no dialog yet.
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('login')),
      ),
    );
    await tester.pumpAndSettle();
    await updates.check(context);
    await tester.pumpAndSettle();
    expect(find.text('New update is available'), findsNothing);
    expect(calls, 1);
    // Login finishes and Home becomes current: prompt without refetching,
    // despite the 6-hour automatic throttle.
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    final check = updates.check(context, afterLogin: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('New update is available'), findsOneWidget);
    expect(calls, 1);
    final updateSize = tester.getSize(
      find.ancestor(
        of: find.text('Update now'),
        matching: find.byType(FilledButton),
      ),
    );
    final skipSize = tester.getSize(
      find.ancestor(
        of: find.text('Skip this time'),
        matching: find.byType(OutlinedButton),
      ),
    );
    expect(updateSize.height, skipSize.height);
    expect(tester.widget<Text>(find.text('Skip this time')).maxLines, 1);
    await tester.tap(find.text('Skip this time'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await check;
    // Skipped this session: entering Home again does not re-prompt.
    await updates.check(context, afterLogin: true);
    await tester.pumpAndSettle();
    expect(find.text('New update is available'), findsNothing);
    expect(calls, 1);
  });

  testWidgets('Cold launch via navigator context prompts on open', (
    tester,
  ) async {
    final navKey = GlobalKey<NavigatorState>();
    var calls = 0;
    final updates = AppUpdates(
      fetch: () async {
        calls++;
        return release(22);
      },
      navigatorKey: () => navKey,
      downloader: () => FakeDownload(),
    );
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navKey,
        home: const Scaffold(body: Text('home')),
      ),
    );
    await tester.pumpAndSettle();
    // Exactly what main.dart does on cold launch: the Navigator's own
    // context, which sits above every route.
    final check = updates.check(navKey.currentContext!);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('New update is available'), findsOneWidget);
    await tester.tap(find.text('Skip this time'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await check;
    // Home-visible retry does not re-prompt after Skip this session.
    await updates.check(navKey.currentContext!, afterLogin: true);
    await tester.pumpAndSettle();
    expect(find.text('New update is available'), findsNothing);
    expect(calls, 1);
  });

  testWidgets("What's changed shows commits, falls back to notes", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Commits fetched: they replace the static release-notes body.
    final withCommits = AppUpdates(
      fetch: () async => release(22),
      fetchChanges: (from, to) async {
        if (from != 21 || to != 22) throw StateError('$from $to');
        return {
          'commits': [
            {
              'commit': {'message': 'Profile picture support'},
            },
            {
              'commit': {'message': 'Liquid glass nav'},
            },
          ],
        };
      },
      downloader: () => FakeDownload(),
    );
    var context = await showTile(tester, withCommits);
    var check = withCommits.check(context, manual: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Liquid glass nav'), findsOneWidget);
    expect(find.text('Profile picture support'), findsOneWidget);
    expect(find.text('Faster sync'), findsNothing);
    await tester.tap(find.text('Skip this time'));
    await tester.pump(const Duration(milliseconds: 400));
    await check;
    // Compare fails: release-notes body is the fallback.
    final fallback = AppUpdates(
      fetch: () async => release(22),
      fetchChanges: (from, to) async => throw Exception('offline'),
      downloader: () => FakeDownload(),
    );
    context = await showTile(tester, fallback);
    check = fallback.check(context, manual: true);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Faster sync'), findsOneWidget);
    await tester.tap(find.text('Skip this time'));
    await tester.pump(const Duration(milliseconds: 400));
    await check;
  });

  for (final code in [20, 21, 0]) {
    testWidgets('No automatic alert for build $code or offline', (
      tester,
    ) async {
      final updates = AppUpdates(
        fetch: () async {
          if (code == 0) throw Exception('offline');
          return release(code);
        },
      );
      final context = await showTile(tester, updates);
      final check = updates.check(context);
      await tester.pumpAndSettle();
      await check;
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      await tester.tap(find.text('Check for updates'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining(code == 0 ? 'Cannot check' : 'up to date'),
        findsOneWidget,
      );
      expect(downloads, isEmpty);
    });
  }
}
