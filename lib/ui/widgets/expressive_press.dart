import 'package:material_ui/material_ui.dart';

/// Material 3 Expressive-style press feedback: the child squashes slightly on
/// touch and springs back with a gentle overshoot.
///
/// Uses a [Listener], so the wrapped button keeps its own gestures.
class ExpressivePress extends StatefulWidget {
  /// Creates an [ExpressivePress].
  const ExpressivePress({
    required this.child,
    this.pressedScale = 0.92,
    super.key,
  });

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
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _pressed && !reduceMotion ? widget.pressedScale : 1,
        duration: _pressed
            ? const Duration(milliseconds: 90)
            : const Duration(milliseconds: 420),
        curve: _pressed ? Curves.easeOut : Curves.elasticOut,
        child: widget.child,
      ),
    );
  }
}
