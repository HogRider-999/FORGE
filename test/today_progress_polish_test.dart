import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/theme.dart';
import 'package:forge/features/training/presentation/progress_page.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

const _zh = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');

Widget _harness(Widget child, {Locale locale = const Locale('en')}) =>
    MaterialApp(
      theme: ForgeTheme.make(Brightness.light),
      darkTheme: ForgeTheme.make(Brightness.dark),
      themeMode: ThemeMode.dark,
      locale: locale,
      supportedLocales: const [Locale('en'), _zh],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, widget) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(1.6)),
        child: widget!,
      ),
      home: Scaffold(body: child),
    );

void _small(WidgetTester tester, {double height = 1400}) {
  tester.view.physicalSize = Size(320, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void _session(
  ForgeDatabase db,
  String id,
  String exerciseId,
  String name,
  DateTime start,
  double kg, {
  int minutes = 45,
}) {
  ExerciseRepository(db).save(
    Exercise(
      id: exerciseId,
      name: name,
      measurement: ExerciseMeasurement.loadReps,
      equipment: 'Barbell',
      archived: false,
      muscle: 'Chest',
    ),
  );
  final workouts = WorkoutRepository(db);
  workouts.start(id, start);
  workouts.addExercise(id, 'se_$id', exerciseId);
  workouts.addSet(
    'se_$id',
    WorkoutSet(id: 's_$id', loadKg: kg, repetitions: 5, completed: true),
  );
  workouts.finish(id, start.add(Duration(minutes: minutes)));
}

ForgeDatabase _prDb() {
  final db = ForgeDatabase.open(':memory:');
  final now = DateTime.now();
  _session(
    db,
    'w1',
    'ex-deadlift',
    'Deadlift',
    now.subtract(const Duration(days: 20)),
    140,
  );
  _session(
    db,
    'w2',
    'ex-squat',
    'Squat',
    now.subtract(const Duration(days: 2)),
    110,
  );
  _session(
    db,
    'w3',
    'ex-bench',
    'Bench press',
    now.subtract(const Duration(days: 5)),
    85,
  );
  _session(
    db,
    'w4',
    'ex-row',
    'Barbell row',
    now.subtract(const Duration(days: 10)),
    70,
  );
  _session(
    db,
    'w5',
    'ex-curl',
    'Curl',
    now.subtract(const Duration(days: 8)),
    20,
  );
  return db;
}

double _dy(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text).first).dy;

void main() {
  testWidgets('PRs: search, newest/name sort, honest no-match, clear', (
    tester,
  ) async {
    _small(tester);
    final db = _prDb();
    addTearDown(db.close);
    await tester.pumpWidget(_harness(ProgressPage(database: db)));
    await tester.pump();
    await tester.tap(find.text('PRs'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    // Default stays heaviest with the Top PR hero.
    expect(find.text('Top PR'), findsOneWidget);
    expect(_dy(tester, 'Deadlift'), lessThan(_dy(tester, 'Squat')));

    // Newest record first; hero and ranks drop away.
    await tester.tap(find.text('Newest'));
    await tester.pump();
    expect(find.text('Top PR'), findsNothing);
    expect(_dy(tester, 'Squat'), lessThan(_dy(tester, 'Bench press')));
    expect(_dy(tester, 'Bench press'), lessThan(_dy(tester, 'Deadlift')));

    // Name order for lookup.
    await tester.tap(find.text('Name'));
    await tester.pump();
    expect(_dy(tester, 'Barbell row'), lessThan(_dy(tester, 'Bench press')));
    expect(_dy(tester, 'Bench press'), lessThan(_dy(tester, 'Curl')));

    // Search narrows to the match only.
    await tester.enterText(find.byType(TextField), 'squ');
    await tester.pump();
    expect(find.text('Squat'), findsOneWidget);
    expect(find.text('Deadlift'), findsNothing);
    expect(tester.takeException(), isNull);

    // No match says so instead of showing an empty list.
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.text('No exercise matches “zzz”.'), findsOneWidget);

    // Clear restores the full list.
    await tester.tap(find.byTooltip('Clear'));
    await tester.pump();
    expect(find.text('Deadlift'), findsOneWidget);
    expect(find.textContaining('No exercise matches'), findsNothing);

    // Same controls, plain Traditional Chinese.
    await tester.pumpWidget(_harness(ProgressPage(database: db), locale: _zh));
    await tester.pump();
    expect(find.text('搜尋動作'), findsOneWidget);
    expect(find.text('最新'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PRs: no search controls while the list is short', (
    tester,
  ) async {
    _small(tester);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    _session(
      db,
      'w1',
      'ex-squat',
      'Squat',
      DateTime.now().subtract(const Duration(days: 1)),
      100,
    );
    await tester.pumpWidget(_harness(ProgressPage(database: db)));
    await tester.pump();
    await tester.tap(find.text('PRs'));
    await tester.pump();
    expect(find.text('Top PR'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Newest'), findsNothing);
  });

  testWidgets('History: month headers with count and minutes, '
      'gone when one day is selected', (tester) async {
    _small(tester, height: 1600);
    final db = ForgeDatabase.open(':memory:');
    addTearDown(db.close);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day, 7);
    _session(db, 'w1', 'ex-squat', 'Squat', today, 100, minutes: 45);
    _session(
      db,
      'w2',
      'ex-bench',
      'Bench press',
      DateTime(now.year, now.month, 1, 7),
      80,
      minutes: 30,
    );
    _session(
      db,
      'w3',
      'ex-row',
      'Barbell row',
      DateTime(now.year, now.month - 1, 15, 7),
      70,
      minutes: 60,
    );
    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    // This year's headers carry no year; last month only does when
    // it falls in the previous year.
    final thisMonth = months[now.month - 1];
    final prev = DateTime(now.year, now.month - 1);
    final lastMonth = prev.year == now.year
        ? months[prev.month - 1]
        : '${months[prev.month - 1]} ${prev.year}';

    await tester.pumpWidget(_harness(WorkoutHistoryPage(database: db)));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text(thisMonth), findsOneWidget);
    expect(find.text('2 workouts · 75 min'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(lastMonth),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('1 workout · 60 min'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Selecting today in the week strip filters to that day and the
    // month headers go away.
    await tester.drag(find.byType(ListView), const Offset(0, 1200));
    await tester.pump();
    await tester.tap(find.text('${now.day}').first);
    await tester.pump();
    expect(find.text(thisMonth), findsNothing);
    expect(find.text(lastMonth), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
