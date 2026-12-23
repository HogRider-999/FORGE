import 'dart:io';

import 'package:flutter/services.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:forge/main.dart' show ForgeApp;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('Program periods include the start day and respect leap years', () {
    expect(LocalAccount.lastDay('2028-02-23', '1'), DateTime(2028, 2, 29));
    expect(LocalAccount.lastDay('2027-02-29', '4'), isNull);
    expect(LocalAccount.lastDay('', ''), isNull);
  });
  for (final code in LocalAccount.plans.keys) {
    test('Weekly program $code is usable, reusable and backup compatible', () {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      ExerciseRepository(db).ensureBuiltInExercises(traditionalChinese: true);
      final account = LocalAccount(db);
      final values = {
        ...LocalAccount.defaults,
        'plan': 'new:$code',
        'start': '2026-12-20',
      };
      account.complete(values, zh: true);
      account.complete(values, zh: false);
      expect(account.language, 'en');
      final programs = ProgramRepository(db);
      final program = programs.programs().single;
      expect(program.id, account.selected);
      expect(programs.slots(program.id), hasLength(7));
      final template = programs.templates(program.id).first;
      programs.startTemplate('session', template.id, DateTime.now());
      expect(WorkoutRepository(db).exercises('session'), isNotEmpty);
      const BackupValidator().validate(
        BackupExporter(db).export(createdAt: DateTime.now()),
      );
    });
  }
  test(
    'Reset requires confirmation and clears personal records in both files',
    () {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final db = ForgeDatabase.open('${dir.path}/account.db');
      addTearDown(db.close);
      final account = LocalAccount(db);
      final catalogPath = '${dir.path}/catalog.db';
      final food = sqlite3.open(catalogPath);
      addTearDown(food.close);
      food.execute("CREATE TABLE catalog(key TEXT PRIMARY KEY,payload TEXT)");
      food.execute(
        "INSERT INTO catalog VALUES('tw:1','shared'),('off:2','cached'),('local:3','saved')",
      );
      account.complete({'plan': 'new:upper', 'nickname': 'User'}, zh: false);
      SleepLogRepository(db).start(DateTime.now());
      WellnessRepository(db).saveMetrics('2026-12-19', {'weight': 61.0});
      WellnessRepository(db).saveFood(
        const FoodEntry(
          id: 'item',
          day: '2026-12-19',
          meal: 'Snack',
          name: 'Fruit',
          kcal: 80,
          protein: 1,
          carbs: 19,
          fat: 0,
        ),
      );
      WorkoutRepository(db).start('active', DateTime.now());
      void run(bool confirmed) => account.reset(
        confirmed: confirmed,
        catalogPath: catalogPath,
        zh: false,
      );
      expect(() => run(false), throwsStateError);
      expect(account.ready, isTrue);
      expect(food.select('SELECT * FROM catalog'), hasLength(3));
      run(true);
      expect(food.select('SELECT key FROM catalog').single['key'], 'tw:1');
      expect(account.ready, isFalse);
      expect(account.read()['nickname'], isEmpty);
      expect(WorkoutRepository(db).active(), isNull);
      expect(SleepLogRepository(db).read().startedAt, isNull);
      expect(WellnessRepository(db).history(), isEmpty);
      expect(WellnessRepository(db).foods('2026-12-19'), isEmpty);
      expect(ProgramRepository(db).programs(), isEmpty);
      expect(ExerciseRepository(db).list(), isNotEmpty);
    },
  );
  for (final provider in ['local', 'google', 'apple', 'email']) {
    testWidgets('$provider opens local setup and preserves existing workouts', (
      tester,
    ) async {
      final db = ForgeDatabase.open(':memory:');
      db.setPreference(LocalAccount.languageKey, 'en');
      WorkoutRepository(db).start('active', DateTime.now());
      await tester.pumpWidget(ForgeApp(database: db));
      await tester.pumpAndSettle();
      Future<void> tap(Finder find) async {
        await tester.ensureVisible(find);
        await tester.pumpAndSettle();
        await tester.tap(find);
        await tester.pumpAndSettle();
      }

      if (provider == 'local') {
        await tap(find.text('English'));
        expect(find.text('使用本機帳號'), findsOneWidget);
        expect(LocalAccount(db).language, 'zh');
      }
      await tap(find.byKey(ValueKey('login-$provider')));
      await tap(find.byKey(const ValueKey('skip-all')));
      expect(LocalAccount(db).ready, isTrue);
      expect(WorkoutRepository(db).active()?.id, 'active');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'Defaults, settings, locale switching and reset cancellation on a small screen',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = ForgeDatabase.open(':memory:');
      db.setPreference(LocalAccount.languageKey, 'en');
      await tester.pumpWidget(ForgeApp(database: db));
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        if (f.evaluate().isEmpty) {
          await tester.scrollUntilVisible(
            f,
            220,
            scrollable: find.byType(Scrollable).last,
          );
        }
        await tester.ensureVisible(f);
        await tester.pumpAndSettle();
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('login-local')));
      await tap(find.text('Preview defaults'));
      await tap(find.text('Go to Today'));
      expect(LocalAccount(db).read()['weeks'], '12');
      expect(find.text('Today'), findsOneWidget);
      await tap(find.text('More'));
      await tap(find.text('Settings'));
      await tap(find.text('English'));
      expect(find.text('設定'), findsWidgets);
      await tap(find.text('重設本機帳號'));
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '清除並重新開始'))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField).last, '重設');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '清除並重新開始'))
            .onPressed,
        isNotNull,
      );
      await tap(find.text('取消'));
      expect(LocalAccount(db).ready, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('Individual skips stay blank and reset returns to sign-in', (
    tester,
  ) async {
    final db = ForgeDatabase.open(':memory:');
    db.setPreference(LocalAccount.languageKey, 'en');
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      dir.deleteSync(recursive: true);
    });
    messenger.setMockMethodCallHandler(channel, (call) async => dir.path);
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.pumpAndSettle();
    Future<void> tap(Finder f) async {
      if (f.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          f,
          180,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.byKey(const ValueKey('login-email')));
    await tap(find.byKey(const ValueKey('customize')));
    await tap(find.text('Skip this question'));
    await tap(find.text('Use default'));
    await tap(find.text('Continue'));
    await tap(find.text('Skip this question'));
    await tap(find.text('Bulk'));
    await tap(find.text('Continue'));
    await tap(find.text('Free training'));
    await tap(find.text('Continue'));
    await tap(find.text('Use default'));
    await tap(find.text('Continue'));
    await tap(find.text('8 weeks'));
    await tap(find.text('Continue'));
    await tap(find.text('Go to Today'));
    expect(LocalAccount(db).read(), containsPair('wake', '07:00'));
    expect(LocalAccount(db).read(), containsPair('bed', ''));
    expect(LocalAccount(db).read(), containsPair('goal', 'bulk'));
    expect(LocalAccount(db).read(), containsPair('weeks', '8'));
    await tap(find.text('More'));
    await tap(find.text('Settings'));
    await tap(find.text('Reset local account'));
    await tester.enterText(find.byType(TextField).last, 'RESET');
    await tester.pumpAndSettle();
    await tap(find.text('Erase and restart'));
    for (int i = 0; i < 100 && LocalAccount(db).ready; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
    }
    expect(
      dir
          .listSync(recursive: true)
          .whereType<File>()
          .any((f) => f.path.endsWith('backup.zip')),
      isTrue,
    );
    expect(find.byKey(const ValueKey('login-local')), findsOneWidget);
    expect(LocalAccount(db).ready, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
