import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';
import 'exercise_assets.dart';

import 'package:material_ui/material_ui.dart';

/// Which layer of the icon fallback chain an exercise resolves to.
///
/// 1. [familyAsset]: movement-family PNG mapped from the catalog ID.
/// 2. [genericAsset]: equipment-generic PNG (barbell, dumbbell, ...).
/// 3. [vector]: drawn category glyph — Smith machine, grip trainer, trap
///    bar, "Other", and any unknown/custom equipment land here, so a custom
///    movement never renders blank.
enum ExerciseIconKind { familyAsset, genericAsset, vector }

/// The resolved icon strategy for one exercise/equipment pair. [asset] is
/// the primary PNG stem under `assets/exercise_icons/`; [fallbackAsset] is
/// the equipment-generic stem tried if the family PNG fails to load, before
/// giving up to the [vectorKey] glyph.
class ExerciseIconResolution {
  const ExerciseIconResolution({
    required this.kind,
    required this.vectorKey,
    this.asset,
    this.fallbackAsset,
  });
  final ExerciseIconKind kind;
  final String? asset;
  final String? fallbackAsset;
  final String vectorKey;

  /// True when some layer will draw something readable.
  bool get isReadable =>
      (asset?.isNotEmpty ?? false) || kind == ExerciseIconKind.vector;
}

String _iconKey(String name) =>
    name.trim().toLowerCase().replaceAll(RegExp(r'[ _-]'), '');

String? _genericAsset(String key) => switch (key) {
  'barbell' || '槓鈴' => 'generic_barbell',
  'dumbbell' || '啞鈴' => 'generic_dumbbell',
  'cable' || '滑輪' || '繩索' => 'generic_cable',
  'kettlebell' || '壺鈴' => 'generic_kettlebell',
  'machine' || '固定器械' || '器械' => 'generic_machine',
  'resistanceband' || 'band' || '彈力帶' => 'generic_band',
  'bodyweight' || '徒手' || '自重' => 'generic_bodyweight',
  _ => null,
};

/// Resolve [name] (equipment label, English or Traditional Chinese) plus an
/// optional catalog [exerciseId] to a non-empty icon strategy. Unknown IDs
/// and unknown equipment degrade one layer at a time instead of failing.
ExerciseIconResolution resolveExerciseIcon(String name, {String? exerciseId}) {
  final key = _iconKey(name);
  final generic = _genericAsset(key);
  final family = exerciseAssets[exerciseId?.trim().toLowerCase()];
  if (family != null) {
    return ExerciseIconResolution(
      kind: ExerciseIconKind.familyAsset,
      asset: family,
      fallbackAsset: generic,
      vectorKey: key,
    );
  }
  if (generic != null) {
    return ExerciseIconResolution(
      kind: ExerciseIconKind.genericAsset,
      asset: generic,
      vectorKey: key,
    );
  }
  return ExerciseIconResolution(kind: ExerciseIconKind.vector, vectorKey: key);
}

class ExerciseIcon extends StatelessWidget {
  const ExerciseIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.favorite = false,
    this.exerciseId,
  });
  final String name;
  final double size;
  final bool favorite;
  final String? exerciseId;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = IconTheme.of(context).color ?? colors.onSurfaceVariant;
    final resolved = resolveExerciseIcon(name, exerciseId: exerciseId);

    Widget vector() => switch (resolved.vectorKey) {
      '' || 'all' || '全部' => Icon(Icons.grid_view_rounded, size: size),
      'bodyweight' || '徒手' || '自重' => Icon(Icons.accessibility_new, size: size),
      'other' || '其他' => Icon(Icons.category_outlined, size: size),
      _ => CustomPaint(painter: _Gear(resolved.vectorKey, color)),
    };
    // Icons ship at 256px but render at 18–40 logical px; decode near the
    // display size so long exercise lists don't hold full-size bitmaps.
    final cachePx = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
    Widget png(String stem, Widget Function() onError) => Image.asset(
      'assets/exercise_icons/$stem.png',
      width: size,
      height: size,
      cacheWidth: cachePx,
      cacheHeight: cachePx,
      fit: BoxFit.contain,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      excludeFromSemantics: true,
      // A missing/corrupt PNG degrades to the next layer, never a blank
      // box or a crash: family -> equipment generic -> vector glyph.
      errorBuilder: (_, _, _) => onError(),
    );
    final fallback = resolved.fallbackAsset;
    final glyph = switch (resolved.asset) {
      null => vector(),
      final stem when fallback != null => png(
        stem,
        () => png(fallback, vector),
      ),
      final stem => png(stem, vector),
    };

    // The label must stay readable even for the empty "all equipment"
    // filter and for custom equipment names typed by the user.
    final trimmed = name.trim();
    return Semantics(
      container: true,
      label: trimmed.isEmpty
          ? gearLabel(context, 'All')
          : gearLabel(context, trimmed),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          SizedBox.square(dimension: size, child: glyph),
          if (favorite)
            Positioned(
              right: -6,
              top: -6,
              child: ExcludeSemantics(
                child: Icon(Icons.star, size: 14, color: colors.primary),
              ),
            ),
        ],
      ),
    );
  }
}

