import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'metallic_shimmer.dart';

/// Scroll offset after which the large chapter header has left the screen and
/// the compact app-bar title fades in.
const double kReaderLargeHeaderExtent = 72;

double _offsetOf(ScrollController controller) =>
    controller.hasClients &&
        controller.positions.length == 1 &&
        controller.position.hasPixels
    ? controller.offset
    : 0;

/// App-bar title that fades and slides in once the large header scrolls away
/// (collapsing-toolbar pattern of Google Keep / Apple Books).
class ReaderCollapsingTitle extends StatelessWidget {
  /// Creates a [ReaderCollapsingTitle].
  const ReaderCollapsingTitle({
    required this.controller,
    required this.text,
    super.key,
  });

  /// Reader scroll controller.
  final ScrollController controller;

  /// Compact title, e.g. «Бытие 1».
  final String text;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, child) {
        final t = (_offsetOf(controller) / kReaderLargeHeaderExtent).clamp(
          0.0,
          1.0,
        );
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - t)),
            child: child,
          ),
        );
      },
      child: Text(text, overflow: TextOverflow.ellipsis),
    );
  }
}

/// Large book/chapter heading at the top of the reader column.
class ReaderLargeHeader extends StatelessWidget {
  /// Creates a [ReaderLargeHeader].
  const ReaderLargeHeader({
    required this.bookName,
    required this.chapter,
    super.key,
  });

  /// Localized book title.
  final String bookName;

  /// Chapter number.
  final int chapter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metal = theme.extension<MetalPalette>();
    final scheme = theme.colorScheme;
    return Padding(
      key: const Key('reader_large_header'),
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            bookName.toUpperCase(),
            style: theme.textTheme.labelLarge?.copyWith(
              letterSpacing: 2.2,
              fontWeight: FontWeight.w700,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Глава $chapter',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: 56,
            height: 3,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              gradient: LinearGradient(
                colors:
                    metal?.colors ?? <Color>[scheme.primary, scheme.tertiary],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Thin metallic progress line under the app bar showing chapter position.
class ReaderProgressBar extends StatelessWidget implements PreferredSizeWidget {
  /// Creates a [ReaderProgressBar].
  const ReaderProgressBar({required this.controller, super.key});

  /// Reader scroll controller.
  final ScrollController controller;

  @override
  Size get preferredSize => const Size.fromHeight(3);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metal = theme.extension<MetalPalette>();
    final colors =
        metal?.colors ??
        <Color>[theme.colorScheme.primary, theme.colorScheme.tertiary];
    return SizedBox(
      key: const Key('reader_progress_bar'),
      height: 3,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          var progress = 0.0;
          if (controller.hasClients &&
              controller.positions.length == 1 &&
              controller.position.hasContentDimensions) {
            final max = controller.position.maxScrollExtent;
            progress = max <= 0
                ? 1.0
                : (controller.offset / max).clamp(0.0, 1.0).toDouble();
          }
          return Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: progress,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: colors),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Warm amber tint for evening reading; ignores touches.
class WarmFilterOverlay extends StatelessWidget {
  /// Creates a [WarmFilterOverlay].
  const WarmFilterOverlay({
    required this.enabled,
    required this.child,
    super.key,
  });

  /// Whether the tint is shown.
  final bool enabled;

  /// Underlying content.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: enabled ? 1 : 0,
              duration: const Duration(milliseconds: 400),
              child: const ColoredBox(
                key: Key('warm_filter_overlay'),
                color: Color(0x26FF9A3C),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Shimmering placeholder lines shown while a chapter loads (skeleton
/// pattern of YouTube / Google Drive).
class ReaderSkeleton extends StatefulWidget {
  /// Creates a [ReaderSkeleton].
  const ReaderSkeleton({super.key});

  @override
  State<ReaderSkeleton> createState() => _ReaderSkeletonState();
}

class _ReaderSkeletonState extends State<ReaderSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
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
    final base = scheme.surfaceContainerHighest;
    final glint = scheme.surfaceContainerLow;
    const widths = <double>[0.4, 0.95, 0.9, 0.97, 0.6, 0.92, 0.88, 0.75];
    return Padding(
      key: const Key('reader_skeleton'),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final x = _controller.value * 3 - 1;
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment(x - 1, 0),
              end: Alignment(x + 1, 0),
              colors: <Color>[base, glint, base],
            ).createShader(rect),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (var i = 0; i < widths.length; i++)
                  Padding(
                    padding: EdgeInsets.only(bottom: i == 0 ? 22 : 14),
                    child: FractionallySizedBox(
                      widthFactor: widths[i],
                      child: Container(
                        height: i == 0 ? 26 : 14,
                        decoration: BoxDecoration(
                          color: base,
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
