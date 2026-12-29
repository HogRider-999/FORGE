import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/forge_components.dart';
import '../../../infrastructure/forge_database.dart';

/// How the three macros are drawn wherever they are summarised
/// (Today nutrition card, Nutrition page). One shared preference, so
/// both surfaces always agree.
enum NutritionDisplay { bars, donut }

/// Preference key holding 'bars' (default) or 'donut'.
const nutritionDisplayPreferenceKey = 'nutrition_display';

NutritionDisplay nutritionDisplayOf(ForgeDatabase db) =>
    db.preference(nutritionDisplayPreferenceKey) == 'donut'
    ? NutritionDisplay.donut
    : NutritionDisplay.bars;

void setNutritionDisplay(ForgeDatabase db, NutritionDisplay display) =>
    db.setPreference(nutritionDisplayPreferenceKey, display.name);

/// Macro accent colors (0 protein / 1 carbs / 2 fat), brightness-aware:
/// the pale dark-theme tints wash out on a light surface, so light
/// theme uses deep versions of the same hues. One palette everywhere,
/// so a macro keeps its color on every surface.
Color macroDisplayColor(BuildContext context, int index) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch ((index, dark)) {
    (0, true) => const Color(0xffb2ee61),
    (0, false) => const Color(0xff4d7c0f),
    (1, true) => const Color(0xffe1b56b),
    (1, false) => const Color(0xffb45309),
    (_, true) => const Color(0xffa8baf9),
    (_, false) => const Color(0xff4053c9),
  };
}

String _n(num v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// Shared protein/carbs/fat summary.
///
/// [total] is what was eaten, [target] the day's goal (null when no
/// target is set — bars then show grams only, never an invented
/// percentage). [display] picks progress bars or a calorie-share
/// donut (protein/carbs 4 kcal/g, fat 9 kcal/g).
class MacroDisplay extends StatelessWidget {
  const MacroDisplay({
    super.key,
    required this.total,
    required this.target,
    required this.display,
    this.donutSize = 104,
    this.centerText,
    this.centerSub,
  });

  final NutritionTargets total;
  final NutritionTargets? target;
  final NutritionDisplay display;

  /// Ring diameter; Today uses a smaller ring so the card stays compact.
  final double donutSize;

  /// Optional centre reading replacing the default total kcal, for
  /// surfaces that already show the kcal total next to the ring (so
  /// the same number is not printed twice).
  final String? centerText;
  final String? centerSub;

  List<(String, double, double?)> _macros(BuildContext context) => [
    (tr(context, 'Protein', '蛋白質'), total.protein, target?.protein),
    (tr(context, 'Carbs', '碳水'), total.carbs, target?.carbs),
    (tr(context, 'Fat', '脂肪'), total.fat, target?.fat),
  ];

  @override
  Widget build(BuildContext context) {
    final macros = _macros(context);
    final summary = [
      for (final m in macros)
        '${m.$1} ${_n(m.$2)} g'
            '${(m.$3 ?? 0) > 0 ? ' / ${_n(m.$3!)} g' : ''}',
    ].join(', ');
    return Semantics(
      label: summary,
      child: ExcludeSemantics(
        child: display == NutritionDisplay.donut
            ? _donut(context, macros)
            : _bars(context, macros),
      ),
    );
  }

  Widget _bars(BuildContext context, List<(String, double, double?)> macros) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final small = theme.textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, m) in macros.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: macroDisplayColor(context, i),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  m.$1,
                  style: small,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                (m.$3 ?? 0) > 0
                    ? '${_n(m.$2)} / ${_n(m.$3!)} g · ${(m.$2 / m.$3! * 100).round()}%'
                    : '${_n(m.$2)} g',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if ((m.$3 ?? 0) > 0) ...[
            const SizedBox(height: 5),
            LinearProgressIndicator(
              value: (m.$2 / m.$3!).clamp(0.0, 1.0).toDouble(),
              minHeight: 6,
              color: macroDisplayColor(context, i),
              backgroundColor: c.outlineVariant.withValues(alpha: .55),
              borderRadius: BorderRadius.circular(99),
            ),
          ],
        ],
      ],
    );
  }

  Widget _donut(BuildContext context, List<(String, double, double?)> macros) {
    final theme = Theme.of(context), c = theme.colorScheme;
    final small = theme.textTheme.bodySmall;
    // Calorie share of each macro; the donut is only as honest as the
    // logged grams, so an empty day stays an empty ring.
    final kcal = [total.protein * 4, total.carbs * 4, total.fat * 9];
    final macroKcal = kcal.fold(0.0, (a, b) => a + b);
    final ring = SizedBox(
      width: donutSize,
      height: donutSize,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(donutSize, donutSize),
            painter: _DonutPainter(
              shares: macroKcal <= 0
                  ? const [0, 0, 0]
                  : [for (final k in kcal) k / macroKcal],
              colors: [
                for (var i = 0; i < 3; i++) macroDisplayColor(context, i),
              ],
              track: c.outlineVariant.withValues(alpha: .55),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  centerText ?? _n(total.kcal),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  centerSub ?? 'kcal',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final legend = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (macroKcal <= 0)
          Text(tr(context, 'No food logged yet', '尚未記錄食物'), style: small)
        else
          for (final (i, m) in macros.indexed) ...[
            if (i > 0) const SizedBox(height: 7),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: macroDisplayColor(context, i),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    m.$1,
                    style: small,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${_n(m.$2)} g · ${(kcal[i] / macroKcal * 100).round()}%',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // Narrow card or large text: stack so the legend keeps full
        // width instead of squeezing against the ring.
        if (constraints.maxWidth < donutSize + 176 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.3) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: ring),
              const SizedBox(height: 10),
              legend,
            ],
          );
        }
        return Row(
          children: [
            ring,
            const SizedBox(width: 16),
            Expanded(child: legend),
          ],
        );
      },
    );
  }
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter({
    required this.shares,
    required this.colors,
    required this.track,
  });
  final List<double> shares;
  final List<Color> colors;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 13.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint);
    // Small gap between segments so neighbouring colors stay distinct;
    // a single full segment gets no gap.
    final present = shares.where((s) => s > 0).length;
    final gap = present > 1 ? .035 : 0.0;
    var start = -math.pi / 2;
    for (var i = 0; i < shares.length; i++) {
      final sweep = shares[i] * math.pi * 2;
      if (sweep > gap) {
        paint.color = colors[i];
        canvas.drawArc(rect, start + gap / 2, sweep - gap, false, paint);
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.shares != shares || old.colors != colors || old.track != track;
}
