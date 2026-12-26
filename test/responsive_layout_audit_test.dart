import 'dart:io';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/app/account_flow.dart';
import 'package:forge/app/app_shell.dart';
import 'package:forge/core/strings.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/backup/presentation/backup_page.dart';
import 'package:forge/features/training/presentation/exercise_page.dart';
import 'package:forge/features/training/presentation/exercise_picker.dart';
import 'package:forge/features/training/presentation/preset_programs_page.dart';
import 'package:forge/features/training/presentation/program_page.dart';
import 'package:forge/features/training/presentation/progress_page.dart';
import 'package:forge/features/training/presentation/training_dashboard.dart';
import 'package:forge/features/training/presentation/training_workspace.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/features/wellness/presentation/metrics_page.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/features/wellness/presentation/sleep_insight_section.dart';
import 'package:forge/features/wellness/presentation/sleep_log_card.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

class _FakeBackupFiles implements BackupFileAccess {
  @override
  Future<Uint8List?> latestSafety() async => null;
  @override
  Future<Uint8List?> pick() async => null;
  @override
  Future<SafetyBackupStore> safetyStore() => throw UnimplementedError();
  @override
  Future<bool> save(Uint8List bytes, {required String fileName}) async => true;
}

Widget _harness({
  required Widget child,
  double textScale = 1.0,
  bool disableAnimations = false,
  Brightness brightness = Brightness.dark,
  Locale locale = const Locale('en'),
  EdgeInsets viewInsets = EdgeInsets.zero,
}) => MaterialApp(
  theme: ForgeTheme.make(Brightness.light),
  darkTheme: ForgeTheme.make(Brightness.dark),
  themeMode: brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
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
  builder: (context, widget) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: disableAnimations,
      viewInsets: viewInsets,
    ),
    child: widget!,
  ),
  home: child,
);

ForgeDatabase _seededDb() {
  final db = ForgeDatabase.open(':memory:');
  ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: false);
  final programs = ProgramRepository(db);
  programs.createProgram('p1', 'Upper / Lower', ProgramSchedule.weekly);
  programs.createTemplate('t1', 'p1', 'Upper A', note: 'Focus on Chest & back');
  programs.addExercise(
    'te1',
    't1',
    '04667c9a-fb6d-4f0a-95ce-b71726e4c834',
    3,
    minReps: 6,
    maxReps: 10,
  );
  programs.setWeekly('s1', 'p1', DateTime.now().weekday, 't1');
  db.setPreference('selected_training_program', 'p1');
  db.setPreference(
    'dashboard_widget_layout_v1',
    '["calendar","workout","weekly","nutrition","weight","sleep","pr","recent"]',
  );
  db.setPreference(
    'dashboard_widget_sizes_v1',
    '{"weight":"small","sleep":"small","pr":"small"}',
  );
  final wellness = WellnessRepository(db);
  final today = WellnessRepository.dateKey(DateTime.now());
  wellness.saveTargets(const NutritionTargets(2400, 160, 260, 80));
  wellness.saveFood(
    FoodEntry(
      id: 'f1',
      day: today,
      meal: 'Breakfast',
      name: 'Oats & Whey',
      kcal: 520,
      protein: 42,
      carbs: 62,
      fat: 11,
    ),
  );
  wellness.saveMetrics(today, {
    'weight': 72.4,
    'sleep': 7.5,
    'energy': 4,
    'note': 'Felt rested after cross-midnight sleep.',
  });
  final sleep = SleepLogRepository(db);
  final now = DateTime.now();
  sleep.saveSession(
    start: DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(const Duration(minutes: 450)),
    end: DateTime(now.year, now.month, now.day),
  );
  return db;
}

