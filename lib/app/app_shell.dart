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

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.destinations,
    this.onHomeVisible,
    this.liquidGlass = true,
    this.reduceBlur = false,
  });
  final VoidCallback? onHomeVisible;

  /// Frosted-glass floating navigation bar.
  final bool liquidGlass;

  /// Solid fills instead of frosted glass.
  final bool reduceBlur;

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
    final labelHeight = MediaQuery.textScalerOf(context).scale(11) * 1.2;
    final height = (34 + labelHeight * 2 + 10).clamp(70.0, 160.0).toDouble();
    final margin = availableWidth < 360 ? 10.0 : 14.0;
    final radius = BorderRadius.circular(999);
    // Apple Music-style liquid glass: strong blur plus a saturation
    // boost so scrolling content bleeds its colour through the bar,
    // with only a whisper of tint on top for legibility.
    const saturation = 1.45;
    const lumR = 0.2126, lumG = 0.7152, lumB = 0.0722;
    final filter = glass
        ? ui.ImageFilter.compose(
            outer: ui.ColorFilter.matrix(<double>[
              lumR + (1 - lumR) * saturation,
              lumG - lumG * saturation,
              lumB - lumB * saturation,
              0,
              0,
              lumR - lumR * saturation,
              lumG + (1 - lumG) * saturation,
              lumB - lumB * saturation,
              0,
              0,
              lumR - lumR * saturation,
              lumG - lumG * saturation,
              lumB + (1 - lumB) * saturation,
              0,
              0,
              0,
              0,
              0,
              1,
              0,
            ]),
            inner: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          )
        : ui.ImageFilter.blur(sigmaX: 0, sigmaY: 0);
    final tint = glass
        ? LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? [
                    Colors.white.withValues(alpha: .14),
                    Colors.white.withValues(alpha: .05),
                  ]
                : [
                    Colors.white.withValues(alpha: .55),
                    Colors.white.withValues(alpha: .32),
                  ],
          )
        : null;

    return SafeArea(
      minimum: EdgeInsets.fromLTRB(margin, 0, margin, 14),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: RepaintBoundary(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: glass ? null : colors.surfaceContainerHigh,
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? .45 : .18),
                    blurRadius: 32,
                    spreadRadius: -4,
                    offset: const Offset(0, 12),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? .25 : .08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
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
                            ? Colors.white.withValues(alpha: dark ? .32 : .65)
                            : colors.onSurface.withValues(alpha: .10),
                        width: .8,
                      ),
                    ),
                    child: SizedBox(
                      height: height,
                      child: Padding(
                        padding: const EdgeInsets.all(5),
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
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          begin: Alignment.topCenter,
                                          end: Alignment.bottomCenter,
                                          colors: [
                                            colors.primary.withValues(
                                              alpha: dark ? .34 : .26,
                                            ),
                                            colors.primary.withValues(
                                              alpha: dark ? .18 : .14,
                                            ),
                                          ],
                                        ),
                                        borderRadius: radius,
                                        border: Border.all(
                                          color: colors.primary.withValues(
                                            alpha: .35,
                                          ),
                                          width: .8,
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
                                                      size: 25,
                                                      color: index == selected
                                                          ? colors.primary
                                                          : colors.onSurface
                                                                .withValues(
                                                                  alpha: .78,
                                                                ),
                                                      shadows: glass
                                                          ? [
                                                              Shadow(
                                                                color: Colors
                                                                    .black
                                                                    .withValues(
                                                                      alpha:
                                                                          dark
                                                                          ? .35
                                                                          : .12,
                                                                    ),
                                                                blurRadius: 6,
                                                                offset:
                                                                    const Offset(
                                                                      0,
                                                                      1,
                                                                    ),
                                                              ),
                                                            ]
                                                          : null,
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 3,
                                                          ),
                                                      child: Text(
                                                        item.label,
                                                        textAlign:
                                                            TextAlign.center,
                                                        maxLines: 2,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                        style: TextStyle(
                                                          fontSize: 11,
                                                          height: 1.2,
                                                          fontWeight:
                                                              index == selected
                                                              ? FontWeight.w700
                                                              : FontWeight.w500,
                                                          color:
                                                              index == selected
                                                              ? colors.onSurface
                                                              : colors.onSurface
                                                                    .withValues(
                                                                      alpha:
                                                                          .78,
                                                                    ),
                                                          shadows: glass
                                                              ? [
                                                                  Shadow(
                                                                    color: Colors
                                                                        .black
                                                                        .withValues(
                                                                          alpha:
                                                                              dark
                                                                              ? .35
                                                                              : .12,
                                                                        ),
                                                                    blurRadius:
                                                                        6,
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
                            bottom: floating
                                ? mq.padding.bottom + 104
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
