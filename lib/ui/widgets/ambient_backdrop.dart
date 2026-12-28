import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import 'metallic_shimmer.dart';

/// Staggered entrance: fades and lifts [child] in after [delay].
class StaggeredEntrance extends StatelessWidget {
  /// Creates a [StaggeredEntrance].
  const StaggeredEntrance({required this.child, this.index = 0, super.key});

  /// Content.
  final Widget child;

  /// Position in the cascade; each step adds 60 ms.
  final int index;

  @override
  Widget build(BuildContext context) {
    final reduce = AppMotion.reduceMotionOf(context);
    if (reduce || !MetallicShimmer.enabled) return child;
    final total = AppMotion.entranceBase + AppMotion.entranceStep * index;
    final start =
        (AppMotion.entranceStep * index).inMilliseconds /
        total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: AppMotion.defaultEffectsCurve),
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - t)),
          child: child,
        ),
      ),
    );
  }
}
