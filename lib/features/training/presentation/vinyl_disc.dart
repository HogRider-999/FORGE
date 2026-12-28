import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/forge_logo.dart';
import '../application/now_playing.dart';

/// A little vinyl record for the rest-timer pill. The album art sits
/// in the middle of black grooves and the whole disc turns slowly
/// while [spinning]; it eases to a stop (keeping its angle) when the
/// music or the rest timer pauses. Reduce-animation keeps it still.
class VinylDisc extends StatefulWidget {
  const VinylDisc({
    super.key,
    required this.state,
    required this.spinning,
    required this.onTap,
    required this.onLongPress,
    required this.semanticLabel,
    this.size = 38,
  });

  final NowPlayingState state;
  final bool spinning;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final String semanticLabel;
  final double size;

  @override
  State<VinylDisc> createState() => _VinylDiscState();
}

class _VinylDiscState extends State<VinylDisc>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  );

  bool get _shouldSpin =>
      widget.spinning && !MediaQuery.disableAnimationsOf(context);

  void _sync() {
    if (_shouldSpin) {
      if (!_turn.isAnimating) _turn.repeat();
    } else if (_turn.isAnimating) {
      _turn.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(VinylDisc oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final size = widget.size;
    final art = widget.state.artwork;
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        key: const ValueKey('vinyl_disc'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        child: SizedBox(
          width: math.max(size, 44),
          height: math.max(size, 44),
          child: Center(
            child: RotationTransition(
              turns: _turn,
              child: SizedBox(
                width: size,
                height: size,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: Size.square(size),
                      painter: _VinylPainter(
                        groove: colors.onSurface.withValues(alpha: .18),
                      ),
                    ),
                    // Album art as the record label; without art (or
                    // without access) Andrew's lime F logo on black,
                    // as in the source image.
                    Container(
                      width: size * .62,
                      height: size * .62,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: art == null
                            ? const Color(0xFF050505)
                            : colors.primary,
                        border: art == null
                            ? Border.all(
                                color: ForgeLogo.forgeLime.withValues(
                                  alpha: .4,
                                ),
                                width: 1,
                              )
                            : null,
                        image: art == null
                            ? null
                            : DecorationImage(
                                image: MemoryImage(art),
                                fit: BoxFit.cover,
                              ),
                      ),
                      child: art == null
                          ? Center(child: ForgeLogo(size: size * .4))
                          : null,
                    ),
                    // Spindle hole.
                    Container(
                      width: size * .16,
                      height: size * .16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.surface,
                        border: Border.all(
                          color: Colors.black.withValues(alpha: .55),
                          width: 1,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VinylPainter extends CustomPainter {
  const _VinylPainter({required this.groove});
  final Color groove;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF141414));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = groove;
    for (final fraction in const [.94, .84, .74]) {
      canvas.drawCircle(center, radius * fraction, ring);
    }
    // One brighter arc so the turning is visible even without art.
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius * .89),
      -.6,
      .9,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: .35),
    );
  }

  @override
  bool shouldRepaint(_VinylPainter oldDelegate) => oldDelegate.groove != groove;
}
