import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/profile_avatar.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:forge/main.dart' show ForgeApp;
import 'package:material_ui/material_ui.dart';

// 1x1 transparent PNG.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=';

void main() {
  testWidgets('profile avatar shows picture and can remove it', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    db.setPreference(profilePicKey, base64Encode(base64Decode(_png)));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ProfileAvatar(database: db)),
      ),
    );
    expect(find.byType(ProfilePicView), findsOneWidget);

    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    expect(find.text('Remove picture'), findsOneWidget);
    await tester.tap(find.text('Remove picture'));
    await tester.pumpAndSettle();
    expect(db.preference(profilePicKey), '');
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
  });

  testWidgets('appearance toggles persist and theme is segmented', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    LocalAccount(db).complete({
      ...LocalAccount.defaults,
      'plan': LocalAccount.free,
    }, zh: false);
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Profile picture'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Appearance'), 200);
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();

    expect(find.byType(SegmentedButton<ThemeMode>), findsOneWidget);

    List<bool> switchValues() => tester
        .widgetList<Switch>(find.byType(Switch))
        .map((s) => s.value)
        .toList();
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(db.preference('theme'), 'light');
    // Segmented selection must move off System (stale-route regression).
    final segmented = tester.widget<SegmentedButton<ThemeMode>>(
      find.byType(SegmentedButton<ThemeMode>),
    );
    expect(segmented.selected, {ThemeMode.light});
    // Heading adapts to light theme (not white on white).
    final heading = tester.widget<Text>(find.text('Appearance').last);
    expect(heading.style?.color, isNot(Colors.white));

    await tester.scrollUntilVisible(find.text('Glass navigation bar'), 200);
    await tester.pumpAndSettle();
    expect(find.text('Glass navigation bar'), findsOneWidget);
    // Defaults: glass navigation bar on, the rest off. (The music-disc
    // switch is below the fold, past the nutrition-display section.)
    expect(switchValues(), [true, false, false]);
    final switches = find.byType(Switch);
    await tester.tap(switches.at(0)); // Glass navigation bar off
    await tester.pumpAndSettle();
    expect(db.preference('liquid_glass'), 'false');
    expect(switchValues(), [false, false, false]);
    // Reduce blur is disabled while the glass bar is off.
    expect(tester.widget<Switch>(switches.at(1)).onChanged, isNull);
    await tester.tap(switches.at(0)); // and back on
    await tester.pumpAndSettle();
    expect(switchValues(), [true, false, false]);
    await tester.tap(switches.at(1)); // Reduce blur on only
    await tester.pumpAndSettle();
    expect(db.preference('reduce_blur'), 'true');
    expect(switchValues(), [true, true, false]);
    await tester.tap(switches.at(1)); // Reduce blur off again
    await tester.pumpAndSettle();
    expect(switchValues(), [true, false, false]);
    await tester.tap(switches.at(2)); // Reduce animation on
    await tester.pumpAndSettle();
    expect(db.preference('reduce_animation'), 'true');
    expect(switchValues(), [true, false, true]);
    await tester.scrollUntilVisible(find.text('Performance'), 200);
    expect(find.text('Refresh rate'), findsOneWidget);
    expect(find.text('60 Hz'), findsOneWidget);
    expect(find.text('90 Hz'), findsOneWidget);
    expect(find.text('120 Hz'), findsOneWidget);
    expect(find.textContaining('drain more battery'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Music disc'), 200);
    await tester.pumpAndSettle();
    expect(find.text('Notification access'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.ancestor(
          of: find.text('Music disc'),
          matching: find.byType(Row),
        ),
        matching: find.byType(Switch),
      ),
    ); // Music disc off
    await tester.pumpAndSettle();
    expect(db.preference('music_disc'), 'false');
  });

  testWidgets('font picker previews and persists choice', (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    LocalAccount(db).complete({
      ...LocalAccount.defaults,
      'plan': LocalAccount.free,
    }, zh: false);
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Appearance'), 200);
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();

    expect(find.text('INTER'), findsOneWidget);
    expect(find.text('MANROPE'), findsOneWidget);
    expect(find.text('SPACE GROTESK'), findsOneWidget);
    // Each preview renders in its own typeface.
    final previews = tester
        .widgetList<Text>(find.text('Today 今日訓練'))
        .map((t) => t.style?.fontFamily)
        .toSet();
    expect(previews.length, 3);

    await tester.tap(find.text('MANROPE'));
    await tester.pumpAndSettle();
    expect(db.preference('font_choice'), 'manrope');
    await tester.tap(find.text('SPACE GROTESK'));
    await tester.pumpAndSettle();
    expect(db.preference('font_choice'), 'space_grotesk');
    await tester.scrollUntilVisible(find.text('Text size'), 200);
    await tester.scrollUntilVisible(find.text('Large'), 100);
    await tester.tap(find.text('Small'));
    await tester.pumpAndSettle();
    expect(db.preference('text_scale'), '0.9');
    if (find.text('Large').evaluate().isEmpty) {
      await tester.drag(find.byType(ListView).last, const Offset(0, 300));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Large'));
    await tester.pumpAndSettle();
    expect(db.preference('text_scale'), '1.1');
  });

  testWidgets('profile pic position can be adjusted and saved', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    db.setPreference(profilePicKey, base64Encode(base64Decode(_png)));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ProfileAvatar(database: db)),
      ),
    );
    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    expect(find.text('Adjust position'), findsOneWidget);
    await tester.tap(find.text('Adjust position'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('profile-pic-editor-preview')), findsOneWidget);

    await tester.drag(
      find.byKey(const Key('profile-pic-editor-preview')),
      const Offset(60, 30),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final transform = profilePicTransform(db);
    expect(transform.dx, greaterThan(0.1));
    expect(transform.dy, greaterThan(0.05));
    // Removing clears the framing too.
    await tester.tap(find.byType(ProfileAvatar));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove picture'));
    await tester.pumpAndSettle();
    expect(db.preference(profilePicTransformKey), '');
  });

  testWidgets('glass bar one-time migration, then user choice sticks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // File-backed so the second launch can reopen after ForgeApp's
    // dispose closes the first handle, like a real app restart.
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/forge.db';
    var db = ForgeDatabase.open(path);
    LocalAccount(db).complete({
      ...LocalAccount.defaults,
      'plan': LocalAccount.free,
    }, zh: false);
    // Stale preferences from older builds hide the glass effect.
    db.setPreference('liquid_glass', 'false');
    db.setPreference('reduce_blur', 'true');
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.pumpAndSettle();
    expect(db.preference('glass_nav_v2'), '1');
    expect(db.preference('liquid_glass'), 'true');
    expect(db.preference('reduce_blur'), 'false');
    // Turning it off afterwards is respected on the next launch.
    db.setPreference('liquid_glass', 'false');
    await tester.pumpWidget(const SizedBox.shrink());
    db = ForgeDatabase.open(path);
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.pumpAndSettle();
    expect(db.preference('liquid_glass'), 'false');
  });
}
