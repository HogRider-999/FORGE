import 'package:material_ui/material_ui.dart';

/// Presents an honest empty state without offering an unavailable action.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.message, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          if (action case final Widget action) ...[
            const SizedBox(height: 16),
            action,
          ],
        ],
      ),
    ),
  );
}
