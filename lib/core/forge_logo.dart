import 'package:material_ui/material_ui.dart';

/// The FORGE "F" mark, traced as a vector polygon from Andrew's logo
/// image (lime F on black) so it can ship without a binary asset.
/// Shape is unchanged from the source: long top bar with a slanted
/// right end, shorter middle bar, sharp notch, pointed lower tail.
class ForgeLogo extends StatelessWidget {
  const ForgeLogo({super.key, required this.size, this.color = forgeLime});

  /// Logo lime sampled from the source image.
  static const forgeLime = Color(0xFFBBE95D);

  /// Width of the mark; height follows the source aspect ratio.
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size / forgeLogoAspect),
      painter: _ForgeLogoPainter(color),
    );
  }
}

/// Width / height of the traced mark (624 x 602 in the source image).
const forgeLogoAspect = 624 / 602;

/// Normalized polygon vertices (x, y in 0..1), traced from the source
/// image: top-left, top-right tip, top bar underside, notch tip,
/// middle bar, lower diagonal, bottom tail tip, left edge.
const forgeLogoPoints = <Offset>[
  Offset(.208, 0),
  Offset(1, 0),
  Offset(.813, .216),
  Offset(.272, .216),
  Offset(.138, .512),
  Offset(.290, .341),
  Offset(.789, .341),
  Offset(.644, .528),
  Offset(.316, .550),
  Offset(.202, .794),
  Offset(0, 1),
  Offset(0, .253),
];

/// The F polygon scaled into [size] (which should match
/// [forgeLogoAspect] to avoid distortion).
Path forgeLogoPath(Size size) {
  final path = Path();
  for (var i = 0; i < forgeLogoPoints.length; i++) {
    final p = forgeLogoPoints[i];
    final point = Offset(p.dx * size.width, p.dy * size.height);
    if (i == 0) {
      path.moveTo(point.dx, point.dy);
    } else {
      path.lineTo(point.dx, point.dy);
    }
  }
  return path..close();
}

class _ForgeLogoPainter extends CustomPainter {
  const _ForgeLogoPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(forgeLogoPath(size), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ForgeLogoPainter oldDelegate) =>
      oldDelegate.color != color;
}
