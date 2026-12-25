import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// Page route that opens the reader with a circular "ink reveal" growing from
/// [origin] (fractional position, default near the keypad's Open button),
/// combined with a soft blur-to-sharp focus and a gentle scale settle.
class RevealPageRoute<T> extends PageRouteBuilder<T> {
  /// Creates a [RevealPageRoute] building [builder].
  RevealPageRoute({
    required WidgetBuilder builder,
    this.origin = const Alignment(0.6, 0.85),
    super.settings,
  }) : super(
         transitionDuration: const Duration(milliseconds: 380),
         reverseTransitionDuration: const Duration(milliseconds: 190),
         pageBuilder: (context, animation, secondaryAnimation) =>
             builder(context),
       );

  /// Fractional origin of the reveal circle.
  final Alignment origin;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return child;
    }
    final reveal = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutQuart,
      reverseCurve: Curves.easeInCubic,
    );
    final settle = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.15, 1, curve: Curves.easeOutBack),
      reverseCurve: Curves.easeIn,
    );
    final depth = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
    );
    final ring = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[animation, secondaryAnimation]),
      child: child,
      builder: (context, child) {
        final t = reveal.value;
        final blur = (1 - t) * 8;
        // Page pushed on top of this one: recede and dim for depth.
        Widget content = Transform.scale(
          scale: (0.94 + 0.06 * settle.value) * (1 - 0.05 * depth.value),
          child: Opacity(
            opacity: (t * 1.4).clamp(0, 1).toDouble(),
            child: child,
          ),
        );
        if (depth.value > 0.01) {
          content = Stack(
            fit: StackFit.passthrough,
            children: <Widget>[
              content,
              Positioned.fill(
                child: IgnorePointer(
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.18 * depth.value),
                  ),
                ),
              ),
            ],
          );
        }
        if (blur > 0.2) {
          content = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
            child: content,
          );
        }
        if (t >= 1) {
          return content;
        }
        return CustomPaint(
          foregroundPainter: _RevealRingPainter(
            fraction: t,
            origin: origin,
            color: ring,
          ),
          child: ClipPath(
            clipper: _CircleRevealClipper(fraction: t, origin: origin),
            child: content,
          ),
        );
      },
    );
  }
}

double _maxRadius(Size size, Offset center) => <double>[
  center.distance,
  (center - Offset(size.width, 0)).distance,
  (center - Offset(0, size.height)).distance,
  (center - Offset(size.width, size.height)).distance,
].reduce(math.max);

/// Glowing metallic ring riding the edge of the reveal wave.
class _RevealRingPainter extends CustomPainter {
  _RevealRingPainter({
    required this.fraction,
    required this.origin,
    required this.color,
  });

  final double fraction;
  final Alignment origin;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (fraction <= 0 || fraction >= 1) return;
    final center = origin.alongSize(size);
    final radius = _maxRadius(size, center) * fraction;
    final fade = math.sin(fraction * math.pi);
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..color = color.withValues(alpha: 0.28 * fade)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Color.lerp(
        color,
        Colors.white,
        0.55,
      )!.withValues(alpha: 0.9 * fade);
    canvas
      ..drawCircle(center, radius, glow)
      ..drawCircle(center, radius, edge);
  }

  @override
  bool shouldRepaint(_RevealRingPainter old) =>
      old.fraction != fraction || old.origin != origin || old.color != color;
}

class _CircleRevealClipper extends CustomClipper<Path> {
  _CircleRevealClipper({required this.fraction, required this.origin});

  final double fraction;
  final Alignment origin;

  @override
  Path getClip(Size size) {
    final center = origin.alongSize(size);
    final maxRadius = _maxRadius(size, center);
    return Path()
      ..addOval(Rect.fromCircle(center: center, radius: maxRadius * fraction));
  }

  @override
  bool shouldReclip(_CircleRevealClipper oldClipper) =>
      oldClipper.fraction != fraction || oldClipper.origin != origin;
}
