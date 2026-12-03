import 'package:flutter_test/flutter_test.dart';
import 'package:forge/app/app_shell.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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
