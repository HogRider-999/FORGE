import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forge/features/training/presentation/equipment_icon.dart';
import 'package:forge/features/training/presentation/exercise_assets.dart';
import 'package:forge/infrastructure/forge_database.dart';
import 'package:material_ui/material_ui.dart';

/// Asset bundle that fails only for keys containing [failOn] (or every key
/// when [failOn] is empty), delegating the rest to the real bundle. Used to
/// prove a missing PNG degrades instead of crashing or going blank.
class _FailingBundle extends CachingAssetBundle {
  _FailingBundle(this.failOn);
  final String failOn;
  @override
  Future<ByteData> load(String key) {
    if (failOn.isEmpty || key.contains(failOn)) {
      throw FlutterError('missing asset: $key');
    }
    return rootBundle.load(key);
  }
}

void main() {
  test('all 583 catalog IDs resolve to a readable icon layer', () {
    final movements = ExerciseRepository.movements;
    expect(movements, hasLength(ExerciseRepository.catalogSize));
    expect(ExerciseRepository.catalogSize, 583);

    final counts = <ExerciseIconKind, int>{};
    final assetFiles = Directory('assets/exercise_icons')
        .listSync()
        .map((e) => e.uri.pathSegments.last)
        .toSet();
    for (final (id, _, _, _, _, equipment) in movements) {
      final resolved = resolveExerciseIcon(equipment, exerciseId: id);
      counts.update(resolved.kind, (n) => n + 1, ifAbsent: () => 1);
      expect(resolved.isReadable, isTrue, reason: '$id ($equipment)');
      for (final stem in [resolved.asset, resolved.fallbackAsset]) {
        if (stem != null) {
          expect(stem, isNotEmpty, reason: id);
          expect(assetFiles, contains('$stem.png'), reason: '$id -> $stem');
        }
      }
      if (resolved.kind == ExerciseIconKind.vector) {
        expect(resolved.vectorKey, isNotEmpty, reason: id);
      }
    }
    // Family PNG where mapped, equipment-generic next, vector for the
    // equipment with no generic PNG (Smith/grip/trap/Other).
    expect(counts[ExerciseIconKind.familyAsset], exerciseAssets.length);
    expect(counts[ExerciseIconKind.genericAsset], greaterThan(0));
    expect(counts[ExerciseIconKind.vector], greaterThan(0));
    expect(
      counts.values.fold<int>(0, (a, b) => a + b),
      ExerciseRepository.catalogSize,
    );
    // Every mapped ID is a real catalog ID (no stale/renamed history IDs).
    final ids = movements.map((m) => m.$1).toSet();
    expect(ids.containsAll(exerciseAssets.keys), isTrue);
  });

  test('unknown and custom equipment degrade to generic or vector', () {
    // Unknown/custom exercise ID with known equipment -> generic PNG.
    final custom = resolveExerciseIcon('Barbell', exerciseId: 'my-custom-1');
    expect(custom.kind, ExerciseIconKind.genericAsset);
    expect(custom.asset, 'generic_barbell');

    // Chinese equipment labels and spacing/case variants still match.
    expect(resolveExerciseIcon('啞鈴').asset, 'generic_dumbbell');
    expect(resolveExerciseIcon(' Resistance-Band ').asset, 'generic_band');
    expect(resolveExerciseIcon('固定器械').asset, 'generic_machine');

    // Equipment without a generic PNG -> specific vector glyph.
    for (final equipment in ['Smith machine', 'Grip trainer', 'Trap bar']) {
      final resolved = resolveExerciseIcon(equipment);
      expect(resolved.kind, ExerciseIconKind.vector, reason: equipment);
      expect(resolved.vectorKey, isNotEmpty, reason: equipment);
    }

    // Fully unknown equipment -> generic vector, never blank.
    final unknown = resolveExerciseIcon('Some unknown custom equipment');
    expect(unknown.kind, ExerciseIconKind.vector);
    expect(unknown.isReadable, isTrue);

    // Empty name is the "all equipment" filter glyph.
    expect(resolveExerciseIcon('').kind, ExerciseIconKind.vector);
    expect(resolveExerciseIcon('  ').isReadable, isTrue);
  });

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
      expect(find.byType(CustomPaint), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('fallback icons keep a readable semantics label', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              EquipmentIcon('Barbell'),
              EquipmentIcon('My custom gear'),
              EquipmentIcon(''),
              EquipmentIcon('Other', favorite: true),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Barbell'), findsOneWidget);
    expect(find.bySemanticsLabel('My custom gear'), findsOneWidget);
    // Empty equipment is the all-equipment filter, not an empty label.
    expect(find.bySemanticsLabel('All'), findsOneWidget);
    expect(find.bySemanticsLabel('Other'), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
  });

  testWidgets('missing family PNG falls back to equipment generic', (
    tester,
  ) async {
    final squatId = ExerciseRepository.movements.first.$1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DefaultAssetBundle(
            bundle: _FailingBundle('squat_barbell'),
            child: EquipmentIcon('Barbell', exerciseId: squatId),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    // The generic barbell PNG is shown instead of a blank/crash (the
    // failed family Image stays in the tree above its errorBuilder child).
    expect(find.byType(Image), findsNWidgets(2));
    final image = tester.widget<Image>(find.byType(Image).last);
    expect(
      ((image.image as ResizeImage).imageProvider as AssetImage).assetName,
      'assets/exercise_icons/generic_barbell.png',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing every PNG falls back to the vector glyph', (
    tester,
  ) async {
    final squatId = ExerciseRepository.movements.first.$1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DefaultAssetBundle(
            bundle: _FailingBundle(''),
            child: EquipmentIcon('Barbell', exerciseId: squatId),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CustomPaint), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
