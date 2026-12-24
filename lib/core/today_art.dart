import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class RidgeArt extends CustomPainter {
  const RidgeArt();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / 250, size.height / 150);
    // Soft lime glow behind the main peak, so the ridge reads as light
    // over hills rather than plain contour lines.
    canvas.drawCircle(
      const Offset(150, 52),
      62,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                const Color(0xffaded48).withValues(alpha: .20),
                const Color(0xffaded48).withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(center: const Offset(150, 52), radius: 62),
            ),
    );
    canvas.drawCircle(
      const Offset(150, 52),
      3.2,
      Paint()..color = const Color(0xffd8ff8a).withValues(alpha: .9),
    );
    for (int j = 0; j < 30; j++) {
      final path = Path();
      for (int x = 0; x <= 252; x += 3) {
        final y =
            92.0 +
            j * 1.65 -
            45 * math.exp(-math.pow((x - 148 - j * 1.5) / 37, 2)) -
            24 * math.exp(-math.pow((x - 65 + j * 1.6) / 33, 2)) +
            9 * math.sin(x / 26 + j * .09);
        if (x == 0) {
          path.moveTo(0, y);
        } else {
          path.lineTo(x.toDouble(), y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..shader = LinearGradient(
            colors: [
              const Color(0x00aded48),
              const Color(0xffaded48).withValues(alpha: .66 - j * .019),
            ],
          ).createShader(const Rect.fromLTWH(0, 0, 185, 150)),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(RidgeArt oldDelegate) => false;
}

class MoonArt extends CustomPainter {
  const MoonArt({this.minute = 0});
  final int minute;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    const palettes = [
      [
        0xff201640,
        0xff6742a0,
        0xffbd91db,
        0xff8966b5,
        0xff63488b,
        0xff432e6a,
        0xff2a204d,
        0xff1a142f,
      ],
      [
        0xff594879,
        0xffcf8fa5,
        0xffffd69f,
        0xffb1768c,
        0xff865b74,
        0xff664466,
        0xff39264c,
        0xff1a142f,
      ],
      [
        0xff265780,
        0xff72b4d7,
        0xffd5eeec,
        0xff78a2b5,
        0xff547e9c,
        0xff3f547c,
        0xff293755,
        0xff1a142f,
      ],
      [
        0xff423867,
        0xffb15e81,
        0xffffae71,
        0xffb06b84,
        0xff764b78,
        0xff503661,
        0xff332449,
        0xff1a142f,
      ],
    ];
    const keys = [
      (0, 0),
      (270, 0),
      (360, 1),
      (480, 2),
      (960, 2),
      (1080, 3),
      (1200, 0),
      (1440, 0),
    ];
    final i = keys.indexWhere((k) => k.$1 > minute);
    final a = keys[i - 1], b = keys[i];
    final f = (minute - a.$1) / (b.$1 - a.$1);
    Color mix(int n) =>
        Color.lerp(Color(palettes[a.$2][n]), Color(palettes[b.$2][n]), f)!;
    final night = (a.$2 == 0 ? 1 - f : 0.0) + (b.$2 == 0 ? f : 0.0);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [mix(0), mix(1), mix(2), mix(6), mix(7)],
          stops: const [0, .27, .47, .7, 1],
        ).createShader(Offset.zero & size),
    );
    final random = math.Random(97);
    for (int j = 0; j < 100; j++) {
      canvas.drawCircle(
        Offset(random.nextDouble() * w, random.nextDouble() * h * .41),
        .22 + random.nextDouble() * .87,
        Paint()
          ..color = Colors.white.withValues(
            alpha: (.25 + random.nextDouble() * .6) * night,
          ),
      );
    }
    final center = Offset(
      w * (.5 + .18 * math.sin((minute - 720) * math.pi / 720)),
      h * .20,
    );
    final radius = math.min(h * .097, w * .125).toDouble();
    final orb = Color.lerp(
      const Color(0xffffe299),
      const Color(0xfffff4df),
      night,
    )!;
    canvas.drawCircle(
      center,
      radius * 2.4,
      Paint()
        ..shader = RadialGradient(
          colors: [orb.withValues(alpha: .7), orb.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius * 2.4)),
    );
    canvas.drawCircle(center, radius, Paint()..color = orb);
    final layers = [for (int k = 3; k < 8; k++) mix(k)];
    for (final (i, color) in layers.indexed) {
      final p = Path()..moveTo(0, h);
      for (int x = 0; x <= 800; x += 2) {
        final y =
            153.0 +
            i * 30 +
            64 * math.sin(x / 800 * math.pi) +
            23 * math.sin(x / 83 + i * 3) +
            10 * math.sin(x / 41 + i) +
            5 * math.cos(x / 18 + i) +
            random.nextDouble() * 3;
        p.lineTo(x * w / 800, y * h / 560);
      }
      p.lineTo(w, h);
      canvas.drawPath(p..close(), Paint()..color = color);
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00171125), Color(0xff171125)],
          stops: [.34, .73],
        ).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(MoonArt oldDelegate) => oldDelegate.minute != minute;
}

