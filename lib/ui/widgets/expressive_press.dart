import 'package:material_ui/material_ui.dart';

import '../motion.dart';

/// Material 3 Expressive-style press feedback: the child squashes slightly on
/// touch and springs back with a gentle overshoot.
///
/// Uses a [Listener], so the wrapped button keeps its own gestures.
class ExpressivePress extends StatefulWidget {
  /// Creates an [ExpressivePress].
  const ExpressivePress({
    required this.child,
    this.pressedScale = keyScale,
    super.key,
  });

  /// Press scale for cards, list tiles and large buttons.
  static const double cardScale = 0.96;

  /// Press scale for small keys and chips.
  static const double keyScale = 0.92;

  /// Wrapped interactive widget.
  final Widget child;

  /// Scale applied while a pointer is down.
  final double pressedScale;

  @override
  State<ExpressivePress> createState() => _ExpressivePressState();
}

class _ExpressivePressState extends State<ExpressivePress> {
  bool _pressed = false;

  void _set(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = AppMotion.reduceMotionOf(context);
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _pressed && !reduceMotion ? widget.pressedScale : 1,
        duration: AppMotion.resolveDuration(
          AppMotion.fastSpatialDuration,
          reduceMotion: reduceMotion,
        ),
        curve: AppMotion.resolveCurve(
          AppMotion.fastSpatialCurve,
          reduceMotion: reduceMotion,
        ),
        child: widget.child,
      ),
    );
  }
}
