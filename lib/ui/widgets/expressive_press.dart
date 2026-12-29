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
    this.enabled = true,
    this.pressedTone,
    this.pressedShadow = const <BoxShadow>[],
    this.toneBorderRadius,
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

  /// Whether presses show any feedback. A disabled control stays still.
  final bool enabled;

  /// Optional state-layer color painted over the child while pressed (D5).
  ///
  /// It fades on [AppMotion.fastEffectsDuration] without overshoot; under
  /// reduced motion only this fade remains and the scale is dropped.
  final Color? pressedTone;

  /// Optional soft shadow painted under the child while pressed (G4).
  ///
  /// It is empty at rest and fades in on [AppMotion.fastEffectsDuration]
  /// without overshoot; under reduced motion only this fade remains and the
  /// scale is dropped. Needs [toneBorderRadius] to match the child's corners.
  final List<BoxShadow> pressedShadow;

  /// Corner radius of the [pressedTone] and [pressedShadow] layers; ignored
  /// without either.
  final BorderRadius? toneBorderRadius;

  @override
  State<ExpressivePress> createState() => _ExpressivePressState();
}

class _ExpressivePressState extends State<ExpressivePress> {
  bool _pressed = false;

  void _set(bool value) {
    if (mounted && _pressed != value) setState(() => _pressed = value);
  }

  @override
  void didUpdateWidget(covariant ExpressivePress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled) _pressed = false;
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = AppMotion.reduceMotionOf(context);
    final active = _pressed && widget.enabled;
    final tone = widget.pressedTone;
    Widget child = tone == null
        ? widget.child
        : Stack(
            fit: StackFit.passthrough,
            children: <Widget>[
              widget.child,
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: active ? 1 : 0,
                    duration: AppMotion.fastEffectsDuration,
                    curve: AppMotion.fastEffectsCurve,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: tone,
                        borderRadius: widget.toneBorderRadius,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
    if (widget.pressedShadow.isNotEmpty) {
      // The shadow sits behind the child so the child's own fill hides the
      // part under the key; only the soft halo shows while pressed.
      child = AnimatedContainer(
        duration: AppMotion.fastEffectsDuration,
        curve: AppMotion.fastEffectsCurve,
        decoration: BoxDecoration(
          borderRadius: widget.toneBorderRadius,
          boxShadow: active ? widget.pressedShadow : const <BoxShadow>[],
        ),
        child: child,
      );
    }
    return Listener(
      onPointerDown: widget.enabled ? (_) => _set(true) : null,
      onPointerUp: widget.enabled ? (_) => _set(false) : null,
      onPointerCancel: widget.enabled ? (_) => _set(false) : null,
      child: AnimatedScale(
        scale: active && !reduceMotion ? widget.pressedScale : 1,
        duration: AppMotion.resolveDuration(
          AppMotion.fastSpatialDuration,
          reduceMotion: reduceMotion,
        ),
        curve: AppMotion.resolveCurve(
          AppMotion.fastSpatialCurve,
          reduceMotion: reduceMotion,
        ),
        child: child,
      ),
    );
  }
}
