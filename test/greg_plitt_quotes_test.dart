import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/quotes/greg_plitt_quote_card.dart';
import 'package:forge/features/quotes/greg_plitt_quotes.dart';
import 'package:forge/features/quotes/quote_speaker.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

class _FakeSpeaker implements QuoteSpeaker {
  final spoken = <String>[];
  @override
  Future<void> speak(String text) async => spoken.add(text);
}

void main() {
  group('gregPlittQuoteFor', () {
    test('quotes are unique and attributed lines are short', () {
      expect(gregPlittQuotes.length, greaterThanOrEqualTo(15));
      expect(gregPlittQuotes.toSet().length, gregPlittQuotes.length);
      for (final q in gregPlittQuotes) {
        expect(q.length, lessThan(160), reason: q);
      }
    });

    test('same day same quote, next day and offset rotate', () {
      final day = DateTime(2026, 12, 28);
      expect(gregPlittQuoteFor(day), gregPlittQuoteFor(day));
      expect(
        gregPlittQuoteFor(day.add(const Duration(days: 1))),
        isNot(gregPlittQuoteFor(day)),
      );
      expect(
        gregPlittQuoteFor(day, offset: 1),
        gregPlittQuoteFor(day.add(const Duration(days: 1))),
      );
      expect(gregPlittQuoteFor(day, seed: 7), isNot(gregPlittQuoteFor(day)));
    });
  });

  group('GregPlittQuoteCard', () {
    Future<ForgeDatabase> pump(
      WidgetTester tester,
      _FakeSpeaker speaker, {
      Map<String, String> prefs = const {},
    }) async {
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      prefs.forEach(db.setPreference);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GregPlittQuoteCard(database: db, speaker: speaker),
          ),
        ),
      );
      await tester.pump();
      return db;
    }

    testWidgets('shows today quote, speaker reads it, refresh rotates', (
      tester,
    ) async {
      final speaker = _FakeSpeaker();
      await pump(tester, speaker);
      final today = gregPlittQuoteFor(DateTime.now());
      expect(find.text(today), findsOneWidget);
      expect(find.text('— Greg Plitt'), findsOneWidget);
      expect(speaker.spoken, isEmpty, reason: 'no auto-speak by default');

      await tester.tap(find.byKey(const ValueKey('greg_plitt_speak')));
      expect(speaker.spoken, [today]);

      await tester.tap(find.byKey(const ValueKey('greg_plitt_next')));
      await tester.pump();
      expect(find.text(today), findsNothing);
      expect(
        find.text(gregPlittQuoteFor(DateTime.now(), offset: 1)),
        findsOneWidget,
      );
    });

    testWidgets('hidden when the setting is off', (tester) async {
      final speaker = _FakeSpeaker();
      await pump(tester, speaker, prefs: {gregPlittQuotesKey: 'false'});
      expect(find.text('— Greg Plitt'), findsNothing);
      expect(speaker.spoken, isEmpty);
    });

    testWidgets('rest line shows seeded quote and reads it', (tester) async {
      final speaker = _FakeSpeaker();
      final db = ForgeDatabase.open(':memory:');
      addTearDown(db.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GregPlittQuoteLine(database: db, speaker: speaker),
          ),
        ),
      );
      final quote = gregPlittQuoteFor(DateTime.now(), seed: 7);
      expect(find.textContaining('Greg Plitt'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('greg_plitt_rest_speak')));
      expect(speaker.spoken, [quote]);
    });
  });
}
