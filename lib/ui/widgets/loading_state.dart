import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../motion.dart';
import 'metallic_shimmer.dart';

/// Shows [builder] only after [delay] has elapsed, so fast operations finish
/// without flashing an indicator.
///
/// The pending timer is cancelled in [dispose], and the placeholder fades in
/// with an effects-only transition (no movement); reduced motion skips the
/// fade. Real content replaces the placeholder immediately when the caller
/// swaps this widget out.
class DelayedLoading extends StatefulWidget {
  /// Creates a [DelayedLoading].
  const DelayedLoading({
    super.key,
    this.delay = AppMotion.loadingDelay,
    required this.builder,
    this.semanticLabel = 'Загрузка',
  });

  /// How long to wait before showing the placeholder.
  final Duration delay;

  /// Builds the placeholder once [delay] has elapsed.
  final WidgetBuilder builder;

  /// Accessibility label announced while the placeholder is visible.
  final String semanticLabel;

  @override
  State<DelayedLoading> createState() => _DelayedLoadingState();
}

class _DelayedLoadingState extends State<DelayedLoading> {
  Timer? _timer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant DelayedLoading oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.delay != widget.delay && !_visible) {
      _timer?.cancel();
      _startTimer();
    }
  }

  void _startTimer() {
    _timer = Timer(widget.delay, () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final child = widget.builder(context);
    final reduceMotion = AppMotion.reduceMotionOf(context);
    return Semantics(
      container: true,
      liveRegion: true,
      label: widget.semanticLabel,
      child: ExcludeSemantics(
        child: reduceMotion
            ? child
            : TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: AppMotion.defaultEffectsDuration,
                curve: AppMotion.defaultEffectsCurve,
                builder: (context, opacity, animatedChild) =>
                    Opacity(opacity: opacity, child: animatedChild),
                child: child,
              ),
      ),
    );
  }
}

/// A single subtle placeholder block.
class SkeletonBox extends StatelessWidget {
  /// Creates a [SkeletonBox].
  const SkeletonBox({
    super.key,
    this.width,
    this.height = 14,
    this.borderRadius = AppRadii.smallAll,
  });

  /// Fixed width, or `null` to fill the available width.
  final double? width;

  /// Fixed height of the block.
  final double height;

  /// Corner radius of the block.
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: borderRadius,
      ),
    );
  }
}

/// Applies the app's quiet skeleton shimmer to all opaque blocks in [child].
///
/// The shimmer only runs when moving glints are enabled in settings and
/// reduced motion is off; otherwise [child] stays static.
class SkeletonShimmer extends StatefulWidget {
  /// Creates a [SkeletonShimmer].
  const SkeletonShimmer({super.key, required this.child});

  /// Skeleton content painted with the shimmer.
  final Widget child;

  @override
  State<SkeletonShimmer> createState() => _SkeletonShimmerState();
}

class _SkeletonShimmerState extends State<SkeletonShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.skeletonLoop,
  );

  @override
  void initState() {
    super.initState();
    MetallicShimmer.userEnabled.addListener(_handleShimmerSettingChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncShimmer();
  }

  void _handleShimmerSettingChanged() {
    if (!mounted) return;
    _syncShimmer();
    setState(() {});
  }

  void _syncShimmer() {
    final reduceMotion = AppMotion.reduceMotionOf(context);
    if (reduceMotion || !MetallicShimmer.enabled) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    MetallicShimmer.userEnabled.removeListener(_handleShimmerSettingChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduceMotion = AppMotion.reduceMotionOf(context);
    if (reduceMotion || !MetallicShimmer.enabled) return widget.child;
    final (base, glint) = skeletonShimmerTones(scheme);
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final x = _controller.value * 3 - 1;
        return ShaderMask(
          blendMode: BlendMode.srcATop,
          shaderCallback: (rect) => LinearGradient(
            begin: Alignment(x - 1, 0),
            end: Alignment(x + 1, 0),
            colors: <Color>[base, glint, base],
          ).createShader(rect),
          child: child,
        );
      },
    );
  }
}

/// Base and sweep-glint tones of the skeleton shimmer for [scheme].
///
/// Gold and sepia palettes reuse the raised tone for both the lowest and the
/// highest container, so the sweep falls back to the control tone; otherwise
/// the glint would be identical to the block fill and the shimmer invisible.
(Color, Color) skeletonShimmerTones(ColorScheme scheme) {
  final base = scheme.surfaceContainerHighest;
  final low = scheme.surfaceContainerLow;
  final glint = low == base ? scheme.surfaceContainerHigh : low;
  return (base, glint);
}

/// Height of one text line for [style] at the active text scale.
double skeletonLineHeight(
  BuildContext context,
  TextStyle? style, {
  int lines = 1,
}) {
  final fontSize = style?.fontSize ?? 14;
  final lineHeight = style?.height ?? 1.35;
  final scaled = MediaQuery.textScalerOf(context).scale(fontSize);
  return scaled * lineHeight * lines;
}
