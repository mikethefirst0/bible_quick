import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../motion.dart';

/// Paints [child] (an icon or text) with a polished-metal gradient from the
/// theme's [MetalPalette] and sweeps a specular glint across it, like light
/// moving over real gold or silver.
///
/// The glint is static when system animations are disabled or when
/// [MetallicShimmer.animationsEnabled] is `false` (tests).
class MetallicShimmer extends StatefulWidget {
  /// Creates a [MetallicShimmer].
  const MetallicShimmer({
    super.key,
    required this.child,
    this.period = AppMotion.shimmerLoop,
    this.phase = 0,
  });

  /// Global switch for the moving glint (set to `false` in widget tests so
  /// `pumpAndSettle` can finish).
  static bool animationsEnabled = true;

  /// User preference «Анимации блеска»; listened to live.
  static final ValueNotifier<bool> userEnabled = ValueNotifier<bool>(false);

  /// Whether moving glints should run at all.
  static bool get enabled => animationsEnabled && userEnabled.value;

  /// Widget whose opaque pixels receive the metal.
  final Widget child;

  /// Full glint cycle including the rest pause.
  final Duration period;

  /// Phase offset in `[0, 1)` so neighbouring icons don't glint in unison.
  final double phase;

  @override
  State<MetallicShimmer> createState() => _MetallicShimmerState();
}

class _MetallicShimmerState extends State<MetallicShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
    value: widget.phase,
  );

  @override
  void initState() {
    super.initState();
    MetallicShimmer.userEnabled.addListener(_sync);
  }

  void _sync() {
    if (mounted) _update();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  void _update() {
    final reduce = AppMotion.reduceMotionOf(context);
    if (MetallicShimmer.enabled && !reduce) {
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    } else {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    MetallicShimmer.userEnabled.removeListener(_sync);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metal =
        theme.extension<MetalPalette>() ??
        MetalPalette.fromScheme(theme.colorScheme);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        child: widget.child,
        builder: (context, child) {
          // Glint travels during the first 40% of the cycle, then rests.
          final t = (_controller.value / 0.4).clamp(0.0, 1.0);
          final glintCenter =
              -0.4 + 1.8 * AppMotion.defaultEffectsCurve.transform(t);
          return ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) {
              final base = LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: metal.colors,
              );
              final stops = <double>[
                (glintCenter - 0.18).clamp(0.0, 1.0),
                glintCenter.clamp(0.0, 1.0),
                (glintCenter + 0.18).clamp(0.0, 1.0),
              ];
              final glinting = t > 0 && t < 1;
              return (glinting ? _blend(metal, stops) : base).createShader(
                bounds,
              );
            },
            child: child,
          );
        },
      ),
    );
  }

  /// Metal gradient with a bright glint band inserted at [stops].
  static Gradient _blend(MetalPalette metal, List<double> stops) {
    final c = metal.colors;
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[c[0], c[1], metal.glint, c[3], c[4]],
      stops: <double>[0, stops[0], stops[1], stops[2], 1].fold<List<double>>(
        <double>[],
        (acc, v) {
          acc.add(acc.isEmpty ? v : (v < acc.last ? acc.last : v));
          return acc;
        },
      ),
    );
  }
}

/// Convenience icon painted with [MetallicShimmer].
class MetallicIcon extends StatelessWidget {
  /// Creates a [MetallicIcon].
  const MetallicIcon(this.icon, {super.key, this.size, this.phase = 0});

  /// Icon glyph.
  final IconData icon;

  /// Optional icon size.
  final double? size;

  /// Glint phase offset.
  final double phase;

  @override
  Widget build(BuildContext context) {
    return MetallicShimmer(
      phase: phase,
      child: Icon(icon, size: size, color: AppPalette.white),
    );
  }
}

/// Decorative metal ornament (line – diamond – line) used as a section
/// divider under titles.
class MetallicOrnament extends StatelessWidget {
  /// Creates a [MetallicOrnament].
  const MetallicOrnament({super.key, this.width = 160});

  /// Total ornament width.
  final double width;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: width,
        height: 14,
        child: MetallicShimmer(
          phase: 0.6,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Container(
                  height: 1.6,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: <Color>[AppPalette.glintClear, AppPalette.white],
                    ),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: AppSpacing.sm),
                child: Icon(Icons.diamond_rounded, size: 12, color: AppPalette.white),
              ),
              Expanded(
                child: Container(
                  height: 1.6,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: <Color>[AppPalette.white, AppPalette.glintClear],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Static (non-animated) metal gradient for many small elements such as
/// verse numbers, where a per-item animation would be wasteful.
class MetallicStatic extends StatelessWidget {
  /// Creates a [MetallicStatic].
  const MetallicStatic({super.key, required this.child});

  /// Widget painted with metal.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metal =
        theme.extension<MetalPalette>() ??
        MetalPalette.fromScheme(theme.colorScheme);
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[metal.colors[1], metal.colors[2], metal.colors[3]],
      ).createShader(bounds),
      child: child,
    );
  }
}
