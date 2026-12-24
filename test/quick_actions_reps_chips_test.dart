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
  testWidgets('Today weight card logs weight, no quick-action row', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: false);

    await tester.pumpWidget(_harness(_dashboard(db)));
    await tester.pump();
    // Standalone weight block; the old 3-button row is gone.
    expect(find.text('Body weight'), findsOneWidget);
    expect(find.text('Log weight'), findsOneWidget);
    expect(find.text("Tap to log today's weight"), findsOneWidget);
    expect(find.text('Start workout'), findsNothing);
    expect(find.text('Weight'), findsNothing);

    await tester.tap(find.text('Log weight'));
    await tester.pumpAndSettle();
    expect(find.text('Body weight'), findsWidgets);
    await tester.enterText(find.byType(TextFormField), '59.3');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('59.3 kg'), findsOneWidget);
    expect(find.textContaining('Logged today'), findsOneWidget);
  });

  testWidgets('Today weight card is bilingual', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: true);
    final today = DateTime.now();
    WellnessRepository(db)
        .saveMetrics(WellnessRepository.dateKey(today), {'weight': 59.3});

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
    expect(find.text('體重'), findsOneWidget);
    expect(find.text('59.3 kg'), findsOneWidget);
    expect(find.text('修改'), findsOneWidget);
    expect(find.text('開始訓練'), findsNothing);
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
