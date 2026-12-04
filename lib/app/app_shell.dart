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
            bottom: false,
            child: Row(
              children: [
                if (showNavigation && expanded)
                  NavigationRail(
                    selectedIndex: selected,
                    onDestinationSelected: (index) =>
                        setState(() => selected = index),
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (final item in destinations)
                        NavigationRailDestination(
                          icon: Icon(item.icon),
                          label: Text(item.label),
                        ),
                    ],
                  ),
                Expanded(child: destinations[selected].page),
              ],
            ),
          ),
          bottomNavigationBar: showNavigation && !expanded
              ? SafeArea(
                  minimum: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Center(
                    heightFactor: 1,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 400),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        child: SizedBox(
                          height: 60,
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
                                  child: Padding(
                                    padding: const EdgeInsets.all(6),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary
                                            .withValues(alpha: .13),
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final (index, item)
                                      in destinations.indexed)
                                    Expanded(
                                      child: Semantics(
                                        selected: index == selected,
                                        child: IconButton(
                                          tooltip: item.label,
                                          color: index == selected
                                              ? Theme.of(context)
                                                    .colorScheme
                                                    .primary
                                              : Theme.of(context)
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                          onPressed: () =>
                                              setState(() => selected = index),
                                          icon: Icon(item.icon),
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
