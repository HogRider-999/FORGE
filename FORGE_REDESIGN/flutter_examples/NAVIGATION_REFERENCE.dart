import 'package:flutter/material.dart';

class ForgeFloatingNav extends StatelessWidget {
  const ForgeFloatingNav({super.key, required this.index, required this.onChanged});
  final int index;
  final ValueChanged<int> onChanged;
  static const _icons = [Icons.home_outlined, Icons.fitness_center, Icons.insights_outlined, Icons.more_horiz];
  static const _labels = ['Home', 'Training', 'Progress', 'More'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final accent = theme.brightness == Brightness.dark
        ? const Color(0xFFA3E635) : const Color(0xFF4D7C0F);
    final direction = Directionality.of(context);
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              border: Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [BoxShadow(color: Color(0x24000000), blurRadius: 16, offset: Offset(0, 6))],
            ),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: LayoutBuilder(builder: (context, constraints) {
                final itemWidth = constraints.maxWidth / _icons.length;
                final visualIndex = direction == TextDirection.rtl ? 3 - index : index;
                return SizedBox(height: 52, child: Stack(children: [
                  AnimatedPositioned(
                    duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    left: visualIndex * itemWidth, top: 0, bottom: 0, width: itemWidth,
                    child: DecoratedBox(decoration: BoxDecoration(
                      color: accent.withValues(alpha: .13), borderRadius: BorderRadius.circular(999),
                    )),
                  ),
                  Row(children: List.generate(_icons.length, (i) => Expanded(
                    child: Semantics(selected: index == i, child: IconButton(
                      tooltip: _labels[i],
                      onPressed: () => onChanged(i),
                      color: index == i ? accent : colors.onSurfaceVariant,
                      iconSize: 25, icon: Icon(_icons[i]),
                    )),
                  ))),
                ]));
              }),
            ),
          ),
        ),
      ),
    );
  }
}
