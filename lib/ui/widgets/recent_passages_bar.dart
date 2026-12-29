import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/recent_passage.dart';
import '../app_theme.dart';
import '../haptics.dart';
import '../motion.dart';
import 'expressive_press.dart';

/// Scroll physics that settles a horizontal chip row on its chip edges (D6).
///
/// A drag follows the finger 1:1, then the release velocity is handed to the
/// [AppMotion.defaultSpatial] spring. Releasing past
/// [snapThresholdFraction] of the gap to the next snap commits to it; a fling
/// faster than [flingVelocity] always moves one snap in its direction.
/// With reduced motion the row jumps straight to the resolved snap.
class RecentSnapScrollPhysics extends ScrollPhysics {
  /// Creates snapping physics for [snapOffsets].
  const RecentSnapScrollPhysics({
    super.parent,
    this.snapOffsets = const <double>[0],
    this.reduceMotion = false,
  });

  /// Share of the gap to the next snap after which a release commits to it
  /// (20%).
  static const double snapThresholdFraction = 0.2;

  /// Release speed in logical pixels per second that advances one snap.
  static const double flingVelocity = 250.0;

  static const double _snapEpsilon = 1e-6;
  static const double _mergeEpsilon = 0.5;

  /// Leading offsets of the snap points in content coordinates, ascending.
  final List<double> snapOffsets;

  /// Whether motion is reduced: settle with an instant jump instead of a
  /// spring.
  final bool reduceMotion;

  @override
  RecentSnapScrollPhysics applyTo(ScrollPhysics? ancestor) {
    return RecentSnapScrollPhysics(
      parent: buildParent(ancestor),
      snapOffsets: snapOffsets,
      reduceMotion: reduceMotion,
    );
  }

  @override
  SpringDescription get spring => AppMotion.defaultSpatial;

  @override
  bool shouldUpdate(covariant RecentSnapScrollPhysics old) {
    // Scrollable recreates its position only when this reports a change, so
    // updated snap offsets and reduced-motion switches must be reported here.
    return reduceMotion != old.reduceMotion ||
        !listEquals(snapOffsets, old.snapOffsets) ||
        super.shouldUpdate(old);
  }

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    // Positive offset scrolls towards the start; block dragging past either
    // end so no overscroll stretch fights the snap.
    if (offset > 0 && position.pixels <= position.minScrollExtent) {
      return 0;
    }
    if (offset < 0 && position.pixels >= position.maxScrollExtent) {
      return 0;
    }
    return super.applyPhysicsToUserOffset(position, offset);
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position.pixels < position.minScrollExtent - precisionErrorTolerance ||
        position.pixels > position.maxScrollExtent + precisionErrorTolerance) {
      return super.createBallisticSimulation(position, velocity);
    }
    final offsets = _normalizedOffsets(position);
    if (offsets.length < 2) {
      return null;
    }
    final target = resolveTarget(position.pixels, velocity, offsets);
    if (target == null) {
      return null;
    }
    if ((target - position.pixels).abs() <= toleranceFor(position).distance) {
      return null;
    }
    if (reduceMotion) {
      return _SnapJumpSimulation(target);
    }
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: toleranceFor(position),
    );
  }

  List<double> _normalizedOffsets(ScrollMetrics position) {
    final first = position.minScrollExtent;
    final last = math.max(first, position.maxScrollExtent);
    final sorted = <double>[];
    for (final offset in snapOffsets) {
      sorted.add(offset.clamp(first, last));
    }
    sorted.sort();
    final merged = <double>[];
    for (final value in sorted) {
      if (merged.isEmpty || value - merged.last > _mergeEpsilon) {
        merged.add(value);
      }
    }
    return merged;
  }

  /// Resolves the snap offset for [pixels] and [velocity] within normalized
  /// [offsets]; null when there is nothing to settle on.
  @visibleForTesting
  static double? resolveTarget(
    double pixels,
    double velocity,
    List<double> offsets,
  ) {
    if (offsets.isEmpty) {
      return null;
    }
    // Index of the last snap at or below [pixels] (with float slack).
    var index = 0;
    for (var i = 0; i < offsets.length; i++) {
      if (offsets[i] <= pixels + _snapEpsilon) {
        index = i;
      } else {
        break;
      }
    }
    final lower = offsets[index];
    final atSnap = (pixels - lower).abs() <= _snapEpsilon;
    if (atSnap) {
      if (velocity >= flingVelocity && index + 1 < offsets.length) {
        return offsets[index + 1];
      }
      if (velocity <= -flingVelocity && index > 0) {
        return offsets[index - 1];
      }
      return lower;
    }
    if (index + 1 >= offsets.length) {
      return lower;
    }
    final upper = offsets[index + 1];
    if (velocity >= flingVelocity) {
      return upper;
    }
    if (velocity <= -flingVelocity) {
      return lower;
    }
    final gap = upper - lower;
    if (gap <= 0) {
      return lower;
    }
    final progress = (pixels - lower) / gap;
    return progress >= snapThresholdFraction ? upper : lower;
  }
}

