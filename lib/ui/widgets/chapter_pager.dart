import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../haptics.dart';
import '../motion.dart';

/// Scroll physics for [ChapterPager].
///
/// The page follows the finger 1:1, then the release velocity is handed to
/// the [AppMotion.slowSpatial] settle spring. A page turns when the drag has
/// passed [snapThresholdFraction] of the viewport width or when the release
/// velocity towards the neighbour exceeds [flingVelocity]. Dragging towards a
/// missing neighbour is blocked, and a fling back towards the current page
/// cancels a pending turn.
class ChapterPageScrollPhysics extends ScrollPhysics {
  /// Creates chapter pager physics.
  const ChapterPageScrollPhysics({
    super.parent,
    this.canGoPrevious = true,
    this.canGoNext = true,
  });

  /// Page index of the current chapter inside the three-page viewport.
  static const double centerPage = 1.0;

  /// Share of the page width after which releasing commits the turn (20%).
  static const double snapThresholdFraction = 0.2;

  /// Release speed in logical pixels per second that commits a turn.
  static const double flingVelocity = 250.0;

  /// Whether a previous chapter exists to the left of the current one.
  final bool canGoPrevious;

  /// Whether a next chapter exists to the right of the current one.
  final bool canGoNext;

  @override
  ChapterPageScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return ChapterPageScrollPhysics(
      parent: buildParent(ancestor),
      canGoPrevious: canGoPrevious,
      canGoNext: canGoNext,
    );
  }

  @override
  SpringDescription get spring => AppMotion.slowSpatial;

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    if (offset > 0 && !canGoPrevious) {
      return 0;
    }
    if (offset < 0 && !canGoNext) {
      return 0;
    }
    return super.applyPhysicsToUserOffset(position, offset);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final width = position.viewportDimension;
    if (width <= 0) {
      return null;
    }
    final page = position.pixels / width;
    final targetPage = _targetPage(page, velocity);
    final targetPixels = targetPage * width;
    if ((targetPixels - position.pixels).abs() <= precisionErrorTolerance) {
      return null;
    }
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      targetPixels,
      velocity,
      tolerance: toleranceFor(position),
    );
  }

  double _targetPage(double page, double velocity) {
    const epsilon = 1e-6;
    if (page > centerPage + epsilon) {
      final progress = page - centerPage;
      if (velocity >= flingVelocity && canGoNext) {
        return centerPage + 1;
      }
      if (velocity <= -flingVelocity) {
        return centerPage;
      }
      if (canGoNext && progress >= snapThresholdFraction) {
        return centerPage + 1;
      }
      return centerPage;
    }
    if (page < centerPage - epsilon) {
      final progress = centerPage - page;
      if (velocity <= -flingVelocity && canGoPrevious) {
        return centerPage - 1;
      }
      if (velocity >= flingVelocity) {
        return centerPage;
      }
      if (canGoPrevious && progress >= snapThresholdFraction) {
        return centerPage - 1;
      }
      return centerPage;
    }
    if (velocity >= flingVelocity && canGoNext) {
      return centerPage + 1;
    }
    if (velocity <= -flingVelocity && canGoPrevious) {
      return centerPage - 1;
    }
    return centerPage;
  }
}

/// Three-page horizontal chapter pager (F22).
///
/// Shows [currentPage] in the middle with optional [previousPage] and
/// [nextPage] previews on either side. The page follows the finger and
/// settles with the [AppMotion.slowSpatial] spring; when a turn commits the
/// pager fires one selection haptic and calls [onPreviousChapter] or
/// [onNextChapter]. When a swipe falls below the thresholds the pager springs
/// back to [currentPage] without calling anything.
///
/// Give the pager a new key whenever the chapter changes so a committed turn
/// starts with a fresh controller centred on the new chapter. If the parent
/// does not change the chapter after the callback, the pager returns to the
/// centre without animation.
///
/// Reduced motion drops the page movement: the content stays in place and a
/// release past the same thresholds commits directly with one selection
/// haptic.
class ChapterPager extends StatefulWidget {
  /// Creates a chapter pager.
  const ChapterPager({
    required this.currentPage,
    this.previousPage,
    this.nextPage,
    this.onPreviousChapter,
    this.onNextChapter,
    this.scrollEnabled = true,
    super.key,
  });

  /// Page showing the current chapter.
  final Widget currentPage;

  /// Optional preview of the previous chapter, left of [currentPage].
  final Widget? previousPage;

