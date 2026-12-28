import 'package:material_ui/material_ui.dart';

/// One shared empty state: plain icon, short title/message, and a call
/// to action that always looks the same — at least 240 wide and 48–52
/// tall — whichever page shows it. Centers vertically when the page
/// gives it a bounded height, and still scrolls instead of overflowing
/// at large text sizes or inside an unbounded list.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.message,
    this.title,
    this.action,
    this.icon = Icons.inbox_outlined,
  });
  final String message;
  final String? title;
  final Widget? action;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    // Keep the page's own button colors/shape; only pin the size so
    // primary and secondary actions line up across empty states.
    ButtonStyle sized(ButtonStyle? base, double height) =>
        (base ?? const ButtonStyle()).copyWith(
          minimumSize: WidgetStatePropertyAll(Size(240, height)),
        );
    final actionTheme = theme.copyWith(
      filledButtonTheme: FilledButtonThemeData(
        style: sized(theme.filledButtonTheme.style, 52),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: sized(theme.outlinedButtonTheme.style, 48),
      ),
      textButtonTheme: TextButtonThemeData(
        style: sized(theme.textButtonTheme.style, 48),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
          ),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(child: Icon(icon, size: 36, color: muted)),
                    const SizedBox(height: 14),
                    if (title != null) ...[
                      Text(
                        title!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                    ],
                    Text(
                      message,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                    ),
                    if (action case final Widget action) ...[
                      const SizedBox(height: 18),
                      Theme(data: actionTheme, child: action),
                    ],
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
