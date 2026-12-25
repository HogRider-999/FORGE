import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/app/account_flow.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/backup/presentation/backup_page.dart';
import 'package:forge/features/connect/presentation/connect_page.dart';
import 'package:forge/features/updates/app_updates.dart';
import 'package:forge/features/wellness/application/phase_plan.dart';
import 'package:forge/features/wellness/presentation/metrics_page.dart';
import 'package:forge/features/wellness/presentation/nutrition_page.dart';
import 'package:forge/features/wellness/presentation/phase_graph.dart';
import 'package:forge/features/wellness/presentation/sleep_session_editor.dart';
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

/// 320px phone, 1.6x text — the tightest supported layout.
Widget _harness(
  Widget child, {
  Brightness brightness = Brightness.dark,
  Locale locale = const Locale('en'),
  bool disableAnimations = false,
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
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: const TextScaler.linear(1.6),
      disableAnimations: disableAnimations,
    ),
    child: child!,
  ),
  home: child,
);

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _scrollToEnd(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
    await tester.pump();
    expect(tester.takeException(), isNull);
  }
}

void main() {
  testWidgets('physique empty state guides, cell tap edits one field', (
    tester,
  ) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(Scaffold(body: MetricsPage(database: db, recovery: false))),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    // Tapping the Weight value opens the single-field editor.
    await tester.tap(find.text('Weight').first);
    await tester.pumpAndSettle();
    expect(find.text('Daily measurements'), findsOneWidget);
    expect(
      tester.getSize(find.widgetWithText(FilledButton, 'Save')).height,
      greaterThanOrEqualTo(44),
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await _scrollToEnd(tester);
    expect(find.text('Nothing logged yet.'), findsOneWidget);
  });

  testWidgets('recovery keeps moon, empty guidance, 48dp start (zh, light)', (
    tester,
  ) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(
        Scaffold(body: MetricsPage(database: db, recovery: true)),
        brightness: Brightness.light,
        locale: const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
        ),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.nightlight_round), findsOneWidget);
    expect(find.textContaining('尚無紀錄'), findsWidgets);
    final start = find.byKey(const ValueKey('sleep-owl'));
    expect(tester.getSize(start).height, greaterThanOrEqualTo(48));
    await _scrollToEnd(tester);
  });

  testWidgets('sleep session editor: 52dp date/time, duration hero', (
    tester,
  ) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showSleepSessionEditor(context, db, DateTime.now()),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Add sleep session'), findsOneWidget);
    expect(find.text('8h 0m'), findsOneWidget);
    for (final button in find.byType(OutlinedButton).evaluate()) {
      expect(
        tester.getSize(find.byWidget(button.widget)).height,
        greaterThanOrEqualTo(44),
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('backup + connect at 320/1.6: status, switches, actions', (
    tester,
  ) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(
        Scaffold(
          body: BackupPage(
            database: db,
            files: _FakeBackupFiles(),
            onRestored: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Backup status'), findsOneWidget);
    expect(find.textContaining('No backup yet'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      _harness(Scaffold(body: ConnectPage(database: db))),
    );
    await tester.pump();
    expect(find.text('FORGE Connect'), findsOneWidget);
    for (final tile in find.byType(SwitchListTile).evaluate()) {
      expect(
        tester.getSize(find.byWidget(tile.widget)).height,
        greaterThanOrEqualTo(56),
      );
    }
    await _scrollToEnd(tester);
    expect(find.textContaining('No direct ChatGPT link'), findsOneWidget);
  });

  testWidgets('onboarding: skip never blocks, nickname survives back (zh)', (
    tester,
  ) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      _harness(
        AccountFlow(database: db, onLanguage: (_) {}, onDone: () {}),
        brightness: Brightness.light,
        locale: const Locale.fromSubtags(
          languageCode: 'zh',
          scriptCode: 'Hant',
        ),
        disableAnimations: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('使用本機帳號'));
    await tester.tap(find.text('使用本機帳號'));
    await tester.pumpAndSettle();
    // Skip is offered up front and does not block.
    expect(find.text('略過設定'), findsOneWidget);
    await tester.ensureVisible(find.text('自己設定'));
    await tester.tap(find.text('自己設定'));
    await tester.pumpAndSettle();
    expect(find.text('跳過這一題'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Andrew ');
    await tester.ensureVisible(find.text('繼續'));
    await tester.tap(find.text('繼續'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    // Draft answer is still there after going back.
    final field = tester.widget<TextField>(find.byType(TextField).first);
    expect(field.controller!.text, contains('Andrew'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('plan editor: back checkpoints draft, actions stack at 320', (
    tester,
  ) async {
    _phone(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final repo = WellnessRepository(db);
    await tester.pumpWidget(
      _harness(PlanEditor(repo: repo, day: DateTime.now())),
    );
    await tester.pump();
    expect(find.text('Nutrition plan'), findsOneWidget);
    // Primary sits above Skip at this width instead of squeezing both.
    expect(
      tester.getCenter(find.text('Next')).dy,
      lessThan(tester.getCenter(find.text('Skip & save draft')).dy),
    );
    await tester.enterText(find.byType(TextFormField).first, '70');
    await tester.ensureVisible(find.text('Next'));
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Timeline'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Goal'), findsOneWidget);
    expect(db.preference('nutrition_draft_v1'), contains('70'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('phase graph: range choices and week nav are 44dp+', (
    tester,
  ) async {
    _phone(tester);
    final today = DateTime.now();
    final plan = PhasePlan(
      goal: PhaseGoal.cut,
      start: DateTime(today.year, today.month, today.day - 7),
      weeks: 12,
      initialKg: 80,
      finalKg: 74,
    );
    await tester.pumpWidget(
      _harness(
        Scaffold(
          body: ListView(
            children: [
              PhaseGraph(
                plan: plan,
                logs: {today: 79.4},
                today: today,
                targets: (_) => const NutritionTargets(2200, 160, 220, 70),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    final choice = find.ancestor(
      of: find.text('4 weeks'),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(choice.first).height, greaterThanOrEqualTo(44));
    expect(find.byTooltip('Previous week'), findsOneWidget);
    expect(find.byTooltip('Next week'), findsOneWidget);
  });

  testWidgets('update tile is a comfortable row', (tester) async {
    _phone(tester);
    await tester.pumpWidget(
      _harness(Scaffold(body: ListView(children: [UpdateTile(AppUpdates())]))),
    );
    await tester.pump();
    expect(find.text('Check for updates'), findsOneWidget);
    expect(
      tester.getSize(find.byType(UpdateTile)).height,
      greaterThanOrEqualTo(56),
    );
    expect(tester.takeException(), isNull);
  });
}
