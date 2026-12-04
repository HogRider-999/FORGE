import 'package:flutter_test/flutter_test.dart';
import 'package:forge/app/app_shell.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('content respects cutout and navigation respects gesture inset', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 800),
            padding: EdgeInsets.only(top: 48, bottom: 30),
          ),
          child: AppShell(
            destinations: [
              ShellDestination(
                label: 'Home',
                icon: Icons.home,
                page: Text('Content'),
              ),
              ShellDestination(
                label: 'Training',
                icon: Icons.fitness_center,
                page: Text('Training page'),
              ),
            ],
          ),
        ),
      ),
    );
    expect(
      tester.getTopLeft(find.text('Content')).dy,
      greaterThanOrEqualTo(48),
    );
    expect(
      tester.getBottomLeft(find.byTooltip('Training')).dy,
      lessThanOrEqualTo(770),
    );
  });
  for (final width in [400.0, 1000.0]) {
    testWidgets('navigation selects pages at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: AppShell(
            destinations: [
              ShellDestination(
                label: 'First',
                icon: Icons.home,
                page: Text('First page'),
              ),
              ShellDestination(
                label: 'Second',
                icon: Icons.list,
                page: Text('Second page'),
              ),
            ],
          ),
        ),
      );
      expect(find.text('First page'), findsOneWidget);
      expect(
        width < 720 ? find.byTooltip('Second') : find.byType(NavigationRail),
        findsOneWidget,
      );
      await tester.tap(
        width < 720 ? find.byTooltip('Second') : find.text('Second'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Second page'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
