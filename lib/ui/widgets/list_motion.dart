import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../motion.dart';

/// Fades and lifts a list row on entrance with a capped 40 ms stagger.
///
/// The delay is `listStaggerStep * index.clamp(0, listStaggerMaxIndex)`, so
/// rows after the seventh share the longest delay. Reduced motion shows the
/// row immediately without transform or fade.
class ListEntranceItem extends StatelessWidget {
  /// Creates a [ListEntranceItem].
  const ListEntranceItem({required this.index, required this.child, super.key});

  /// Zero-based position of the row in its list.
  final int index;

  /// Row content.
  final Widget child;

  /// Delay applied to a row at [index].
  static Duration delayFor(int index) =>
      AppMotion.listStaggerStep * index.clamp(0, AppMotion.listStaggerMaxIndex);

  @override
  Widget build(BuildContext context) {
    final reduce = AppMotion.reduceMotionOf(context);
    if (reduce) return child;
    final delayMs = delayFor(index).inMilliseconds;
    final totalMs = AppMotion.entranceBase.inMilliseconds + delayMs;
    final start = totalMs == 0 ? 0.0 : delayMs / totalMs;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: totalMs),
      curve: Interval(start, 1, curve: AppMotion.defaultEffectsCurve),
      child: child,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - t)),
          child: child,
        ),
      ),
    );
  }
}

/// Collapses [child] to zero height when [collapsing] turns true and reports
/// [onCollapsed] once the collapse has finished.
///
/// Movement follows the [AppMotion.defaultSpatial] spring (size only, no
/// colour/opacity timing mix). Reduced motion keeps the row height and fades
/// it out over [AppMotion.fastEffectsDuration] instead.
class CollapsibleListItem extends StatefulWidget {
  /// Creates a [CollapsibleListItem].
  const CollapsibleListItem({
    required this.collapsing,
    required this.onCollapsed,
    required this.child,
    super.key,
  });

  /// Whether the row should collapse.
  final bool collapsing;

  /// Invoked once when the collapse animation completes.
  final VoidCallback onCollapsed;

  /// Row content.
  final Widget child;

  @override
  State<CollapsibleListItem> createState() => _CollapsibleListItemState();
}

class _CollapsibleListItemState extends State<CollapsibleListItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  late final Animation<double> _sizeFactor = _ClampedAnimation(_controller);
  bool _reduceMotion = false;
  bool _started = false;
  bool _reported = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_handleStatus);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = AppMotion.reduceMotionOf(context);
    if (widget.collapsing && !_started) {
      _started = true;
      _startCollapse();
    }
  }

  @override
  void didUpdateWidget(covariant CollapsibleListItem oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.collapsing && !oldWidget.collapsing) {
      _started = true;
      _startCollapse();
    } else if (!widget.collapsing && oldWidget.collapsing) {
      _started = false;
      _startExpand();
    }
  }

  void _startCollapse() {
    _reported = false;
    _animateTo(0);
  }

  void _startExpand() {
    _reported = false;
    _animateTo(1);
  }

  void _animateTo(double target) {
    if (_reduceMotion) {
      _controller.animateTo(
        target,
        duration: AppMotion.fastEffectsDuration,
        curve: AppMotion.fastEffectsCurve,
      );
    } else {
      _controller.animateWith(
        SpringSimulation(
          AppMotion.defaultSpatial,
          _controller.value,
          target,
          0,
        ),
      );
    }
  }

  void _handleStatus(AnimationStatus status) {
    final finished =
        status == AnimationStatus.completed ||
        status == AnimationStatus.dismissed;
    if (finished && widget.collapsing && !_reported) {
      _reported = true;
      widget.onCollapsed();
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final progress = _controller.value.clamp(0.0, 1.0);
        final guarded = IgnorePointer(
          ignoring: widget.collapsing,
          child: child,
        );
        if (_reduceMotion) {
          return Opacity(opacity: progress, child: guarded);
        }
        return SizeTransition(
          sizeFactor: _sizeFactor,
          alignment: Alignment.topCenter,
          child: guarded,
        );
      },
      child: widget.child,
    );
  }
}

/// Exposes an unbounded controller as a 0..1 progress animation so the spring
/// overshoot never feeds a negative size factor to [SizeTransition].
class _ClampedAnimation extends Animation<double> {
  _ClampedAnimation(this._parent);

  final Animation<double> _parent;

  @override
  double get value => _parent.value.clamp(0.0, 1.0);

  @override
  AnimationStatus get status => _parent.status;

  @override
  void addListener(VoidCallback listener) => _parent.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      _parent.removeListener(listener);

  @override
  void addStatusListener(AnimationStatusListener listener) =>
      _parent.addStatusListener(listener);

  @override
  void removeStatusListener(AnimationStatusListener listener) =>
      _parent.removeStatusListener(listener);
}
