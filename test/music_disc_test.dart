import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/core/forge_logo.dart';
import 'package:forge/features/training/application/now_playing.dart';
import 'package:forge/features/training/application/workout_controller.dart';
import 'package:forge/features/training/presentation/vinyl_disc.dart';
import 'package:forge/features/training/presentation/workout_page.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  group('NowPlayingState.parse', () {
    test('reads track, playback and artwork; junk becomes empty', () {
      final art = Uint8List.fromList([1, 2, 3]);
      final state = NowPlayingState.parse({
        'accessGranted': true,
        'title': 'Song',
        'artist': 'Singer',
        'playing': true,
        'artwork': art,
      });
      expect(state.accessGranted, isTrue);
      expect(state.label, 'Song · Singer');
      expect(state.playing, isTrue);
      expect(state.artwork, art);

      expect(NowPlayingState.parse(null).hasTrack, isFalse);
      expect(NowPlayingState.parse('nope').accessGranted, isFalse);
      expect(
        NowPlayingState.parse({'title': '  ', 'artwork': Uint8List(0)}).title,
        isNull,
      );
    });
  });

  group('NowPlayingService channels', () {
    final calls = <String>[];
    setUp(() {
      calls.clear();
      messenger.setMockMethodCallHandler(const MethodChannel('forge/media'), (
        call,
      ) async {
        calls.add(call.method);
        if (call.method == 'state') {
          return {
            'accessGranted': true,
            'title': 'Song',
            'artist': 'Singer',
            'playing': true,
          };
        }
        return null;
      });
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(
        const MethodChannel('forge/media'),
        null,
      );
    });

    test('state, toggle, next and settings go over the channel', () async {
      final service = NowPlayingService(supported: true);
      expect((await service.current()).label, 'Song · Singer');
      await service.toggle();
      await service.next();
      await service.openAccessSettings();
      expect(calls, ['state', 'toggle', 'next', 'openAccessSettings']);
    });

    test('unsupported platforms are a quiet no-op', () async {
      final service = NowPlayingService(supported: false);
      expect((await service.current()).hasTrack, isFalse);
      await service.toggle();
      await service.next();
      await service.openAccessSettings();
      expect(calls, isEmpty);
      expect(await service.watch().isEmpty, isTrue);
    });

    test('watch parses pushed states', () async {
      messenger.setMockStreamHandler(
        const EventChannel('forge/media/events'),
        MockStreamHandler.inline(
          onListen: (arguments, sink) {
            sink.success({
              'accessGranted': true,
              'title': 'Next Song',
              'playing': false,
            });
          },
        ),
      );
      addTearDown(
        () => messenger.setMockStreamHandler(
          const EventChannel('forge/media/events'),
          null,
        ),
      );
      final first = await NowPlayingService(supported: true).watch().first;
      expect(first.title, 'Next Song');
      expect(first.playing, isFalse);
    });
  });

  group('VinylDisc', () {
    Widget harness({required bool spinning, bool disableAnimations = false}) {
      return MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: disableAnimations),
          child: Scaffold(
            body: Center(
              child: VinylDisc(
                state: const NowPlayingState(
                  accessGranted: true,
                  title: 'Song',
                  playing: true,
                ),
                spinning: spinning,
                onTap: () {},
                onLongPress: () {},
                semanticLabel: 'disc',
              ),
            ),
          ),
        ),
      );
    }

    double turns(WidgetTester tester) => tester
        .widget<RotationTransition>(
          find.descendant(
            of: find.byType(VinylDisc),
            matching: find.byType(RotationTransition),
          ),
        )
        .turns
        .value;

    testWidgets('turns while spinning, still when paused', (tester) async {
      await tester.pumpWidget(harness(spinning: true));
      final start = turns(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(turns(tester), greaterThan(start));

      await tester.pumpWidget(harness(spinning: false));
      final stopped = turns(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(turns(tester), stopped);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('without artwork the label is the FORGE F logo', (
      tester,
    ) async {
      await tester.pumpWidget(harness(spinning: false));
      expect(find.byType(ForgeLogo), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(VinylDisc),
          matching: find.byIcon(Icons.music_note),
        ),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });

    test('traced F keeps the source shape and aspect', () {
      final bounds = forgeLogoPath(const Size(624, 602)).getBounds();
      expect(bounds.width, closeTo(624, .1));
      expect(bounds.height, closeTo(602, .1));
      // Top bar tip, notch tip and bottom tail are the extremes.
      expect(forgeLogoPoints, contains(const Offset(1, 0)));
      expect(forgeLogoPoints, contains(const Offset(0, 1)));
      expect(forgeLogoAspect, closeTo(624 / 602, .001));
    });

    testWidgets('reduce animation keeps the disc still', (tester) async {
      await tester.pumpWidget(harness(spinning: true, disableAnimations: true));
      final start = turns(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(turns(tester), start);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('rest pill music disc', () {
    Future<ForgeDatabase> pumpWorkout(
      WidgetTester tester, {
      required Map<String, Object?> state,
      required List<String> calls,
    }) async {
      messenger.setMockMethodCallHandler(const MethodChannel('forge/media'), (
        call,
      ) async {
        calls.add(call.method);
        return call.method == 'state' ? state : null;
      });
      messenger.setMockStreamHandler(
        const EventChannel('forge/media/events'),
        MockStreamHandler.inline(onListen: (arguments, sink) {}),
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(
          const MethodChannel('forge/media'),
          null,
        );
        messenger.setMockStreamHandler(
          const EventChannel('forge/media/events'),
          null,
        );
      });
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
          home: Scaffold(
            body: WorkoutPage(
              database: db,
              nowPlaying: NowPlayingService(supported: true),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      return db;
    }

    testWidgets('granted: disc shows, tap toggles, hold skips', (tester) async {
      final calls = <String>[];
      await pumpWorkout(
        tester,
        state: {
          'accessGranted': true,
          'title': 'Song',
          'artist': 'Singer',
          'playing': true,
        },
        calls: calls,
      );
      expect(find.byKey(const ValueKey('vinyl_disc')), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('rest_pill'))).height,
        lessThan(64),
      );

      await tester.tap(find.byKey(const ValueKey('vinyl_disc')));
      await tester.pump();
      await tester.longPress(find.byKey(const ValueKey('vinyl_disc')));
      await tester.pump();
      expect(calls, containsAllInOrder(['toggle', 'next']));

      await tester.tap(find.byKey(const ValueKey('rest_expand')));
      await tester.pumpAndSettle();
      expect(find.text('Song · Singer'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('not granted: prompt offers notification access', (
      tester,
    ) async {
      final calls = <String>[];
      await pumpWorkout(
        tester,
        state: {'accessGranted': false, 'playing': false},
        calls: calls,
      );
      expect(find.byKey(const ValueKey('vinyl_disc')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('rest_expand')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('music_access')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('music_access')));
      await tester.pump();
      expect(calls, contains('openAccessSettings'));
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('disc can be turned off in preferences', (tester) async {
      final calls = <String>[];
      final db = await pumpWorkout(
        tester,
        state: {'accessGranted': true, 'title': 'Song', 'playing': true},
        calls: calls,
      );
      expect(find.byKey(const ValueKey('vinyl_disc')), findsOneWidget);
      db.setPreference('music_disc', 'false');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkoutPage(
              database: db,
              nowPlaying: NowPlayingService(supported: true),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('vinyl_disc')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
