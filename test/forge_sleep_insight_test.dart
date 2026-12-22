import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/wellness/presentation/metrics_page.dart';
import 'package:forge/features/wellness/presentation/sleep_log_card.dart';
import 'package:forge/infrastructure/forge_database.dart';

void main() {
  test(
    'manual sleep add/edit/delete uses wake date and preserves other metrics',
    () {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      final sleep = SleepLogRepository(db), wellness = WellnessRepository(db);
      wellness.saveMetrics('2025-12-11', {'weight': 58.3, 'energy': 4});
      final first = sleep.saveSession(
        start: DateTime(2025, 12, 10, 23),
        end: DateTime(2025, 12, 11, 7),
      );
      expect(first.day, '2025-12-11');
      expect(wellness.metrics(first.day)['sleep'], 8);
      expect(wellness.metrics('2025-12-10')['sleep'], isNull);
      final edited = sleep.saveSession(
        original: first,
        start: DateTime(2025, 12, 10, 23),
        end: DateTime(2025, 12, 11, 6),
      );
      expect(wellness.metrics(first.day)['sleep'], 7);
      expect(sleep.read().sessions.single.hours, 7);
      sleep.deleteSession(edited);
      expect(sleep.read().sessions, isEmpty);
      expect(wellness.metrics(first.day)['sleep'], isNull);
      expect(wellness.metrics(first.day)['weight'], 58.3);
      expect(wellness.metrics(first.day)['energy'], 4);
    },
  );
  test('manual edits retain conflicting daily value, reject overlap, retain active timer', () {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final sleep = SleepLogRepository(db), wellness = WellnessRepository(db);
    wellness.saveMetrics('2025-12-11', {'sleep': 6.5});
    final session = sleep.saveSession(
      start: DateTime(2025, 12, 10, 23),
      end: DateTime(2025, 12, 11, 7),
    );
    expect(wellness.metrics(session.day)['sleep'], 6.5);
    expect(
      () => sleep.saveSession(
        start: DateTime(2025, 12, 11, 1),
        end: DateTime(2025, 12, 11, 3),
      ),
      throwsStateError,
    );
    final active = DateTime(2025, 12, 12, 23);
    sleep.start(active);
    sleep.deleteSession(session);
    expect(sleep.read().startedAt, active.toUtc());
    expect(wellness.metrics(session.day)['sleep'], 6.5);
  });
  for (final width in [320.0, 360.0, 390.0]) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('sleep insight width $width, text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final db = ForgeDatabase.open(':memory:');
        addTearDown(db.close);
        await tester.pumpWidget(
          MaterialApp(
            theme: ForgeTheme.make(Brightness.dark),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Scaffold(
              appBar: AppBar(title: const Text('Recovery')),
              body: MetricsPage(database: db, recovery: true),
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(SleepLogCard), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Weight'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  }
  testWidgets('owl toggles the timestamp-based timer', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SleepLogCard(
            database: db,
            onChanged: () {},
            onSelectDay: (_) {},
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('sleep-owl')));
    await tester.pump(const Duration(seconds: 1));
    expect(SleepLogRepository(db).read().startedAt, isNotNull);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('sleep-owl')));
    await tester.pump();
    expect(SleepLogRepository(db).read().startedAt, isNull);
    expect(SleepLogRepository(db).read().sessions, hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
