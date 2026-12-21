import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/equipment_icon.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Known equipment uses an image and unknown equipment falls back',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Row(
              children: [
                EquipmentIcon('Barbell'),
                EquipmentIcon('啞鈴'),
                EquipmentIcon('Unknown equipment'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    },
  );
}
