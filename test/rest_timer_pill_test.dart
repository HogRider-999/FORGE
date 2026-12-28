import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/application/workout_controller.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('rest timer is a slim pill; controls expand on tap', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final workouts = WorkoutRepository(db);
    final controller = WorkoutController(db);
    addTearDown(controller.dispose);
    ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: false);
    final eid = ExerciseRepository.movements.first.$1;
    workouts.start('session', DateTime.now());
    workouts.addExercise('session', 'ex', eid);
    controller.startRest('session', eid, 150);
    controller.pauseRest('session');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: WorkoutPage(database: db)),
      ),
    );
    await tester.pump();

    // Collapsed: one slim row, no preset/vibrate controls taking space.
    final pill = find.byKey(const ValueKey('rest_pill'));
    expect(pill, findsOneWidget);
    expect(tester.getSize(pill).height, lessThan(64));
    expect(find.text('RESTING'), findsNothing);
    expect(find.text('PAUSED'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, '90s'), findsNothing);
    expect(find.widgetWithText(FilterChip, 'Vibrate'), findsNothing);
    expect(
      find.descendant(of: pill, matching: find.byType(LinearProgressIndicator)),
      findsOneWidget,
    );

    // +10s works straight from the pill.
    final base = controller.restRemaining('session')!;
    await tester.tap(find.byKey(const ValueKey('rest_extend')));
    await tester.pump();
    expect(
      controller.restRemaining('session'),
      base + const Duration(seconds: 10),
    );

    // Tap the pill body to expand full controls.
    await tester.tap(find.byKey(const ValueKey('rest_expand')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, '90s'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, '−10s'), findsOneWidget);
    expect(find.widgetWithText(FilterChip, 'Vibrate'), findsOneWidget);
    expect(tester.getSize(pill).height, greaterThan(64));

    // Preset sets the remaining time.
    await tester.tap(find.widgetWithText(ActionChip, '90s'));
    await tester.pump();
    expect(
      controller.restRemaining('session')!.inSeconds,
      inInclusiveRange(89, 90),
    );

    // Collapse again, then dismiss from the pill.
    await tester.tap(find.byKey(const ValueKey('rest_expand')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, '90s'), findsNothing);
    await tester.tap(find.byTooltip('Dismiss rest timer'));
    await tester.pump();
    expect(find.byKey(const ValueKey('rest_pill')), findsNothing);
    expect(controller.restRemaining('session'), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('rest pill fits 320px at 1.6x text, light theme', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final workouts = WorkoutRepository(db);
    final controller = WorkoutController(db);
    addTearDown(controller.dispose);
    ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: false);
    final eid = ExerciseRepository.movements.first.$1;
    workouts.start('session', DateTime.now());
    workouts.addExercise('session', 'ex', eid);
    controller.startRest('session', eid, 150);
    controller.pauseRest('session');

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(brightness: Brightness.light),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 640),
            textScaler: TextScaler.linear(1.6),
          ),
          child: Scaffold(body: WorkoutPage(database: db)),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('rest_pill')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('rest_expand')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.widgetWithText(FilterChip, 'Vibrate'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
