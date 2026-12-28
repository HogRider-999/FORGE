import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:forge/app/app_shell.dart';

Widget shell({
  bool liquidGlass = true,
  bool reduceBlur = false,
  Brightness brightness = Brightness.dark,
}) => MaterialApp(
  theme: ThemeData(brightness: brightness),
  home: AppShell(
    liquidGlass: liquidGlass,
    reduceBlur: reduceBlur,
    destinations: const [
      ShellDestination(
        label: 'Home',
        icon: Icons.home_outlined,
        page: ColoredBox(color: Colors.red),
      ),
      ShellDestination(
        label: 'Training',
        icon: Icons.fitness_center,
        page: ColoredBox(color: Colors.blue),
      ),
    ],
  ),
);

void main() {
  testWidgets('nav floats over content with frosted glass by default', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(shell());
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.extendBody, isTrue);
    final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
    final blur = filter.filter as ui.ImageFilter;
    expect(blur.toString(), contains('30'));
    // Floating: inset from both sides and lifted off the bottom edge.
    final nav = tester.getRect(find.byType(BackdropFilter));
    final screen = tester.getSize(find.byType(Scaffold));
    expect(nav.left, greaterThanOrEqualTo(10));
    expect(screen.width - nav.right, greaterThanOrEqualTo(10));
    expect(screen.height - nav.bottom, greaterThanOrEqualTo(12));
    // Selected tab sits on its own capsule inside the bar.
    expect(find.byKey(const ValueKey('forge-nav-indicator')), findsOneWidget);
  });

  testWidgets('reduce blur / glass off gives a solid bar, still floating', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(shell(reduceBlur: true));
    final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
    expect(filter.filter.toString(), isNot(contains('30')));
    expect(tester.widget<Scaffold>(find.byType(Scaffold)).extendBody, isTrue);
  });

  testWidgets('light theme glass bar renders and taps switch tabs', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(shell(brightness: Brightness.light));
    final filter = tester.widget<BackdropFilter>(find.byType(BackdropFilter));
    expect(filter.filter.toString(), contains('30'));
    await tester.tap(find.text('Training'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
