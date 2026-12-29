import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';

import '../haptics.dart';
import '../motion.dart';

/// Swipe-to-commit row (F21): follows a leftward (end-to-start) drag, ticks
/// the selection haptic once when the commit threshold is crossed, and hands
/// the release velocity to the [AppMotion.defaultSpatial] settle spring.
///
/// Releasing past the threshold commits: the row leaves the screen on the
/// defaultSpatial spring with the gesture velocity and then calls
/// [onDismissed]. Releasing below the threshold springs the row back to rest.
/// When [onConfirmDismiss] is set, the decision is asked after the release
/// and a declined confirmation springs the row back.
///
/// Reduced motion drops the movement and bounce: the row stays in place and,
/// when the commit goes through, fades out on [AppMotion.fastEffects].
class AppSwipeAction extends StatefulWidget {
  /// Creates a swipe-to-commit row.
  const AppSwipeAction({
    required this.child,
    required this.background,
    required this.onDismissed,
    this.onConfirmDismiss,
    this.thresholdFraction = defaultThresholdFraction,
    super.key,
  });

  /// Share of the row width that must be swiped away to commit (40%).
  static const double defaultThresholdFraction = 0.4;

  /// Row content that follows the finger.
  final Widget child;

  /// Surface revealed behind the row once it starts moving.
  final Widget background;

  /// Called after the row has left the screen (or faded out with reduced
  /// motion).
  final VoidCallback onDismissed;

  /// Optional confirmation asked on release past the threshold; declining it
  /// springs the row back.
  final Future<bool> Function()? onConfirmDismiss;

  /// Share of the row width that must be swiped away to commit.
  final double thresholdFraction;

  @override
  State<AppSwipeAction> createState() => _AppSwipeActionState();
}

class _AppSwipeActionState extends State<AppSwipeAction>
    with TickerProviderStateMixin {
  late final AnimationController _move = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final AnimationController _fade = AnimationController(
    vsync: this,
    value: 1,
    duration: AppMotion.fastEffectsDuration,
  );

  double _width = 0;

  /// Distance dragged away under reduced motion, where the row does not move.
  double _dragOffset = 0;
  bool _dragging = false;

  /// Whether the haptic already ticked for the current past-threshold
  /// excursion of the active drag.
  bool _armed = false;

  /// A confirmation or a commit settle is in flight; new drags are ignored.
  bool _busy = false;
  bool _reduceMotion = false;

  double get _threshold => _width * widget.thresholdFraction;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = AppMotion.reduceMotionOf(context);
  }

  @override
  void dispose() {
    _move.dispose();
    _fade.dispose();
    super.dispose();
  }

  void _handleDragStart(DragStartDetails details) {
    if (_busy) {
      return;
    }
    _move.stop();
    _dragging = true;
    _armed = false;
    _dragOffset = 0;
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_dragging || _busy || _width <= 0) {
      return;
    }
    final delta = details.primaryDelta ?? 0;
    final double travelled;
    if (_reduceMotion) {
      _dragOffset = (_dragOffset - delta).clamp(0.0, _width);
      travelled = _dragOffset;
    } else {
      final next = (_move.value + delta).clamp(-_width, 0.0);
      _move.value = next;
      travelled = -next;
    }
    _trackThreshold(travelled);
  }

  void _trackThreshold(double travelled) {
    final past = travelled >= _threshold;
    if (past && !_armed) {
      _armed = true;
      AppHaptics.selection();
    } else if (!past && _armed) {
      _armed = false;
    }
  }

  Future<void> _handleDragEnd(DragEndDetails details) async {
    if (!_dragging || _busy) {
      return;
    }
    _dragging = false;
    final velocity = details.primaryVelocity ?? 0;
    final travelled = _reduceMotion ? _dragOffset : -_move.value;
    if (travelled < _threshold) {
      _armed = false;
      _dragOffset = 0;
      if (!_reduceMotion && _move.value != 0) {
        await _settle(0, velocity);
      }
      return;
    }

    _busy = true;
    final confirm = widget.onConfirmDismiss;
    if (confirm != null) {
      final confirmed = await confirm();
      if (!mounted) {
        return;
      }
      if (!confirmed) {
        _busy = false;
        _armed = false;
        _dragOffset = 0;
        if (!_reduceMotion && _move.value != 0) {
          await _settle(0, velocity);
        }
        return;
      }
    }

    if (_reduceMotion) {
      await _fadeOut();
      if (!mounted) {
        return;
      }
      widget.onDismissed();
      return;
    }

    final settled = await _settle(-_width, velocity);
    if (settled && mounted) {
      widget.onDismissed();
    }
  }

  void _handleDragCancel() {
    if (!_dragging) {
      return;
    }
    _dragging = false;
    _armed = false;
    _dragOffset = 0;
    if (!_reduceMotion && _move.value != 0) {
      unawaited(_settle(0, 0));
    }
  }

  /// Runs the defaultSpatial spring to [target] with the gesture [velocity].
  ///
  /// Returns true when the spring settled, false when a new drag or dispose
  /// interrupted it.
  Future<bool> _settle(double target, double velocity) async {
    try {
      await _move
          .animateWith(
            SpringSimulation(
              AppMotion.defaultSpatial,
              _move.value,
              target,
              velocity,
            ),
          )
          .orCancel;
      return true;
    } on TickerCanceled {
      return false;
    }
  }

  Future<void> _fadeOut() async {
    try {
      await _fade
          .animateTo(
            0,
            duration: AppMotion.fastEffectsDuration,
            curve: AppMotion.fastEffectsCurve,
          )
          .orCancel;
    } on TickerCanceled {
      // Disposed mid-fade.
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = AppMotion.reduceMotionOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth.isFinite ? constraints.maxWidth : 0;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: _handleDragStart,
          onHorizontalDragUpdate: _handleDragUpdate,
          onHorizontalDragEnd: _handleDragEnd,
          onHorizontalDragCancel: _handleDragCancel,
          child: AnimatedBuilder(
            animation: Listenable.merge(<Listenable>[_move, _fade]),
            child: widget.child,
            builder: (context, child) {
              final dx = reduceMotion ? 0.0 : _move.value.clamp(-_width, 0.0);
              final revealing = dx < -0.5;
              Widget content = child!;
              if (dx != 0.0) {
                content = Transform.translate(
                  offset: Offset(dx, 0),
                  child: content,
                );
              }
              final opacity = _fade.value.clamp(0.0, 1.0);
              if (opacity < 1.0) {
                content = Opacity(opacity: opacity, child: content);
              }
              return ClipRect(
                child: Stack(
                  children: <Widget>[
                    if (revealing) Positioned.fill(child: widget.background),
                    content,
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}
