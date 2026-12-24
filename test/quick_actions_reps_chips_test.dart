import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/program_page.dart';
import 'package:forge/features/training/presentation/training_dashboard.dart';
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

TrainingDashboard _dashboard(ForgeDatabase db) => TrainingDashboard(
  database: db,
  openSettings: () async {},
  openTraining: () async {},
);

void main() {
  testWidgets('Today quick actions open weight, food and workout flows', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: false);

    await tester.pumpWidget(_harness(_dashboard(db)));
    await tester.pump();
    expect(find.text('Log weight'), findsOneWidget);
    expect(find.text('Log food'), findsWidgets);
    expect(find.text('Start workout'), findsOneWidget);

    await tester.tap(find.text('Log weight'));
    await tester.pumpAndSettle();
    expect(find.text('Body weight'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // The quick-action row sits above the nutrition card's own Log food.
    await tester.tap(find.text('Log food').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Add food'), findsOneWidget);
  });

  testWidgets('Today quick actions are bilingual and start a workout', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: true);

    await tester.pumpWidget(
      _harness(
        _dashboard(db),
        locale: const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
        ),
      ),
    );
    await tester.pump();
    expect(find.text('記錄體重'), findsOneWidget);
    expect(find.text('記錄飲食'), findsOneWidget);
    expect(find.text('開始訓練'), findsOneWidget);

    await tester.tap(find.text('開始訓練'));
    await tester.pumpAndSettle();
    expect(find.text('自由訓練'), findsWidgets);
    expect(find.text('直接開始空白訓練'), findsOneWidget);
  });

  testWidgets('Target reps chips set a single reps target', (tester) async {
    (String, int, int?, int?)? result;
    await tester.pumpWidget(
      _harness(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<(String, int, int?, int?)>(
                context: context,
                builder: (_) => const TrainingTargetsDialog(
                  existing: TemplateExercise(
                    id: 'te1',
                    exerciseId: 'ex1',
                    name: 'Bench Press',
                    targetSets: 3,
                    targetRepsMin: 8,
                    targetRepsMax: 12,
                    archived: false,
                  ),
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Target reps'), findsOneWidget);
    for (final reps in ['5', '8', '10', '12', '15']) {
      expect(find.widgetWithText(ChoiceChip, reps), findsOneWidget);
    }

    await tester.tap(find.widgetWithText(ChoiceChip, '10'));
    await tester.pump();
    final chip = tester.widget<ChoiceChip>(
      find.widgetWithText(ChoiceChip, '10'),
    );
    expect(chip.selected, isTrue);
    expect(find.widgetWithText(TextFormField, '10'), findsNWidgets(2));

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result, ('ex1', 3, 10, 10));
  });
}
