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
    final colors = Theme.of(context).colorScheme;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final labelHeight = MediaQuery.textScalerOf(context).scale(11) * 1.2;
    final height = (32 + labelHeight * 2 + 10).clamp(68.0, 160.0).toDouble();
    final margin = availableWidth < 360 ? 10.0 : 20.0;
    final radius = BorderRadius.circular(999);

    return SafeArea(
      minimum: EdgeInsets.fromLTRB(margin, 0, margin, 16),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 384),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: widget.liquidGlass && !widget.reduceBlur
                  ? colors.surface.withValues(alpha: .42)
                  : colors.surface,
              borderRadius: radius,
              border: Border.all(
                color: colors.onSurface.withValues(
                  alpha: widget.liquidGlass && !widget.reduceBlur ? .18 : .08,
                ),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: .18),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(
                  sigmaX: widget.liquidGlass && !widget.reduceBlur ? 18 : 0,
                  sigmaY: widget.liquidGlass && !widget.reduceBlur ? 18 : 0,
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
                                  : const Duration(milliseconds: 240),
                              curve: _motionCurve,
                              start: slotWidth * selected,
                              width: slotWidth,
                              top: 0,
                              bottom: 0,
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: colors.primary.withValues(
                                      alpha: .16,
                                    ),
                                    borderRadius: radius,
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
                                          splashFactory: NoSplash.splashFactory,
                                          splashColor: Colors.transparent,
                                          highlightColor: Colors.transparent,
                                          hoverColor: Colors.transparent,
                                          focusColor: Colors.transparent,
                                          child: ExcludeSemantics(
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  item.icon,
                                                  size: 24,
                                                  color: index == selected
                                                      ? colors.primary
                                                      : colors.onSurfaceVariant,
                                                ),
                                                const SizedBox(height: 3),
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 3,
                                                      ),
                                                  child: Text(
                                                    item.label,
                                                    textAlign: TextAlign.center,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      height: 1.2,
                                                      fontWeight:
                                                          index == selected
                                                          ? FontWeight.w600
                                                          : FontWeight.w400,
                                                      color: index == selected
                                                          ? colors.onSurface
                                                          : colors
                                                                .onSurfaceVariant,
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