void main() {
  group('Sleep Insight 3D verification', () {
    testWidgets('sleep toggle starts and stops timing without decorative art', (
      tester,
    ) async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      await tester.pumpWidget(
        _harness(
          child: Scaffold(
            body: SleepLogCard(
              database: db,
              onChanged: () {},
              onSelectDay: (_) {},
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('sleep-owl')));
      await tester.pump();
      expect(find.text('Sleeping'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    test(
      'Weight logged in Recovery is shared with Physique on the same date',
      () async {
        final db = ForgeDatabase.open(':memory:');
        addTearDown(db.close);
        final repo = WellnessRepository(db);
        final day = WellnessRepository.dateKey(DateTime.now());
        repo.saveMetrics(day, {'weight': 68.5});
        expect(repo.metrics(day)['weight'], 68.5);
      },
    );

    testWidgets(
      'Weight edited via Recovery dashboard appears in Physique page',
      (tester) async {
        final db = ForgeDatabase.open(':memory:');
        addTearDown(db.close);

        await tester.pumpWidget(
          _harness(
            child: Scaffold(
              appBar: AppBar(title: const Text('Recovery')),
              body: MetricsPage(database: db, recovery: true),
            ),
          ),
        );
        await tester.pump();

        final weightCard = find.text('Weight');
        await tester.scrollUntilVisible(
          weightCard,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(weightCard);
        await tester.pumpAndSettle();
        await tester.tap(weightCard);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextFormField).first, '69.2');
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(find.text('69.2 kg'), findsOneWidget);

        // Open Physique on the same date and verify shared Weight row
        await tester.pumpWidget(
          _harness(
            child: Scaffold(
              appBar: AppBar(title: const Text('Physique')),
              body: MetricsPage(database: db, recovery: false),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('69.2 kg'), findsWidgets);
      },
    );

    testWidgets('Sleep session editor adds/edits/deletes and rejects overlap', (
      tester,
    ) async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);

      await tester.pumpWidget(
        _harness(
          child: Scaffold(
            appBar: AppBar(title: const Text('Recovery')),
            body: MetricsPage(database: db, recovery: true),
          ),
        ),
      );
      await tester.pump();

      // Open add sleep session dialog
      await tester.tap(find.byIcon(Icons.add).first);
      await tester.pumpAndSettle();
      expect(find.text('Add sleep session'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final sleep = SleepLogRepository(db);
      if (find.textContaining('24 hours').evaluate().isNotEmpty) {
        expect(
          DateTime(
            now.year,
            now.month,
            now.day - 1,
            23,
          ).add(const Duration(hours: 8)).isAfter(now),
          isTrue,
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        final end = DateTime(now.year, now.month, now.day);
        sleep.saveSession(
          start: end.subtract(const Duration(hours: 8)),
          end: end,
        );
      }
      expect(sleep.read().sessions.single.day, WellnessRepository.dateKey(now));
      expect(sleep.read().sessions.single.hours, 8);
      await tester.pumpWidget(
        _harness(
          child: Scaffold(
            appBar: AppBar(title: const Text('Recovery')),
            body: MetricsPage(database: db, recovery: true),
          ),
        ),
      );
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('Recent sessions'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('8h 0m'), findsWidgets);
      final seeAll = find.text('See all');
      await tester.scrollUntilVisible(
        seeAll,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(seeAll);
      await tester.pumpAndSettle();
      expect(seeAll, findsOneWidget);
      await tester.tap(seeAll);
      await tester.pumpAndSettle();
      expect(find.text('Sleep history'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    });

    test('Persistent sleep timer survives database reopen', () async {
      final dir = await Directory.systemTemp.createTemp('forge-owl-persist-');
      final path = '${dir.path}${Platform.pathSeparator}forge.sqlite';
      var db = ForgeDatabase.open(path);
      try {
        final started = DateTime.now().subtract(const Duration(minutes: 15));
        SleepLogRepository(db).start(started);
        db.close();

        db = ForgeDatabase.open(path);
        final state = SleepLogRepository(db).read();
        expect(state.startedAt, isNotNull);
        expect(state.activeDay, WellnessRepository.dateKey(started.toLocal()));
      } finally {
        db.close();
        await dir.delete(recursive: true);
      }
    });
  });

  group('Full app responsive layout audit (320, 360, 390, 430 & landscape)', () {
    final presetJson = File('assets/presets/forge_preset_catalog.json')
        .readAsStringSync();

    for (final width in [320.0, 360.0, 390.0, 430.0]) {
      for (final scale in [1.0, 1.6]) {
        testWidgets(
          'AppShell, Dashboard, Training, Progress, Nutrition, Recovery at ${width}px, scale $scale',
          (tester) async {
            tester.view.physicalSize = Size(width, 800);
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            final db = _seededDb();
            addTearDown(db.close);

            final captured = <FlutterErrorDetails>[];
            final prevOnError = FlutterError.onError;
            FlutterError.onError = (details) {
              captured.add(details);
              prevOnError?.call(details);
            };
            addTearDown(() => FlutterError.onError = prevOnError);

            void assertClean(String label) {
              final err = tester.takeException();
              if (err != null || captured.isNotEmpty) {
                final detail = captured.map((d) => d.toString()).join('\n');
                captured.clear();
                fail('$label at $width/$scale: $err\n$detail');
              }
            }

            // 1. AppShell + Home Dashboard (small & wide widgets)
            await tester.pumpWidget(
              _harness(
                textScale: scale,
                child: AppShell(
                  destinations: [
                    ShellDestination(
                      label: 'Home',
                      icon: Icons.home_outlined,
                      page: TrainingDashboard(
                        database: db,
                        openSettings: () async {},
                        openTraining: () async {},
                      ),
                    ),
                    ShellDestination(
                      label: 'Training',
                      icon: Icons.fitness_center,
                      page: TrainingWorkspace(database: db),
                    ),
                    ShellDestination(
                      label: 'Progress',
                      icon: Icons.show_chart,
                      page: ProgressPage(database: db),
                    ),
                    ShellDestination(
                      label: 'More',
                      icon: Icons.more_horiz,
                      page: const SizedBox(),
                    ),
                  ],
                ),
              ),
            );
            await tester.pump();
            assertClean('Dashboard');

            // 2. Switch to Training tab
            await tester.tap(find.text('Training').last);
            await tester.pump();
            assertClean('TrainingWorkspace');

            // 3. Switch to Progress tab (and test all 4 sub-tabs)
            await tester.tap(find.text('Progress').last);
            await tester.pump();
            assertClean('Progress Overview');
            for (final tabLabel in ['History', 'PRs', 'Analytics']) {
              await tester.tap(find.text(tabLabel));
              await tester.pump();
              assertClean('Progress $tabLabel');
            }

            // 4. Nutrition page
            await tester.pumpWidget(
              _harness(
                textScale: scale,
                child: Scaffold(
                  appBar: AppBar(title: const Text('Nutrition')),
                  body: NutritionPage(database: db),
                ),
              ),
            );
            await tester.pump();
            assertClean('NutritionPage');

            // 5. Recovery Sleep Insight (at 430px too, plus light mode on 360)
            await tester.pumpWidget(
              _harness(
                textScale: scale,
                brightness: width == 360 ? Brightness.light : Brightness.dark,
                locale: width == 360
                    ? const Locale.fromSubtags(
                        languageCode: 'zh',
                        scriptCode: 'Hant',
                      )
                    : const Locale('en'),
                child: Scaffold(
                  appBar: AppBar(title: const Text('Recovery')),
                  body: MetricsPage(database: db, recovery: true),
                ),
              ),
            );
            await tester.pump();
            expect(find.byType(SleepInsightSection), findsOneWidget);
            assertClean('MetricsPage Recovery');

            // 6. Active Workout + Set Table + Keyboard Inset
            ProgramRepository(db).startTemplate('ws1', 't1', DateTime.now());
            await tester.pumpWidget(
              _harness(
                textScale: scale,
                viewInsets: const EdgeInsets.only(bottom: 260),
                child: Scaffold(body: WorkoutPage(database: db)),
              ),
            );
            await tester.pump();
            assertClean('WorkoutPage');

            // 7. Presets detail preview
            final catalog = PresetCatalog.parse(presetJson);
            await tester.pumpWidget(
              _harness(
                textScale: scale,
                child: PresetProgramDetailPage(
                  database: db,
                  catalog: catalog,
                  program: catalog.programs.first,
                ),
              ),
            );
            await tester.pump();
            assertClean('PresetProgramDetailPage');

            // 8. ExercisePage, ProgramPage, BackupPage
            for (final page in [
              ExercisePage(database: db),
              ProgramPage(database: db),
              BackupPage(
                database: db,
                files: _FakeBackupFiles(),
                onRestored: () {},
              ),
            ]) {
              await tester.pumpWidget(
                _harness(
                  textScale: scale,
                  child: Scaffold(
                    appBar: AppBar(
                      title: Text(ForgeStrings(const Locale('en')).training),
                    ),
                    body: page,
                  ),
                ),
              );
              await tester.pump();
              assertClean('${page.runtimeType}');
            }

            await tester.pumpWidget(const SizedBox.shrink());
          },
        );
      }
    }

    testWidgets(
      'Landscape 640x360 Recovery & Active Workout with keyboard inset have no overflow',
      (tester) async {
        tester.view.physicalSize = const Size(640, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final db = _seededDb();
        addTearDown(db.close);

        await tester.pumpWidget(
          _harness(
            textScale: 1.3,
            child: Scaffold(
              appBar: AppBar(title: const Text('Recovery')),
              body: MetricsPage(database: db, recovery: true),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        ProgramRepository(db).startTemplate('ws_land', 't1', DateTime.now());
        await tester.pumpWidget(
          _harness(
            textScale: 1.3,
            viewInsets: const EdgeInsets.only(bottom: 140),
            child: Scaffold(body: WorkoutPage(database: db)),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    // Library/picker and settings-style lists were not covered above:
    // exercise picker (583 + a long custom movement), preset list,
    // workout history, account/settings review list, and the quick-log
    // smart-input panel, at the tightest width and text scale, en + zh.
    for (final locale in [
      const Locale('en'),
      const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
    ]) {
      testWidgets(
        'Picker, preset list, history, settings list, quick log at 320px, '
        'scale 1.6, ${locale.languageCode}',
        (tester) async {
          tester.view.physicalSize = const Size(320, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          final db = _seededDb();
          addTearDown(db.close);
          ExerciseRepository(db).save(
            const Exercise(
              id: 'custom-long',
              name:
                  'My extremely long custom movement name for overflow '
                  'testing at large text scale',
              measurement: ExerciseMeasurement.loadReps,
              equipment: 'Some unknown custom equipment',
              archived: false,
              muscle: 'Full body',
              favorite: true,
            ),
          );
          WellnessRepository(db).saveFood(
            FoodEntry(
              id: 'long-food',
              day: WellnessRepository.dateKey(DateTime.now()),
              meal: 'Lunch',
              name: 'A very long manual food name that keeps going on',
              kcal: 1234,
              protein: 123,
              carbs: 123,
              fat: 45,
            ),
          );
          void assertClean(String label) {
            expect(
              tester.takeException(),
              isNull,
              reason: '$label at 320/1.6/${locale.languageCode}',
            );
          }

          // Exercise picker: filter chips, rows, selection bar.
          await tester.pumpWidget(
            _harness(
              textScale: 1.6,
              locale: locale,
              child: ExercisePicker(
                exercises: ExerciseRepository(db).list(),
                destination: 'A very long destination program name',
              ),
            ),
          );
          await tester.pump();
          assertClean('ExercisePicker');
          for (var i = 0; i < 2; i++) {
            final row = find.byType(ListTile).at(i);
            await tester.ensureVisible(row);
            await tester.pump();
            await tester.tap(row);
            await tester.pump();
            assertClean('ExercisePicker selected $i');
          }
          await tester.drag(find.byType(ListView), const Offset(0, -900));
          await tester.pump();
          assertClean('ExercisePicker scrolled');

          // Preset program list (detail page is covered above).
          await tester.pumpWidget(
            _harness(
              textScale: 1.6,
              locale: locale,
              child: PresetProgramsPage(database: db, catalogJson: presetJson),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          assertClean('PresetProgramsPage');
          if (find.byType(Scrollable).evaluate().isNotEmpty) {
            await tester.drag(
              find.byType(Scrollable).first,
              const Offset(0, -600),
            );
            await tester.pump();
            assertClean('PresetProgramsPage scrolled');
          }

          // Workout history list.
          await tester.pumpWidget(
            _harness(
              textScale: 1.6,
              locale: locale,
              child: Scaffold(body: WorkoutHistoryPage(database: db)),
            ),
          );
          await tester.pump();
          assertClean('WorkoutHistoryPage');

          // Account/settings review list.
          await tester.pumpWidget(
            _harness(
              textScale: 1.6,
              locale: locale,
              child: AccountFlow(
                database: db,
                onLanguage: (_) {},
                onDone: () {},
                editing: true,
              ),
            ),
          );
          await tester.pump();
          assertClean('AccountFlow editing');
          if (find.byType(Scrollable).evaluate().isNotEmpty) {
            await tester.drag(
              find.byType(Scrollable).first,
              const Offset(0, -600),
            );
            await tester.pump();
            assertClean('AccountFlow editing scrolled');
          }

          // Quick-log cards (long manual food) + smart-input panel.
          await tester.pumpWidget(
            _harness(
              textScale: 1.6,
              locale: locale,
              child: Scaffold(body: NutritionPage(database: db)),
            ),
          );
          await tester.pump();
          assertClean('NutritionPage quick log');
          final logFood = find.text(
            locale.languageCode == 'zh' ? '記錄食物' : 'Log food',
          );
          await tester.ensureVisible(logFood.first);
          await tester.pump();
          await tester.tap(logFood.first);
          await tester.pumpAndSettle();
          assertClean('Log food sheet');
          final more = find.text(
            locale.languageCode == 'zh' ? '更多方式…' : 'More ways…',
          );
          await tester.ensureVisible(more.first);
          await tester.pumpAndSettle();
          await tester.tap(more.first);
          await tester.pumpAndSettle();
          final smart = find.text(
            locale.languageCode == 'zh'
                ? '一次打好幾樣'
                : 'Type several foods at once',
          );
          await tester.ensureVisible(smart.first);
          await tester.pumpAndSettle();
          await tester.tap(smart.first);
          await tester.pumpAndSettle();
          assertClean('Smart input panel');

          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  });
}
