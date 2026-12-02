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
          appBar: AppBar(title: const Text('FORGE')),
          body: Row(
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
          bottomNavigationBar: showNavigation && !expanded
              ? NavigationBar(
                  labelBehavior:
                      NavigationDestinationLabelBehavior.onlyShowSelected,
                  selectedIndex: selected,
                  onDestinationSelected: (index) =>
                      setState(() => selected = index),
                  destinations: [
                    for (final item in destinations)
                      NavigationDestination(
                        icon: Icon(item.icon),
                        label: item.label,
                      ),
                  ],
                )
              : null,
        );
      },
    );
  }
}
