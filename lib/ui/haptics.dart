import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Semantic haptics wrapper: call sites name the meaning, never the hardware.
///
/// Rules from `skills/tactile-premium-ui/SKILL.md` section 3:
///  * one haptic per committed event, on the commit frame;
///  * a call that arrives less than [minInterval] after the previous one is
///    dropped;
///  * the user setting "Haptic feedback" switches every call off via [enabled].
///
/// Built on Flutter's [HapticFeedback] only; `HapticFeedback.vibrate()` is
/// intentionally never used.
abstract final class AppHaptics {
  /// Global switch for all haptics (user setting, on by default).
  static bool enabled = true;

  /// Minimum gap between two fired haptics; closer calls are dropped.
  static const Duration minInterval = Duration(milliseconds: 50);

  /// Clock used for rate limiting; tests replace it to control time.
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// Test hook: receives the semantic kind of every fired haptic
  /// (`selection`, `tap`, `confirm`, `reject`, `longPress`).
  @visibleForTesting
  static void Function(String kind)? onFired;

  static DateTime? _lastFiredAt;

  /// Forgets the last fired haptic so the next call is never rate-limited.
  @visibleForTesting
  static void reset() {
    _lastFiredAt = null;
  }

  /// Selection tick: keypad keys, chips, tab/segment change, page snap.
  static void selection() => _fire('selection', HapticFeedback.selectionClick);

  /// Light impact: primary buttons, opening a verse, toggling a bookmark.
  static void tap() => _fire('tap', HapticFeedback.lightImpact);

  /// Medium impact: save succeeded, import finished, verse added to a record.
  static void confirm() => _fire('confirm', HapticFeedback.mediumImpact);

  /// Heavy impact: invalid input, failed save, destructive delete.
  static void reject() => _fire('reject', HapticFeedback.heavyImpact);

  /// Heavy impact at the start of a long press (verse menu, drag).
  static void longPress() => _fire('longPress', HapticFeedback.heavyImpact);

  static void _fire(String kind, Future<void> Function() send) {
    if (!enabled) {
      return;
    }
    final now = clock();
    final last = _lastFiredAt;
    if (last != null && now.difference(last) < minInterval) {
      return;
    }
    _lastFiredAt = now;
    onFired?.call(kind);
    unawaited(send());
  }
}

/// The five semantic haptic meanings of `skills/tactile-premium-ui` section 3.
enum HapticKind {
  /// Keypad keys, chips, tab/segment change, page snap.
  selection,

  /// Primary buttons, opening a verse, toggling a bookmark.
  tap,

  /// A save succeeded, an import finished, a verse was added to a record.
  confirm,

  /// Invalid input, a failed save, a destructive delete.
  reject,

  /// The start of a long press (verse menu, drag).
  longPress;

  /// Fires this kind through [AppHaptics] (subject to its rules).
  void fire() {
    switch (this) {
      case HapticKind.selection:
        AppHaptics.selection();
      case HapticKind.tap:
        AppHaptics.tap();
      case HapticKind.confirm:
        AppHaptics.confirm();
      case HapticKind.reject:
        AppHaptics.reject();
      case HapticKind.longPress:
        AppHaptics.longPress();
    }
  }
}

/// Fires a haptic on pointer-down, so presses tick with the finger instead of
/// waiting for the tap to be recognized on pointer-up.
///
/// Wrap a key, chip or button with it and pass the same [enabled] flag as the
/// child: a disabled control stays silent. One press fires exactly one haptic,
/// so the wrapped callbacks must not fire another one for the same commit.
class HapticPress extends StatelessWidget {
  /// Creates a pointer-down haptic wrapper around [child].
  const HapticPress({
    required this.child,
    this.kind = HapticKind.selection,
    this.enabled = true,
    super.key,
  });

  /// The wrapped control.
  final Widget child;

  /// The semantic haptic kind fired on pointer-down.
  final HapticKind kind;

  /// Whether the wrapped control is enabled.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: enabled ? (_) => kind.fire() : null,
      child: child,
    );
  }
}