class _Gear extends CustomPainter {
  const _Gear(this.kind, this.color);
  final String kind;
  final Color color;
  @override
  void paint(Canvas c, Size size) {
    c.save();
    c.scale(size.width / 24, size.height / 24);
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    void line(double a, double b, double x, double y) =>
        c.drawLine(Offset(a, b), Offset(x, y), p);
    void box(double a, double b, double x, double y) => c.drawRRect(
      RRect.fromLTRBAndCorners(
        a,
        b,
        x,
        y,
        topLeft: const Radius.circular(1),
        topRight: const Radius.circular(1),
        bottomLeft: const Radius.circular(1),
        bottomRight: const Radius.circular(1),
      ),
      p,
    );
    void ring(double x, double y, double r) => c.drawCircle(Offset(x, y), r, p);
    switch (kind) {
      case 'barbell' || '槓鈴':
        line(1, 12, 23, 12);
        for (final x in [3.0, 21.0]) {
          line(x, 9, x, 15);
        }
        for (final x in [6.0, 18.0]) {
          line(x, 5, x, 19);
        }
      case 'dumbbell' || '啞鈴':
        c.translate(12, 12);
        c.rotate(-0.7854);
        c.translate(-12, -12);
        box(3, 6, 7, 18);
        box(17, 6, 21, 18);
        line(7, 12, 17, 12);
        line(1, 10, 1, 14);
        line(23, 10, 23, 14);
      case 'cable' || '滑輪' || '繩索':
        ring(8, 6, 3);
        line(5, 6, 5, 13);
        box(2, 13, 8, 21);
        line(10, 4, 19, 12);
        line(19, 12, 15, 19);
        line(15, 19, 22, 17);
        line(22, 17, 19, 12);
      case 'griptrainer' || 'gripper' || '握力器':
        ring(12, 6, 3);
        line(10, 8, 4, 21);
        line(14, 8, 20, 21);
        p.strokeWidth = 4;
        line(7, 15, 4, 21);
        line(17, 15, 20, 21);
      case 'kettlebell' || '壺鈴':
        c.drawPath(
          Path()
            ..moveTo(8, 10)
            ..cubicTo(1, 0, 23, 0, 16, 10),
          p,
        );
        c.drawOval(const Rect.fromLTRB(4, 9, 20, 22), p);
        line(10, 15, 14, 15);
      case 'machine' || '固定器械' || '器械':
        line(2, 21, 22, 21);
        box(3, 3, 7, 21);
        line(7, 4, 17, 4);
        line(17, 4, 21, 10);
        line(17, 10, 21, 10);
        line(10, 9, 12, 16);
        line(12, 16, 19, 16);
        line(15, 16, 15, 21);
      case 'resistanceband' || 'band' || '彈力帶':
        for (final w in [5.0, 2.0]) {
          c.save();
          c.translate(12, 12);
          c.rotate(.68);
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTRB(-w, -w - 6, w, w + 6),
              Radius.circular(w),
            ),
            p,
          );
          c.restore();
        }
      case 'smithmachine' || '史密斯' || '史密斯機':
        box(5, 3, 19, 21);
        line(2, 11, 22, 11);
        line(8, 8, 8, 14);
        line(16, 8, 16, 14);
        line(2, 21, 22, 21);
      case 'trapbar' || '六角槓':
        c.drawPath(
          Path()
            ..moveTo(4, 12)
            ..lineTo(8, 5)
            ..lineTo(16, 5)
            ..lineTo(20, 12)
            ..lineTo(16, 19)
            ..lineTo(8, 19)
            ..close(),
          p,
        );
        line(1, 12, 4, 12);
        line(20, 12, 23, 12);
        line(9, 10, 9, 14);
        line(15, 10, 15, 14);
      default:
        ring(12, 12, 9);
        ring(12, 12, 3);
        line(12, 6, 12, 7);
        line(12, 17, 12, 18);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_Gear old) => kind != old.kind || color != old.color;
}

typedef EquipmentIcon = ExerciseIcon;
String movementLabel(BuildContext c, String id, String value) {
  final pair = ExerciseRepository.namesFor(id);
  if (pair == null || value != pair.$1 && value != pair.$2) {
    return value;
  }
  return tr(c, pair.$1, pair.$2);
}

String gearLabel(BuildContext c, String value) => tr(
  c,
  value,
  const {
        'All': '全部',
        'Quadriceps': '股四頭肌',
        'Chest': '胸部',
        'Posterior chain': '後側肌群',
        'Shoulders': '肩部',
        'Back': '背部',
        'Core': '核心',
        'Biceps': '肱二頭肌',
        'Triceps': '肱三頭肌',
        'Hamstrings': '腿後肌',
        'Glutes': '臀部',
        'Calves': '小腿',
        'Forearms': '前臂',
        'Traps': '斜方肌',
        'Adductors': '內收肌',
        'Tibialis': '脛前肌',
        'Full body': '全身',
        'Cardio': '有氧',
        'Mobility': '活動度',
        'Barbell': '槓鈴',
        'Bodyweight': '徒手',
        'Dumbbell': '啞鈴',
        'Cable': '滑輪',
        'Machine': '固定器械',
        'Smith machine': '史密斯機',
        'Grip trainer': '握力器',
        'Other': '其他',
        'Trap bar': '六角槓',
        'Kettlebell': '壺鈴',
        'Resistance band': '彈力帶',
      }[value] ??
      value,
);

class SeedLabels {
  SeedLabels(this.context, ForgeDatabase db)
    : codes = {
        for (final code in LocalAccount.plans.keys)
          if (db.preference('rhythm_seed_$code') case final String id) id: code,
      };
  final BuildContext context;
  final Map<String, String> codes;
  String program(TrainingProgram p) {
    final preset = LocalAccount.plans[codes[p.id]];
    if (preset == null || p.name != preset.$1 && p.name != preset.$2) {
      return p.name;
    }
    return tr(context, preset.$1, preset.$2);
  }

  String day(WorkoutTemplate d) {
    final preset = LocalAccount.plans[codes[d.programId]];
    if (preset != null) {
      for (final row in preset.$3) {
        if (d.name == row.$2 || d.name == row.$3) {
          return tr(context, row.$2, row.$3);
        }
      }
    }
    return d.name;
  }
}
