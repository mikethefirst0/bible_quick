import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'metallic_shimmer.dart';

/// Slow «aurora» backdrop: two soft colour blobs drifting behind content,
/// in the spirit of Android 16 / Pixel ambient surfaces. Static in tests and
/// when the system asks to reduce motion.
class AmbientBackdrop extends StatefulWidget {
  /// Creates an [AmbientBackdrop].
  const AmbientBackdrop({super.key});

  @override
  State<AmbientBackdrop> createState() => _AmbientBackdropState();
}

class _AmbientBackdropState extends State<AmbientBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 18),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce || !MetallicShimmer.animationsEnabled) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final a = scheme.primary.withValues(alpha: dark ? 0.16 : 0.10);
    final b = scheme.tertiary.withValues(alpha: dark ? 0.14 : 0.08);
    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final p = _controller.value * 2 * math.pi;
            return CustomPaint(
              painter: _AuroraPainter(
                first: a,
                second: b,
                firstCenter: Alignment(
                  -0.6 + 0.35 * math.sin(p),
                  -0.7 + 0.2 * math.cos(p),
                ),
                secondCenter: Alignment(
                  0.7 + 0.25 * math.cos(p * 0.7),
                  0.1 + 0.3 * math.sin(p * 0.7),
                ),
              ),
              size: Size.infinite,
            );
          },
        ),
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter({
    required this.first,
    required this.second,
    required this.firstCenter,
    required this.secondCenter,
  });

  final Color first;
  final Color second;
  final Alignment firstCenter;
  final Alignment secondCenter;

  @override
  void paint(Canvas canvas, Size size) {
    void blob(Alignment at, Color color, double radiusFactor) {
      final center = at.alongSize(size);
      final radius = size.shortestSide * radiusFactor;
      final paint = Paint()
        ..shader = RadialGradient(
          colors: <Color>[color, color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    blob(firstCenter, first, 0.9);
    blob(secondCenter, second, 0.8);
  }

  @override
  bool shouldRepaint(_AuroraPainter old) =>
      old.firstCenter != firstCenter ||
      old.secondCenter != secondCenter ||
      old.first != first ||
      old.second != second;
}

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
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (reduce || !MetallicShimmer.animationsEnabled) return child;
    final total = 420 + index * 60;
    final start = (index * 60) / total;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(start, 1, curve: Curves.easeOutCubic),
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
