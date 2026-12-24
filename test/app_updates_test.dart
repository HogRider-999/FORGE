import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/updates/app_updates.dart';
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

  final downloads = <Object?>[];
  setUp(() {
    downloads.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppUpdates.channel, (call) async {
          if (call.method == 'installed') {
            return {'version': '0.5.2', 'code': 21};
          }
          if (call.method == 'download') downloads.add(call.arguments);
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
    await tester.pump(const Duration(milliseconds: 400));
    expect(downloads, [22]);
    expect(find.text('Downloads'), findsOneWidget);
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
