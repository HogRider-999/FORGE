import 'package:flutter/material.dart';

class ForgePageTransition extends StatelessWidget {
  const ForgePageTransition({super.key, required this.pageKey, required this.child});
  final Key pageKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : const Duration(milliseconds: 200),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (widget, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(begin: reduced ? Offset.zero : const Offset(0, .012), end: Offset.zero).animate(animation),
          child: widget,
        ),
      ),
      child: KeyedSubtree(key: pageKey, child: child),
    );
  }
}

class ForgeExpandable extends StatelessWidget {
  const ForgeExpandable({super.key, required this.expanded, required this.child});
  final bool expanded;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 200),
    curve: Curves.easeOutCubic,
    alignment: Alignment.topCenter,
    child: expanded ? child : const SizedBox.shrink(),
  );
}
