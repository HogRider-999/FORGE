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

/// Navigation only contains destinations provided by implemented features.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.destinations});

  final List<ShellDestination> destinations;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int selected = 0;
  int _direction = 0;

  void _select(int index) {
    if (index == selected) return;
    setState(() {
      _direction = index > selected ? 1 : -1;
      selected = index;
    });
  }

  Widget _page(BuildContext context, Widget page) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final animate = !reducedMotion && _direction != 0;
    final direction = Directionality.of(context) == TextDirection.rtl
        ? -_direction
        : _direction;
    return ClipRect(
      child: TweenAnimationBuilder<double>(
        key: ValueKey<int>(selected),
        tween: Tween<double>(begin: animate ? 0.0 : 1.0, end: 1.0),
        duration: animate ? const Duration(milliseconds: 200) : Duration.zero,
        curve: Curves.easeOutCubic,
        child: page,
        builder: (context, progress, child) {
          final t = MediaQuery.disableAnimationsOf(context) ? 1.0 : progress;
          return Opacity(
            opacity: 0.78 + 0.22 * t,
            child: Transform.translate(
              offset: Offset(8.0 * direction * (1.0 - t), 0),
              child: child,
            ),
          );
        },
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
        return Scaffold(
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
                Expanded(child: _page(context, destinations[selected].page)),
              ],
            ),
          ),
          bottomNavigationBar: showNavigation && !expanded
              ? SafeArea(
                  minimum: EdgeInsets.fromLTRB(constraints.maxWidth < 360 ? 10 : 20, 0, constraints.maxWidth < 360 ? 10 : 20, 12),
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surface,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: SizedBox(
                          height: (38 + MediaQuery.textScalerOf(context).scale(11) * 2.5).clamp(68.0, 112.0).toDouble(),
                          child: Stack(
                            children: [
                              AnimatedAlign(
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 240),
                                curve: Curves.easeOutCubic,
                                alignment: AlignmentDirectional(
                                  -1 + 2 * selected / (destinations.length - 1),
                                  0,
                                ),
                                child: FractionallySizedBox(
                                  widthFactor: 1 / destinations.length,
                                  heightFactor: 1,
                                  child: Padding(
                                    padding: const EdgeInsets.all(6),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .surfaceContainerHigh,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.max,
                                children: [
                                  for (final (index, item)
                                      in destinations.indexed)
                                    Expanded(
                                      child: Semantics(
                                        selected: index == selected,
                                        label: item.label,
                                        button: true,
                                        child: Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            borderRadius: BorderRadius.circular(999),
                                            onTap: () => _select(index),
                                            child: Column(
                                              mainAxisAlignment: MainAxisAlignment.center,
                                              children: [
                                                Icon(item.icon, size: 24, color: index == selected
                                                  ? Theme.of(context).colorScheme.primary
                                                  : Theme.of(context).colorScheme.onSurfaceVariant),
                                                const SizedBox(height: 3),
                                                Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: Text(item.label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(fontSize: 11, fontWeight: index == selected ? FontWeight.w600 : FontWeight.w400,
                                                    color: index == selected ? Theme.of(context).colorScheme.onSurface : Theme.of(context).colorScheme.onSurfaceVariant))),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }
}