class CitrusArt extends CustomPainter {
  const CitrusArt(this.fraction);
  final double fraction;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 110, size.height / 90);
    void leaf(
      double x,
      double y,
      double angle,
      double scale,
      int shade,
      int light,
    ) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      canvas.scale(scale);
      final p = Path()
        ..moveTo(0, 0)
        ..cubicTo(14, -21, 39, -15, 59, -3)
        ..cubicTo(40, 5, 25, 24, 0, 0)
        ..close();
      canvas.drawPath(
        p,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(light), Color(shade)],
          ).createShader(p.getBounds()),
      );
      canvas.clipPath(p);
      final vein = Paint()
        ..color = const Color(0x52e8ffc0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .55;
      canvas.drawPath(
        Path()
          ..moveTo(0, 0)
          ..quadraticBezierTo(24, -5, 59, -3),
        vein,
      );
      for (double i = 7; i < 52; i += 8) {
        canvas.drawLine(Offset(i, -3), Offset(i + 10, -15), vein);
        canvas.drawLine(Offset(i, -3), Offset(i + 14, 14), vein);
      }
      canvas.restore();
    }

    leaf(49, 40, 3.7, 1.25, 0xff233915, 0xff8fa747);
    leaf(68, 39, -.75, 1.2, 0xff2c431e, 0xffb5ce68);
    leaf(47, 53, 2.9, 1.1, 0xff1c3a20, 0xff6e9638);
    leaf(73, 48, .48, 1, 0xff28411c, 0xff617f34);
    leaf(43, 60, 2.43, .83, 0xff364c1f, 0xffb1c95a);
    const center = Offset(59, 45);
    canvas.drawCircle(center, 38, Paint()..color = const Color(0xffde973b));
    canvas.drawCircle(center, 36.4, Paint()..color = const Color(0xff50412a));
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: 36.4),
      -math.pi / 2,
      math.pi * 2 * fraction,
      true,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xffffce61), Color(0xfff49325)],
        ).createShader(const Rect.fromLTWH(20, 9, 76, 76)),
    );
    for (int i = 0; i < 12; i++) {
      final a = math.pi * i / 6;
      canvas.drawLine(
        center,
        center + Offset.fromDirection(a, 35),
        Paint()
          ..color = const Color(0xaffff2bb)
          ..strokeWidth = 1.25,
      );
    }
    canvas.drawCircle(center, 25.5, Paint()..color = const Color(0xffffe1a1));
    canvas.drawCircle(center, 24, Paint()..color = const Color(0xff1e2514));
    canvas.restore();
  }

  @override
  bool shouldRepaint(CitrusArt oldDelegate) => oldDelegate.fraction != fraction;
}
