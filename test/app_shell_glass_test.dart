import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:forge/app/app_shell.dart';

Widget shell({
  bool liquidGlass = true,
  bool reduceBlur = false,
  double glassBlur = defaultGlassBlur,
  double navBarSize = defaultNavBarSize,
  Brightness brightness = Brightness.dark,
  double textScale = 1,
  ValueChanged<double>? onBottomPadding,
}) => MaterialApp(
  theme: ThemeData(brightness: brightness),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: AppShell(
    liquidGlass: liquidGlass,
    reduceBlur: reduceBlur,
    glassBlur: glassBlur,
    navBarSize: navBarSize,
    destinations: [
      ShellDestination(
        label: 'Home',
        icon: Icons.home_outlined,
        page: Builder(
          builder: (context) {
            onBottomPadding?.call(MediaQuery.paddingOf(context).bottom);
            return const ColoredBox(color: Colors.red);
          },
        ),
      ),
      const ShellDestination(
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
    expect(blur.toString(), contains('18.2'));
    // Floating: inset from both sides and lifted off the bottom edge.
    final nav = tester.getRect(find.byType(BackdropFilter));
    final screen = tester.getSize(find.byType(Scaffold));
    expect(nav.left, greaterThanOrEqualTo(10));
    expect(screen.width - nav.right, greaterThanOrEqualTo(10));
    expect(screen.height - nav.bottom, greaterThanOrEqualTo(10));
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
    expect(filter.filter.toString(), isNot(contains('18.2')));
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
    expect(filter.filter.toString(), contains('18.2'));
    await tester.tap(find.text('Training'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('bar is compact, truly transparent, accent-only selection', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    double? bottomPadding;
    await tester.pumpWidget(shell(onBottomPadding: (v) => bottomPadding = v));
    final nav = tester.getRect(find.byType(BackdropFilter));
    // One size smaller than the old ~70dp bar, capped width, floating.
    expect(nav.height, lessThanOrEqualTo(56));
    expect(nav.height, greaterThanOrEqualTo(50));
    expect(nav.width, lessThanOrEqualTo(340));
    expect(nav.left, greaterThanOrEqualTo(18));
    expect(390 - nav.right, greaterThanOrEqualTo(18));
    expect(844 - nav.bottom, greaterThanOrEqualTo(10));
    // Content padding tracks the compact bar, no oversized dead space.
    expect(bottomPadding, closeTo(76.4, .1));
    // First gradient in the bar is the glass tint: the top specular
    // edge catches the most light and the body stays translucent, but
    // the sheen is strong enough to read as glass even over a black
    // page (a near-zero tint read as a solid bar).
    final gradients = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((d) => d.decoration)
        .whereType<BoxDecoration>()
        .map((d) => d.gradient)
        .whereType<LinearGradient>()
        .toList();
    expect(gradients, isNotEmpty);
    expect(gradients.first.colors.first.a, inInclusiveRange(.2, .32));
    for (final color in gradients.first.colors.skip(1)) {
      expect(color.a, lessThanOrEqualTo(.11));
    }
    // No lime block: the selected capsule gradient is neutral white.
    final capsule = gradients.last;
    for (final color in capsule.colors) {
      expect(color.r, color.g);
      expect(color.g, color.b);
    }
    // Small icon/label, but each slot still clears 44dp touch height.
    expect(tester.widget<Icon>(find.byIcon(Icons.home_outlined)).size, 20);
    expect(tester.widget<Text>(find.text('Home')).style?.fontSize, 9.5);
    expect(
      tester.getSize(find.byType(InkWell).first).height,
      greaterThanOrEqualTo(44),
    );
  });

  testWidgets('frost level maps clear to frosted and preview renders', (
    tester,
  ) async {
    expect(glassBlurSigma(0), 2);
    expect(glassBlurSigma(1), 38);
    expect(glassBlurSigma(defaultGlassBlur), closeTo(18.2, .001));
    expect(glassSaturation(0), lessThan(glassSaturation(1)));
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(shell(glassBlur: 0));
    expect(
      tester
          .widget<BackdropFilter>(find.byType(BackdropFilter))
          .filter
          .toString(),
      contains('2.0'),
    );
    await tester.pumpWidget(shell(glassBlur: 1));
    expect(
      tester
          .widget<BackdropFilter>(find.byType(BackdropFilter))
          .filter
          .toString(),
      contains('38'),
    );
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: GlassBarPreview(blur: .8))),
    );
    expect(find.byType(GlassBarPreview), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('large text grows the bar modestly without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(shell(textScale: 1.6));
    final nav = tester.getRect(find.byType(BackdropFilter));
    expect(nav.height, greaterThan(50));
    expect(nav.height, lessThanOrEqualTo(62));
    expect(tester.takeException(), isNull);
  });

  testWidgets('glass off is solid yet equally compact and floating', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final variant in [
      shell(reduceBlur: true),
      shell(liquidGlass: false),
    ]) {
      await tester.pumpWidget(variant);
      final nav = tester.getRect(find.byType(BackdropFilter));
      expect(nav.height, lessThanOrEqualTo(56));
      expect(nav.left, greaterThanOrEqualTo(18));
      final solid = ThemeData(brightness: Brightness.dark)
          .colorScheme
          .surfaceContainerHigh;
      final colors = tester
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((d) => d.decoration)
          .whereType<BoxDecoration>()
          .map((d) => d.color);
      expect(colors, contains(solid));
    }
  });

  testWidgets('nav bar size scales bar, icon, label and content padding', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    expect(clampNavBarSize(0.1), minNavBarSize);
    expect(clampNavBarSize(9), maxNavBarSize);
    expect(defaultNavBarSize, 1.0);

    double? smallPadding, largePadding;
    await tester.pumpWidget(
      shell(
        navBarSize: minNavBarSize,
        onBottomPadding: (v) => smallPadding = v,
      ),
    );
    final small = tester.getRect(find.byType(BackdropFilter));
    expect(small.width, closeTo(340 * minNavBarSize, 1));
    expect(
      tester.widget<Icon>(find.byIcon(Icons.home_outlined)).size,
      closeTo(20 * minNavBarSize, .01),
    );
    expect(
      tester.widget<Text>(find.text('Home')).style?.fontSize,
      closeTo(9.5 * minNavBarSize, .01),
    );
    // Smallest setting still clears the 44dp touch minimum.
    expect(
      tester.getSize(find.byType(InkWell).first).height,
      greaterThanOrEqualTo(44),
    );
    await tester.tap(find.text('Training'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      shell(
        navBarSize: maxNavBarSize,
        onBottomPadding: (v) => largePadding = v,
      ),
    );
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    final large = tester.getRect(find.byType(BackdropFilter));
    expect(large.height, greaterThan(small.height + 10));
    expect(large.width, greaterThan(340));
    expect(large.left, greaterThanOrEqualTo(10));
    expect(390 - large.right, greaterThanOrEqualTo(10));
    expect(
      tester.widget<Icon>(find.byIcon(Icons.home_outlined)).size,
      closeTo(20 * maxNavBarSize, .01),
    );
    // Content bottom padding grows with the bar so nothing is hidden.
    expect(largePadding, greaterThan(smallPadding! + 10));

    // Settings preview follows the same scale.
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: GlassBarPreview(blur: .45, size: maxNavBarSize)),
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
