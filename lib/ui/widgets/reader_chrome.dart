import 'package:material_ui/material_ui.dart';

import '../../domain/models/app_settings.dart';
import '../app_theme.dart';
import '../motion.dart';
import '../tabular_figures.dart';
import '../typography.dart';
import 'loading_state.dart';
import 'responsive_container.dart';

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
      child: Text(
        text,
        overflow: TextOverflow.ellipsis,
        style: AppTypography.reference(null),
      ),
    );
  }
}

/// Large book/chapter heading at the top of the reader column.
class ReaderLargeHeader extends StatelessWidget {
  /// Creates a [ReaderLargeHeader].
  const ReaderLargeHeader({
    required this.bookName,
    required this.chapter,
    this.fontFamily = ReaderFontFamily.serif,
    this.headerKey = const Key('reader_large_header'),
    super.key,
  });

  /// Localized book title.
  final String bookName;

  /// Chapter number.
  final int chapter;

  /// Typeface for the display-style chapter title.
  final ReaderFontFamily fontFamily;

  /// Key of the header layout; chapter previews pass their own key so they
  /// never duplicate the current chapter's `reader_large_header` key.
  final Key headerKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      key: headerKey,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            bookName,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Глава $chapter',
            style: AppTypography.scripture(
              base: AppTypography.displaySmall,
              family: fontFamily,
              fontSize: 36,
              height: 1.12,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ).copyWith(letterSpacing: -0.5).withTabularFigures,
          ),
          const SizedBox(height: 12),
          Container(
            width: 48,
            height: 4,
            decoration: BoxDecoration(
              color: scheme.outlineVariant,
              borderRadius: AppRadii.smallAll,
            ),
          ),
        ],
      ),
    );
  }
}

/// Thin neutral progress line under the app bar showing chapter position.
class ReaderProgressBar extends StatelessWidget implements PreferredSizeWidget {
  /// Creates a [ReaderProgressBar].
  const ReaderProgressBar({required this.controller, super.key});

  /// Reader scroll controller.
  final ScrollController controller;

  @override
  Size get preferredSize => const Size.fromHeight(4);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      key: const Key('reader_progress_bar'),
      height: 4,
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
                decoration: BoxDecoration(color: scheme.onSurfaceVariant),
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
    final reduceMotion = AppMotion.reduceMotionOf(context);
    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: enabled ? 1 : 0,
              duration: AppMotion.resolveDuration(
                AppMotion.slowEffectsDuration,
                reduceMotion: reduceMotion,
              ),
              curve: AppMotion.resolveCurve(
                AppMotion.slowEffectsCurve,
                reduceMotion: reduceMotion,
              ),
              child: const ColoredBox(
                key: Key('warm_filter_overlay'),
                color: AppPalette.warmReaderFilter,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Skeleton shown while a chapter loads. Mirrors the reader column's
/// geometry (safe-area padding, reading width, large header and verse tiles)
/// and waits for [AppMotion.loadingDelay] so short loads do not flash.
class ReaderSkeleton extends StatelessWidget {
  /// Creates a [ReaderSkeleton].
  const ReaderSkeleton({
    super.key,
    this.maxWidth = 780,
    this.fontSize = 20,
    this.lineHeight = 1.6,
    this.fontFamily = ReaderFontFamily.serif,
  });

  /// Maximum width of the reading column.
  final double maxWidth;

  /// Font size used by the verse text.
  final double fontSize;

  /// Line height multiplier used by the verse text.
  final double lineHeight;

  /// Typeface used by the large chapter header.
  final ReaderFontFamily fontFamily;

  @override
  Widget build(BuildContext context) {
    return DelayedLoading(
      builder: (context) => _ReaderSkeletonBody(
        maxWidth: maxWidth,
        fontSize: fontSize,
        lineHeight: lineHeight,
        fontFamily: fontFamily,
      ),
    );
  }
}

class _ReaderSkeletonBody extends StatelessWidget {
  const _ReaderSkeletonBody({
    required this.maxWidth,
    required this.fontSize,
    required this.lineHeight,
    required this.fontFamily,
  });

  final double maxWidth;
  final double fontSize;
  final double lineHeight;
  final ReaderFontFamily fontFamily;

  static const List<List<double>> _versePatterns = <List<double>>[
    <double>[0.98, 0.9],
    <double>[0.98, 0.94, 0.72],
    <double>[0.98, 0.88],
    <double>[0.98, 0.95, 0.92, 0.6],
    <double>[0.98, 0.9, 0.65],
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final labelLine = skeletonLineHeight(
      context,
      theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );
    final headlineLine = skeletonLineHeight(
      context,
      AppTypography.scripture(
        base: AppTypography.displaySmall,
        family: fontFamily,
        fontSize: 36,
        height: 1.12,
        fontWeight: FontWeight.w700,
      ).copyWith(letterSpacing: -0.5),
    );
    final verseLine = skeletonLineHeight(
      context,
      TextStyle(fontSize: fontSize, height: lineHeight),
    );
    return SingleChildScrollView(
      key: const Key('reader_skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: AppSpacing.reader(bottomInset),
      child: ResponsiveContainer(
        maxWidth: maxWidth,
        child: SkeletonShimmer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xs,
                  AppSpacing.sm,
                  AppSpacing.xs,
                  AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(
                      height: labelLine,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: 0.32,
                          child: SkeletonBox(height: labelLine * 0.55),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: headlineLine,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: 0.55,
                          child: SkeletonBox(height: headlineLine * 0.65),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const SkeletonBox(width: 48, height: 4),
                  ],
                ),
              ),
              for (final pattern in _versePatterns)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          for (final factor in pattern)
                            Padding(
                              padding: EdgeInsets.only(
                                bottom: (verseLine - _barHeight(verseLine))
                                    .clamp(AppSpacing.xs, verseLine),
                              ),
                              child: FractionallySizedBox(
                                widthFactor: factor,
                                alignment: Alignment.centerLeft,
                                child: SkeletonBox(
                                  height: _barHeight(verseLine),
                                ),
                              ),
                            ),
                        ],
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

  static double _barHeight(double line) => (line * 0.5).clamp(12.0, 18.0);
}
