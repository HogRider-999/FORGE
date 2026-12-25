import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/skip_log.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late ForgeDatabase db;
  setUp(() => db = ForgeDatabase.open(':memory:'));

  test('skip persists per kind and day, undo removes only that entry', () {
    final log = SkipLog(db);
    expect(log.isSkipped(SkipKind.weight, '2026-12-25'), isFalse);
    log.skip(SkipKind.weight, '2026-12-25');
    log.skip(SkipKind.sleep, '2026-12-25');
    log.skip(SkipKind.weight, '2026-12-26');
    // Fresh instance reads the same preference.
    final reread = SkipLog(db);
    expect(reread.isSkipped(SkipKind.weight, '2026-12-25'), isTrue);
    expect(reread.isSkipped(SkipKind.nutrition, '2026-12-25'), isFalse);
    expect(reread.isSkipped(SkipKind.weight, '2026-12-24'), isFalse);
    reread.unskip(SkipKind.weight, '2026-12-25');
    expect(SkipLog(db).isSkipped(SkipKind.weight, '2026-12-25'), isFalse);
    expect(SkipLog(db).isSkipped(SkipKind.sleep, '2026-12-25'), isTrue);
    expect(SkipLog(db).isSkipped(SkipKind.weight, '2026-12-26'), isTrue);
  });

  test('corrupt preference reads as nothing skipped', () {
    db.setPreference(SkipLog.key, 'not json');
    expect(SkipLog(db).isSkipped(SkipKind.workout, '2026-12-25'), isFalse);
    db.setPreference(SkipLog.key, '{"weight":"oops","sleep":[1,"2026-12-25"]}');
    expect(SkipLog(db).isSkipped(SkipKind.sleep, '2026-12-25'), isTrue);
    expect(SkipLog(db).skippedDays(SkipKind.weight), isEmpty);
  });

  testWidgets('row: skip -> skipped + undo; logged hides everything', (
    tester,
  ) async {
    var rebuilds = 0;
    Widget host(bool logged) => MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, update) => SkipLogRow(
            db: db,
            kind: SkipKind.nutrition,
            day: '2026-12-25',
            logged: logged,
            onChanged: () => update(() => rebuilds++),
          ),
        ),
      ),
    );
    await tester.pumpWidget(host(false));
    expect(find.text('Skip'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(find.text('Skipped'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(SkipLog(db).isSkipped(SkipKind.nutrition, '2026-12-25'), isTrue);
    await tester.tap(find.text('Undo'));
    await tester.pump();
    expect(find.text('Skip'), findsOneWidget);
    expect(rebuilds, 2);
    // A real record wins: no skip affordance, even if previously skipped.
    SkipLog(db).skip(SkipKind.nutrition, '2026-12-25');
    await tester.pumpWidget(host(true));
    expect(find.text('Skip'), findsNothing);
    expect(find.text('Skipped'), findsNothing);
  });
}
