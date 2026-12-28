import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

class ShellDestination {
  const ShellDestination({
    required this.label,
    required this.icon,
    required this.page,
  });
  final String label;
  final IconData icon;
  final Widget page;
}

/// Default frost level: middle, leaning clear.
const double defaultGlassBlur = 0.45;

/// Blur sigma for a frost level: 2 (nearly clear) to 38 (full frost).
double glassBlurSigma(double blur) => 2 + 36 * blur.clamp(0.0, 1.0);

/// Saturation boost grows with frost so colour still bleeds through.
double glassSaturation(double blur) => 1.25 + 0.75 * blur.clamp(0.0, 1.0);

/// Live preview of the glass bar over colourful content, used by the
/// appearance settings slider so the frost level is visible while
/// dragging instead of only after leaving Settings.
class GlassBarPreview extends StatelessWidget {
  const GlassBarPreview({super.key, required this.blur, this.enabled = true});

  final double blur;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final sigma = glassBlurSigma(blur);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 64,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF84CC16),
                    Color(0xFF0EA5E9),
                    Color(0xFFA855F7),
                    Color(0xFFF97316),
                  ],
                ),
              ),
            ),
            Center(
              child: SizedBox(
                width: 240,
                height: 44,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(
                      sigmaX: enabled ? sigma : 0,
                      sigmaY: enabled ? sigma : 0,
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: enabled
                            ? Colors.white.withValues(
                                alpha: dark
                                    ? .01 + .05 * blur.clamp(0.0, 1.0)
                                    : .05 + .25 * blur.clamp(0.0, 1.0),
                              )
                            : theme.colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(
                            alpha: dark ? .38 : .70,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Icon(
                            Icons.home_outlined,
                            size: 18,
                            color: theme.colorScheme.primary,
                          ),
                          for (final icon in [
                            Icons.fitness_center,
                            Icons.show_chart,
                            Icons.more_horiz,
                          ])
                            Icon(
                              icon,
                              size: 18,
                              color: theme.colorScheme.onSurface.withValues(
                                alpha: .88,
                              ),
                              shadows: const [
                                Shadow(
                                  color: Colors.black45,
                                  blurRadius: 8,
                                  offset: Offset(0, 1),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.destinations,
    this.onHomeVisible,
    this.liquidGlass = true,
    this.reduceBlur = false,
    this.glassBlur = defaultGlassBlur,
  });
  final VoidCallback? onHomeVisible;

  /// Frosted-glass floating navigation bar.
  final bool liquidGlass;

  /// Solid fills instead of frosted glass.
  final bool reduceBlur;

  /// How frosted the glass is: 0 nearly clear, 1 full frost.
  final double glassBlur;

  final List<ShellDestination> destinations;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkHome());
  }

  void _checkHome() {
    if (mounted && selected == 0 && ModalRoute.of(context)?.isCurrent == true) {
      widget.onHomeVisible?.call();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _checkHome();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  static const _motionCurve = Cubic(0.22, 0.8, 0.25, 1);
  final _pageStorage = PageStorageBucket();
  int selected = 0;
  bool _hasSwitched = false;

  void _select(int index) {
    if (index == selected || index < 0 || index >= widget.destinations.length) {
      return;
    }
    ScaffoldMessenger.maybeOf(context)?.clearSnackBars();
    setState(() {
      selected = index;
      _hasSwitched = true;
    });
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (selected >= widget.destinations.length) {
      selected = 0;
      _hasSwitched = false;
    }
  }

  Widget _page(BuildContext context, Widget page) {
    final animate = _hasSwitched && !MediaQuery.disableAnimationsOf(context);
    return PageStorage(
      bucket: _pageStorage,
      child: ClipRect(
        child: TweenAnimationBuilder<double>(
          key: ValueKey<int>(selected),
          tween: Tween<double>(begin: animate ? 0.42 : 1.0, end: 1.0),
          duration: animate ? const Duration(milliseconds: 180) : Duration.zero,
          curve: _motionCurve,
          child: KeyedSubtree(key: PageStorageKey<int>(selected), child: page),
          builder: (context, opacity, child) => Opacity(
            opacity: MediaQuery.disableAnimationsOf(context) ? 1.0 : opacity,
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _bottomNavigation(BuildContext context, double availableWidth) {
    final destinations = widget.destinations;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final glass = widget.liquidGlass && !widget.reduceBlur;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    // Compact floating capsule (Apple Music scale): ~50dp at the
    // standard text size, growing only as the label itself scales so
    // large-text users keep a readable, tappable bar without it
    // ballooning. Each slot stays well above the 44dp touch minimum.
    final labelHeight = MediaQuery.textScalerOf(context).scale(9.5) * 1.15;
    // Visual height shrinks one notch; slots still clear 44dp touch.
    final height = (39.5 + labelHeight).clamp(50.0, 76.0).toDouble();
    final margin = availableWidth < 360 ? 16.0 : 24.0;
    final radius = BorderRadius.circular(999);
    // Real glass, not a frosted slab: the tint is nearly gone and the
    // transparency comes from the backdrop itself. A moderate blur
    // (sigma 18, not 30) lets content shapes stay recognisable as
    // they slide underneath, a strong saturation boost makes their
    // colour bleed through, and a small constant lift in the colour
    // matrix mimics light scattering in glass so even a black
    // backdrop reads as a translucent pane instead of a solid fill.
    // What defines the bar is the specular rim: a bright hairline
    // border plus a highlight that is strong only at the top edge
    // and fades within the first fifth of the height.
    final blur = widget.glassBlur.clamp(0.0, 1.0);
    final saturation = glassSaturation(blur);
    const lumR = 0.2126, lumG = 0.7152, lumB = 0.0722;
    final lift = dark ? 4 + 26 * blur : 1 + 7 * blur;
    final filter = glass
        ? ui.ImageFilter.compose(
            outer: ui.ColorFilter.matrix(<double>[
              lumR + (1 - lumR) * saturation,
              lumG - lumG * saturation,
              lumB - lumB * saturation,
              0,
              lift,
              lumR - lumR * saturation,
              lumG + (1 - lumG) * saturation,
              lumB - lumB * saturation,
              0,
              lift,
              lumR - lumR * saturation,
              lumG - lumG * saturation,
              lumB + (1 - lumB) * saturation,
              0,
              lift,
              0,
              0,
              0,
              1,
              0,
            ]),
            inner: ui.ImageFilter.blur(
              sigmaX: glassBlurSigma(blur),
              sigmaY: glassBlurSigma(blur),
            ),
          )
        : ui.ImageFilter.blur(sigmaX: 0, sigmaY: 0);
    final tint = glass
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, .18, 1],
            colors: dark
                ? [
                    Colors.white.withValues(alpha: .04 + .26 * blur),
                    Colors.white.withValues(alpha: .005 + .06 * blur),
                    Colors.white.withValues(alpha: .002 + .02 * blur),
                  ]
                : [
                    Colors.white.withValues(alpha: .12 + .48 * blur),
                    Colors.white.withValues(alpha: .03 + .16 * blur),
                    Colors.white.withValues(alpha: .01 + .09 * blur),
                  ],
          )
        : null;

    return SafeArea(
      minimum: EdgeInsets.fromLTRB(margin, 0, margin, 10),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: glass ? null : colors.surfaceContainerHigh,
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? .34 : .13),
                    blurRadius: 24,
                    spreadRadius: -6,
                    offset: const Offset(0, 8),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? .16 : .05),
                    blurRadius: 8,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: BackdropFilter(
                  filter: filter,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: tint,
                      color: glass ? null : colors.surfaceContainerHigh,
                      borderRadius: radius,
                      // Edge highlight: bright hairline catching light
                      // along the rim, like the reference.
                      border: Border.all(
                        color: glass
                            ? Colors.white.withValues(alpha: dark ? .38 : .70)
                            : colors.onSurface.withValues(alpha: .08),
                        width: 1,
                      ),
                    ),
                    child: SizedBox(
                      height: height,
                      child: Padding(
                        padding: const EdgeInsets.all(3),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final slotWidth =
                                constraints.maxWidth / destinations.length;
                            return Stack(
                              fit: StackFit.expand,
                              clipBehavior: Clip.hardEdge,
                              children: [
                                AnimatedPositionedDirectional(
                                  key: const ValueKey('forge-nav-indicator'),
                                  duration: reducedMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 280),
                                  curve: _motionCurve,
                                  start: slotWidth * selected,
                                  width: slotWidth,
                                  top: 0,
                                  bottom: 0,
                                  child: IgnorePointer(
                                    child: DecoratedBox(
                                      // Restrained neutral capsule; the
                                      // lime accent lives only on the
                                      // selected icon and label.
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: glass
                                              ? dark
                                                    ? [
                                                        Colors.white.withValues(
                                                          alpha: .10,
                                                        ),
                                                        Colors.white.withValues(
                                                          alpha: .07,
                                                        ),
                                                      ]
                                                    : [
                                                        Colors.white.withValues(
                                                          alpha: .48,
                                                        ),
                                                        Colors.white.withValues(
                                                          alpha: .30,
                                                        ),
                                                      ]
                                              : [
                                                  colors.onSurface.withValues(
                                                    alpha: .08,
                                                  ),
                                                  colors.onSurface.withValues(
                                                    alpha: .06,
                                                  ),
                                                ],
                                        ),
                                        borderRadius: radius,
                                        border: Border.all(
                                          color: glass
                                              ? Colors.white.withValues(
                                                  alpha: dark ? .24 : .55,
                                                )
                                              : colors.onSurface.withValues(
                                                  alpha: .05,
                                                ),
                                          width: .7,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Row(
                                  children: [
                                    for (final (index, item)
                                        in destinations.indexed)
                                      Expanded(
                                        child: Semantics(
                                          selected: index == selected,
                                          label: item.label,
                                          button: true,
                                          onTap: () => _select(index),
                                          child: Material(
                                            color: Colors.transparent,
                                            child: InkWell(
                                              borderRadius: radius,
                                              onTap: () => _select(index),
                                              splashFactory:
                                                  NoSplash.splashFactory,
                                              splashColor: Colors.transparent,
                                              highlightColor:
                                                  Colors.transparent,
                                              hoverColor: Colors.transparent,
                                              focusColor: Colors.transparent,
                                              child: ExcludeSemantics(
                                                child: Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    Icon(
                                                      item.icon,
                                                      size: 20,
                                                      color: index == selected
                                                          ? colors.primary
                                                          : colors.onSurface
                                                                .withValues(
                                                                  alpha: .88,
                                                                ),
                                                      shadows: glass
                                                          ? [
                                                              Shadow(
                                                                color: Colors
                                                                    .black
                                                                    .withValues(
                                                                      alpha:
                                                                          dark
                                                                          ? .45
                                                                          : .18,
                                                                    ),
                                                                blurRadius: 8,
                                                                offset:
                                                                    const Offset(
                                                                      0,
                                                                      1,
                                                                    ),
                                                              ),
                                                            ]
                                                          : null,
                                                    ),
                                                    const SizedBox(height: 1),
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 3,
                                                          ),
                                                      child: Text(
                                                        item.label,
                                                        textAlign:
                                                            TextAlign.center,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 9.5,
                                                          height: 1.15,
                                                          letterSpacing: .1,
                                                          fontWeight:
                                                              index == selected
                                                              ? FontWeight.w700
                                                              : FontWeight.w500,
                                                          color:
                                                              index == selected
                                                              ? colors.primary
                                                              : colors.onSurface
                                                                    .withValues(
                                                                      alpha:
                                                                          .88,
                                                                    ),
                                                          shadows: glass
                                                              ? [
                                                                  Shadow(
                                                                    color: Colors
                                                                        .black
                                                                        .withValues(
                                                                          alpha:
                                                                              dark
                                                                              ? .45
                                                                              : .18,
                                                                        ),
                                                                    blurRadius:
                                                                        8,
                                                                    offset:
                                                                        const Offset(
                                                                          0,
                                                                          1,
                                                                        ),
                                                                  ),
                                                                ]
                                                              : null,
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
                                  ],
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final destinations = widget.destinations;
    assert(destinations.isNotEmpty);
    final showNavigation = destinations.length > 1;
    return LayoutBuilder(
      builder: (context, constraints) {
        final expanded = constraints.maxWidth >= 720;
        final floating = showNavigation && !expanded;
        return Scaffold(
          // Content scrolls behind the floating glass bar; without this
          // the backdrop is the solid scaffold background and the glass
          // reads as a solid bar glued to the bottom edge.
          extendBody: floating,
          body: SafeArea(
            bottom: !showNavigation || expanded,
            child: Row(
              children: [
                if (showNavigation && expanded)
                  NavigationRail(
                    selectedIndex: selected,
                    onDestinationSelected: _select,
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (final item in destinations)
                        NavigationRailDestination(
                          icon: Icon(item.icon),
                          label: Text(item.label),
                        ),
                    ],
                  ),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final mq = MediaQuery.of(context);
                      return MediaQuery(
                        data: mq.copyWith(
                          padding: mq.padding.copyWith(
                            // Scaffold already adds the floating bar's
                            // height + lift (~60) to the body padding;
                            // add only breathing room so content clears
                            // the capsule with ~76 total, not double.
                            bottom: floating
                                ? mq.padding.bottom + 16
                                : mq.padding.bottom,
                          ),
                        ),
                        child: _page(context, destinations[selected].page),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: showNavigation && !expanded
              ? _bottomNavigation(context, constraints.maxWidth)
              : null,
        );
      },
    );
  }
}
