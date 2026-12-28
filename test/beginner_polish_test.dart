import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/application/workout_controller.dart';
import 'package:forge/features/training/presentation/exercise_picker.dart';
import 'package:forge/features/training/presentation/program_page.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

Widget _harness(Widget child, {Locale locale = const Locale('en')}) =>
    MaterialApp(
      locale: locale,
      supportedLocales: const [
        Locale('en'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Scaffold(body: child),
    );

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

void main() {
  testWidgets('remaining kcal pill emphasizes left and over, bilingual', (
    tester,
  ) async {
    await tester.pumpWidget(
      _harness(
        SingleChildScrollView(
          child: NutritionCard(
            total: const NutritionTargets(1500, 100, 150, 50),
            targets: const NutritionTargets(2000, 150, 200, 65),
            onWizard: () {},
            onManual: () {},
          ),
        ),
      ),
    );
    expect(find.text('500 kcal left today'), findsOneWidget);

    await tester.pumpWidget(
      _harness(
        SingleChildScrollView(
          child: NutritionCard(
            total: const NutritionTargets(2300, 100, 150, 50),
            targets: const NutritionTargets(2000, 150, 200, 65),
            onWizard: () {},
            onManual: () {},
          ),
        ),
        locale: _zh,
      ),
    );
    expect(find.text('300 kcal 今日超出'), findsOneWidget);
  });

  testWidgets('exercise picker muscle chips filter without a dialog', (
    tester,
  ) async {
    Exercise ex(String id, String name, String muscle) => Exercise(
      id: id,
      name: name,
      measurement: ExerciseMeasurement.loadReps,
      equipment: 'Barbell',
      archived: false,
      muscle: muscle,
    );
    await tester.pumpWidget(
      _harness(
        ExercisePicker(
          exercises: [
            ex('bench', 'Bench Press', 'Chest'),
            ex('fly', 'Cable Fly', 'Chest'),
            ex('squat', 'Squat', 'Legs'),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.widgetWithText(ChoiceChip, 'All muscles'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Chest'), findsOneWidget);
    expect(find.text('Squat'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Chest'));
    await tester.pump();
    expect(find.text('Bench Press'), findsOneWidget);
    expect(find.text('Squat'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'All muscles'));
    await tester.pump();
    expect(find.text('Squat'), findsOneWidget);
  });

  testWidgets('empty history offers starting the first workout', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(_harness(WorkoutHistoryPage(database: db)));
    await tester.pump();
    expect(
      find.text('No completed workouts yet. Your first one will show up here.'),
      findsOneWidget,
    );
    expect(find.text('Start your first workout'), findsOneWidget);
  });

  testWidgets('first-workout hint dismisses and rest bar toggles vibrate', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: false);
    final workouts = WorkoutRepository(db);
    final controller = WorkoutController(db);
    addTearDown(controller.dispose);
    final eid = ExerciseRepository.movements.first.$1;
    workouts.start('session', DateTime.now());
    workouts.addExercise('session', 'ex', eid);
    controller.startRest('session', eid, 90);
    controller.pauseRest('session');

    await tester.pumpWidget(_harness(WorkoutPage(database: db)));
    await tester.pump();
    expect(find.textContaining('First workout?'), findsOneWidget);
    // Timer is a slim pill now; vibrate lives in the expanded controls.
    expect(find.widgetWithText(FilterChip, 'Vibrate'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('rest_expand')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Vibrate'), findsOneWidget);
    expect(db.preference('haptic_enabled'), isNot('false'));

    await tester.tap(find.widgetWithText(FilterChip, 'Vibrate'));
    await tester.pump();
    expect(db.preference('haptic_enabled'), 'false');

    await tester.tap(find.byTooltip('Got it'));
    await tester.pump();
    expect(find.textContaining('First workout?'), findsNothing);
    expect(db.preference('first_workout_hint_dismissed'), 'true');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('program day scheduled today is highlighted', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final programs = ProgramRepository(db);
    programs.createProgram('p', 'Weekly', ProgramSchedule.weekly);
    programs.createTemplate('push', 'p', 'Push Day');
    programs.createTemplate('legs', 'p', 'Leg Day');
    programs.setWeekly('slot', 'p', DateTime.now().weekday, 'push');

    await tester.pumpWidget(
      _harness(ProgramDetailPage(database: db, programId: 'p')),
    );
    await tester.pump();
    expect(find.text('Push Day'), findsWidgets);
    expect(find.text('Today'), findsWidgets);
    // The chip sits on the Push Day card, not the Leg Day card.
    final pushCard = find.ancestor(
      of: find.text('Push Day').first,
      matching: find.byType(Card),
    );
    expect(
      find.descendant(of: pushCard, matching: find.text('Today')),
      findsOneWidget,
    );
    final legCard = find.ancestor(
      of: find.text('Leg Day').first,
      matching: find.byType(Card),
    );
    expect(
      find.descendant(of: legCard, matching: find.text('Today')),
      findsNothing,
    );
  });
}
