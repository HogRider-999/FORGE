import 'dart:convert';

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
    final avatar = tester.widget<CircleAvatar>(find.byType(CircleAvatar));
    expect(avatar.backgroundImage, isA<MemoryImage>());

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
    expect(find.text('Liquid Glass'), findsOneWidget);
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(db.preference('theme'), 'light');

    final switches = find.byType(Switch);
    await tester.tap(switches.at(0)); // Liquid Glass off
    await tester.pumpAndSettle();
    expect(db.preference('liquid_glass'), 'false');
    await tester.tap(switches.at(2)); // Reduce animation on
    await tester.pumpAndSettle();
    expect(db.preference('reduce_animation'), 'true');
    expect(find.text('Performance'), findsOneWidget);
    expect(find.text('High refresh rate'), findsOneWidget);
  });
}