/// Reduced-motion settle: lands on [target] without movement animation.
class _SnapJumpSimulation extends Simulation {
  _SnapJumpSimulation(this.target);

  final double target;

  @override
  double x(double time) => target;

  @override
  double dx(double time) => 0;

  @override
  bool isDone(double time) => true;
}

/// Edge fade mask for a horizontally clipped chip row (D6).
///
/// The mask is a [ShaderMask] with [BlendMode.dstIn]: content stays opaque in
/// the middle and fades to transparent over [fadeWidth] at each edge reported
/// as clipped by [leading] / [trailing]. The mask is always present (an
/// identity gradient when nothing is clipped) so scrolling never remounts the
/// list below.
class RecentChipsFade extends StatelessWidget {
  /// Creates an edge fade mask around [child].
  const RecentChipsFade({
    required this.leading,
    required this.trailing,
    required this.fadeWidth,
    required this.child,
    super.key,
  });

  /// Whether content is clipped at the leading edge.
  final bool leading;

  /// Whether content is clipped at the trailing edge.
  final bool trailing;

  /// Width of the fade in logical pixels.
  final double fadeWidth;

  /// The clipped content, usually the horizontal scroll view.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (Rect bounds) =>
          _gradient(bounds.width).createShader(bounds),
      child: child,
    );
  }

  LinearGradient _gradient(double width) {
    const clear = AppPalette.transparent;
    const solid = AppPalette.white;
    final fade = width > 0 ? (fadeWidth / width).clamp(0.0, 0.5) : 0.0;
    if (fade <= 0 || (!leading && !trailing)) {
      return const LinearGradient(
        colors: <Color>[solid, solid],
        stops: <double>[0, 1],
      );
    }
    if (leading && trailing) {
      if (fade >= 0.5) {
        return const LinearGradient(
          colors: <Color>[clear, solid, clear],
          stops: <double>[0, 0.5, 1],
        );
      }
      return LinearGradient(
        colors: const <Color>[clear, solid, solid, clear],
        stops: <double>[0, fade, 1 - fade, 1],
      );
    }
    if (leading) {
      return LinearGradient(
        colors: const <Color>[clear, solid, solid],
        stops: <double>[0, fade, 1],
      );
    }
    return LinearGradient(
      colors: const <Color>[solid, solid, clear],
      stops: <double>[0, 1 - fade, 1],
    );
  }
}

/// Recent passage shortcuts shown above the home input (D6, E3, G2).
///
/// When [showLatest] is true (default) the latest passage is a tonal-filled
/// accent button and up to four older passages follow as outlined chips. With
/// [showLatest] false the newest passage is skipped — the mobile home
/// last-read card already opens it — and up to four older passages render as
/// outlined chips under the same `recent_chip_*` keys. The visible pill of
/// every item is [chipHeight] (40 dp) tall inside a [height] (48 dp) tap
/// target, so the row reads calmer while every chip keeps the 48 dp Android
/// touch target. The row scrolls horizontally with [endPadding] after the last
/// chip, fades its clipped edges with [RecentChipsFade] and settles on chip
/// edges with [RecentSnapScrollPhysics]; each committed snap fires one
/// selection haptic.
class RecentPassagesBar extends StatefulWidget {
  /// Creates a recent passages bar.
  const RecentPassagesBar({
    required this.recentPassages,
    required this.formatLabel,
    required this.onOpenRecent,
    this.showLatest = true,
    super.key,
  });

  /// Height of the bar and of every chip's tap target (48 dp).
  static const double height = 48;

  /// Visual height of the latest button and every chip (40 dp).
  ///
  /// The remaining [height] - [chipHeight] is split above and below the pill
  /// as a padded tap target ([MaterialTapTargetSize.padded]), so the pill
  /// looks lighter without shrinking the touch area below 48 dp.
  static const double chipHeight = 40;

  /// Width of the fade at a clipped edge.
  static const double fadeWidth = AppSpacing.xxl;

  /// Space reserved after the last chip so it never sits flush with the edge.
  static const double endPadding = AppSpacing.lg;

  /// Recent passages, newest first. The first entry becomes the latest button
  /// when [showLatest] is true, and is always skipped for the older chips.
  final List<RecentPassage> recentPassages;

  /// Formats one recent passage into its chip label.
  final String Function(RecentPassage) formatLabel;

  /// Called with the selected recent passage; null disables the controls.
  final ValueChanged<RecentPassage>? onOpenRecent;

