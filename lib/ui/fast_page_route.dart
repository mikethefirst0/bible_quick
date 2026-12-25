import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Material «shared axis Z» route: the incoming page rises from depth (scale
/// 0.9 → 1, de-blur, fade) while the outgoing page zooms slightly past the
/// viewer and fades — fast but with a sense of space.
class FastPageRoute<T> extends PageRouteBuilder<T> {
  /// Creates a [FastPageRoute] building [builder].
  FastPageRoute({required WidgetBuilder builder, super.settings})
    : super(
        transitionDuration: const Duration(milliseconds: 200),
        reverseTransitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (context, animation, secondaryAnimation) =>
            builder(context),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
            return child;
          }
          final enter = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutQuint,
            reverseCurve: Curves.easeInCubic,
          );
          final exit = CurvedAnimation(
            parent: secondaryAnimation,
            curve: Curves.easeOutCubic,
          );
          return AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[enter, exit]),
            child: child,
            builder: (context, child) {
              final t = enter.value;
              final s = exit.value;
              final blur = (1 - t) * 6;
              Widget page = Opacity(
                opacity: (t * 1.25).clamp(0.0, 1.0) * (1 - 0.35 * s),
                child: Transform.scale(
                  scale: (0.9 + 0.1 * t) * (1 + 0.04 * s),
                  child: child,
                ),
              );
              if (blur > 0.3) {
                page = ImageFiltered(
                  imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                  child: page,
                );
              }
              return page;
            },
          );
        },
      );
}
