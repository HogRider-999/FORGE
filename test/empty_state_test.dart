import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/empty_state.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('empty state offers only a supplied working action', (
    tester,
  ) async {
    var invoked = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EmptyState(
            message: 'No records',
            action: TextButton(
              onPressed: () => invoked = true,
              child: const Text('Add'),
            ),
          ),
        ),
      ),
    );
    expect(find.text('No records'), findsOneWidget);
    await tester.tap(find.text('Add'));
    expect(invoked, isTrue);
  });
}