  /// Whether the newest passage is rendered as the leading accent button
  /// («Последнее»). When false only older passages render; if there are none
  /// the bar takes no space.
  final bool showLatest;

  @override
  State<RecentPassagesBar> createState() => _RecentPassagesBarState();
}

class _RecentPassagesBarState extends State<RecentPassagesBar> {
  static const int _maxChips = 4;
  static const double _edgeTolerance = 0.5;
  static const double _measureMergeEpsilon = 0.5;

  final ScrollController _controller = ScrollController();
  final GlobalKey _rowKey = GlobalKey(debugLabel: 'recent_chips_row');
  final List<GlobalKey> _itemKeys = <GlobalKey>[];

  List<double> _snapOffsets = const <double>[0];
  RecentSnapScrollPhysics? _physics;
  List<double> _physicsOffsets = const <double>[0];
  bool _physicsReduceMotion = false;
  bool _measureScheduled = false;
  int? _dragStartSnapIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  GlobalKey _itemKey(int slot) {
    while (_itemKeys.length <= slot) {
      _itemKeys.add(
        GlobalKey(debugLabel: 'recent_chip_slot_${_itemKeys.length}'),
      );
    }
    return _itemKeys[slot];
  }

  @override
  Widget build(BuildContext context) {
    final showLatest = widget.showLatest;
    final latest = showLatest ? widget.recentPassages.first : null;
    final rest = widget.recentPassages
        .skip(1)
        .take(_maxChips)
        .toList(growable: false);
    if (latest == null && rest.isEmpty) {
      return const SizedBox.shrink();
    }
    final latestLabel = latest == null ? null : widget.formatLabel(latest);
    final enabled = widget.onOpenRecent != null;
    final reduceMotion = AppMotion.reduceMotionOf(context);
    final colorScheme = Theme.of(context).colorScheme;

    final items = <Widget>[
      if (latest != null)
        KeyedSubtree(
          key: _itemKey(0),
          child: Semantics(
            button: true,
            label: 'Вернуться к последнему месту $latestLabel',
            child: HapticPress(
              kind: HapticKind.tap,
              enabled: enabled,
              child: ExpressivePress(
                pressedScale: ExpressivePress.cardScale,
                enabled: enabled,
                child: FilledButton.tonalIcon(
                  key: const Key('last_opened_button'),
                  onPressed: enabled
                      ? () => widget.onOpenRecent!(latest)
                      : null,
                  style: ButtonStyle(
                    minimumSize: const WidgetStatePropertyAll<Size>(
                      Size(48, RecentPassagesBar.chipHeight),
                    ),
                    padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
                      EdgeInsets.symmetric(horizontal: AppSpacing.md),
                    ),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    visualDensity: VisualDensity.standard,
                    backgroundColor: WidgetStateProperty.resolveWith<Color>((
                      Set<WidgetState> states,
                    ) {
                      if (states.contains(WidgetState.disabled)) {
                        return colorScheme.onSurface.withValues(alpha: 0.12);
                      }
                      return colorScheme.primaryContainer;
                    }),
                    foregroundColor: WidgetStateProperty.resolveWith<Color>((
                      Set<WidgetState> states,
                    ) {
                      if (states.contains(WidgetState.disabled)) {
                        return colorScheme.onSurface.withValues(alpha: 0.38);
                      }
                      return colorScheme.onPrimaryContainer;
                    }),
                  ),
                  icon: const Icon(Icons.history_rounded, size: 18),
                  label: Text('Последнее: $latestLabel'),
                ),
              ),
            ),
          ),
        ),
    ];
    final firstChipSlot = latest == null ? 0 : 1;
    for (var i = 0; i < rest.length; i++) {
      final item = rest[i];
      final label = widget.formatLabel(item);
      if (items.isNotEmpty) {
        items.add(const SizedBox(width: AppSpacing.sm));
      }
      items.add(
        KeyedSubtree(
          key: _itemKey(i + firstChipSlot),
          child: HapticPress(
            kind: HapticKind.selection,
            enabled: enabled,
            child: ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              enabled: enabled,
              child: OutlinedButton(
                key: Key('recent_chip_$i'),
                onPressed: enabled ? () => widget.onOpenRecent!(item) : null,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, RecentPassagesBar.chipHeight),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  tapTargetSize: MaterialTapTargetSize.padded,
                  visualDensity: VisualDensity.standard,
                ),
                child: Text(label),
              ),
            ),
          ),
        ),
      );
    }

    _scheduleMeasure();

    final scrollView = ListView(
      key: const Key('recent_chips_list'),
      controller: _controller,
      physics: _physicsFor(reduceMotion),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsetsDirectional.only(
        end: RecentPassagesBar.endPadding,
      ),
      children: <Widget>[
        Row(
          key: _rowKey,
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: items,
        ),
      ],
    );

    return SizedBox(
      height: RecentPassagesBar.height,
      child: NotificationListener<Notification>(
        onNotification: _handleNotification,
        child: AnimatedBuilder(
          animation: _controller,
          child: scrollView,
          builder: (context, child) {
            final edges = _clippedEdges();
            return RecentChipsFade(
              key: const Key('recent_chips_fade'),
              leading: edges.leading,
              trailing: edges.trailing,
              fadeWidth: RecentPassagesBar.fadeWidth,
              child: child!,
            );
          },
        ),
      ),
    );
  }

  RecentSnapScrollPhysics _physicsFor(bool reduceMotion) {
    final cached = _physics;
    if (cached != null &&
        _physicsReduceMotion == reduceMotion &&
        listEquals(_physicsOffsets, _snapOffsets)) {
      return cached;
    }
    _physicsReduceMotion = reduceMotion;
    _physicsOffsets = _snapOffsets;
    final physics = RecentSnapScrollPhysics(
      snapOffsets: _snapOffsets,
      reduceMotion: reduceMotion,
    );
    _physics = physics;
    return physics;
  }

  ({bool leading, bool trailing}) _clippedEdges() {
    if (!_controller.hasClients) {
      return (leading: false, trailing: false);
    }
    final position = _controller.position;
    if (!position.hasContentDimensions || !position.hasViewportDimension) {
      return (leading: false, trailing: false);
    }
    final maxExtent = position.maxScrollExtent;
    if (maxExtent <= 0) {
      return (leading: false, trailing: false);
    }
    final pixels = position.pixels;
    return (
      leading: pixels > _edgeTolerance,
      trailing: pixels < maxExtent - _edgeTolerance,
    );
  }

  void _scheduleMeasure() {
    if (_measureScheduled) {
      return;
    }
    _measureScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureScheduled = false;
      if (!mounted) {
        return;
      }
      _measureSnapOffsets();
    });
  }

  void _measureSnapOffsets() {
    if (!_controller.hasClients) {
      return;
    }
    final position = _controller.position;
    if (!position.hasContentDimensions || !position.hasViewportDimension) {
      return;
    }
    final rowBox = _rowKey.currentContext?.findRenderObject();
    if (rowBox is! RenderBox || !rowBox.hasSize) {
      return;
    }
    final minExtent = position.minScrollExtent;
    final maxExtent = math.max(minExtent, position.maxScrollExtent);
    final measured = <double>[minExtent];
    for (final key in _itemKeys) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.hasSize) {
        continue;
      }
      final dx = box.localToGlobal(Offset.zero, ancestor: rowBox).dx;
      measured.add(dx.clamp(minExtent, maxExtent));
    }
    measured.add(maxExtent);
    measured.sort();
    final merged = <double>[measured.first];
    for (final value in measured.skip(1)) {
      if (value - merged.last > _measureMergeEpsilon) {
        merged.add(value);
      }
    }
    if (listEquals(merged, _snapOffsets)) {
      return;
    }
    setState(() {
      _snapOffsets = List<double>.unmodifiable(merged);
    });
  }

  bool _handleNotification(Notification notification) {
    if (notification is ScrollMetricsNotification) {
      if (notification.depth == 0 && mounted) {
        // Viewport or content size changed without a scroll (rotation, label
        // change): rebuild to refresh the fades, then re-measure the snaps.
        setState(() {});
      }
      return false;
    }
    if (notification is! ScrollNotification || notification.depth != 0) {
      return false;
    }
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _dragStartSnapIndex = _snapIndexAt(notification.metrics.pixels);
    } else if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        _dragStartSnapIndex == null) {
      // A drag that interrupted a settle has no start notification.
      _dragStartSnapIndex = _snapIndexAt(notification.metrics.pixels);
    } else if (notification is ScrollEndNotification) {
      final startIndex = _dragStartSnapIndex;
      _dragStartSnapIndex = null;
      if (startIndex == null) {
        return false;
      }
      final endIndex = _snapIndexAt(notification.metrics.pixels);
      if (endIndex != null && endIndex != startIndex) {
        AppHaptics.selection();
      }
    }
    return false;
  }

  int? _snapIndexAt(double pixels) {
    if (_snapOffsets.length < 2) {
      return null;
    }
    var bestIndex = 0;
    var bestDistance = (pixels - _snapOffsets.first).abs();
    for (var i = 1; i < _snapOffsets.length; i++) {
      final distance = (pixels - _snapOffsets[i]).abs();
      if (distance < bestDistance) {
        bestDistance = distance;
        bestIndex = i;
      }
    }
    return bestIndex;
  }
}