  /// Optional preview of the next chapter, right of [currentPage].
  final Widget? nextPage;

  /// Called once when a swipe settles on the previous chapter.
  final VoidCallback? onPreviousChapter;

  /// Called once when a swipe settles on the next chapter.
  final VoidCallback? onNextChapter;

  /// Whether horizontal swipes may turn the page (false while another
  /// gesture, such as two-finger selection, owns the pointers).
  final bool scrollEnabled;

  @override
  State<ChapterPager> createState() => _ChapterPagerState();
}

class _ChapterPagerState extends State<ChapterPager> {
  static const int _center = 1;

  late final PageController _controller;
  bool _turnCommitted = false;
  double _reducedDragDx = 0;

  @override
  void initState() {
    super.initState();
    _controller = PageController(
      initialPage: _center,
      keepPage: false,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _handleNotification(ScrollNotification notification) {
    if (notification.depth != 0) {
      return false;
    }
    if (notification is! ScrollEndNotification) {
      return false;
    }
    final metrics = notification.metrics;
    if (metrics.axis != Axis.horizontal || metrics is! PageMetrics) {
      return false;
    }
    final page = metrics.page;
    if (page == null) {
      return false;
    }
    final settled = page.round();
    if (settled == _center) {
      _turnCommitted = false;
      return false;
    }
    _commitTurn(settled < _center ? -1 : 1);
    return false;
  }

  void _commitTurn(int direction) {
    if (_turnCommitted) {
      return;
    }
    final callback = direction < 0
        ? widget.onPreviousChapter
        : widget.onNextChapter;
    if (callback == null) {
      return;
    }
    _turnCommitted = true;
    AppHaptics.selection();
    callback();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_turnCommitted) {
        return;
      }
      // The parent kept the same chapter (for example a stub in tests):
      // bring the pager back to the current chapter without animation.
      if (_controller.hasClients) {
        _controller.jumpToPage(_center);
      }
      _turnCommitted = false;
    });
  }

  void _handleReducedDragEnd(DragEndDetails details, double width) {
    final velocity = details.primaryVelocity ?? 0;
    final threshold = width * ChapterPageScrollPhysics.snapThresholdFraction;
    const fling = ChapterPageScrollPhysics.flingVelocity;
    if (velocity <= -fling || _reducedDragDx <= -threshold) {
      _commitReducedTurn(1);
    } else if (velocity >= fling || _reducedDragDx >= threshold) {
      _commitReducedTurn(-1);
    }
  }

  void _commitReducedTurn(int direction) {
    final callback = direction < 0
        ? widget.onPreviousChapter
        : widget.onNextChapter;
    if (callback == null) {
      return;
    }
    AppHaptics.selection();
    callback();
  }

  @override
  Widget build(BuildContext context) {
    if (AppMotion.reduceMotionOf(context)) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : MediaQuery.sizeOf(context).width;
          final enabled = widget.scrollEnabled;
          final content = GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: enabled
                ? (_) => _reducedDragDx = 0
                : null,
            onHorizontalDragUpdate: enabled
                ? (details) => _reducedDragDx += details.delta.dx
                : null,
            onHorizontalDragEnd: enabled
                ? (details) => _handleReducedDragEnd(details, width)
                : null,
            child: widget.currentPage,
          );
          // Without pages there is no viewport to expand the content, so
          // claim the same area the PageView would take.
          if (constraints.hasBoundedWidth && constraints.hasBoundedHeight) {
            return SizedBox.expand(child: content);
          }
          return content;
        },
      );
    }

    final physics = widget.scrollEnabled
        ? ChapterPageScrollPhysics(
            canGoPrevious: widget.onPreviousChapter != null,
            canGoNext: widget.onNextChapter != null,
          )
        : const NeverScrollableScrollPhysics();

    return NotificationListener<ScrollNotification>(
      onNotification: _handleNotification,
      child: PageView(
        controller: _controller,
        physics: physics,
        pageSnapping: false,
        // 'down' applies the touch slop to the page immediately, so the page
        // follows the finger without a slop-sized lag.
        dragStartBehavior: DragStartBehavior.down,
        children: <Widget>[
          widget.previousPage ?? const SizedBox.shrink(),
          KeyedSubtree(
            key: const ValueKey<String>('chapter_pager_current'),
            child: widget.currentPage,
          ),
          widget.nextPage ?? const SizedBox.shrink(),
        ],
      ),
    );
  }
}
