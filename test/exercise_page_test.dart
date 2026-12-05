import 'package:flutter_test/flutter_test.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:forge/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('common library can be added without duplicates', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.scrollUntilVisible(
      find.widgetWithText(OutlinedButton, 'Exercises'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.widgetWithText(OutlinedButton, 'Exercises'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add common exercises'));
    await tester.pumpAndSettle();
    expect(ExerciseRepository(db).list().length, 8);
    await tester.enterText(find.byType(TextField), 'bench');
    await tester.pumpAndSettle();
    expect(find.text('Bench press'), findsOneWidget);
    expect(find.text('Squat'), findsNothing);
    await tester.enterText(find.byType(TextField), 'no match');
    await tester.pumpAndSettle();
    expect(find.text('No matching exercises.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add common exercises'));
    await tester.pumpAndSettle();
    expect(ExerciseRepository(db).list().length, 8);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('create, edit and archive an exercise', (tester) async {
    final db = ForgeDatabase.open(':memory:');
    await tester.pumpWidget(ForgeApp(database: db));
    await tester.scrollUntilVisible(
      find.widgetWithText(OutlinedButton, 'Exercises'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.widgetWithText(OutlinedButton, 'Exercises'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add exercise'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Squat');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Squat'), findsOneWidget);
    await tester.tap(find.text('Squat'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Front squat');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Front squat'), findsOneWidget);
    await tester.tap(find.byTooltip('Archive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive').last);
    await tester.pumpAndSettle();
    expect(find.text('No exercises yet.'), findsOneWidget);
    expect(
      ExerciseRepository(db).list(includeArchived: true).single.name,
      'Front squat',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
