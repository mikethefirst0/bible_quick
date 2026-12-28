import 'package:flutter/services.dart' show PredictiveBackEvent;
import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Shared page transition for the whole app: the incoming page fades in on
/// defaultEffects and slides up 24 dp on defaultSpatial. Predictive back on
/// Android is kept: a back gesture drives the same animation with the finger.
/// With reduced motion only a short fastEffects fade plays.
///
/// It extends [PredictiveBackPageTransitionsBuilder] so the Android entry in
/// [appPageTransitionsTheme] is a predictive back page transitions builder,
/// while the visuals stay the app's own (the stock shared-element preview is
/// replaced by [AppPageTransition], which handles `PredictiveBackEvent`
/// itself).
///
/// Used through [appPageTransitionsTheme] (MaterialPageRoute) and by
/// `FastPageRoute` / `RevealPageRoute` for every other screen.
class AppPageTransitionsBuilder extends PredictiveBackPageTransitionsBuilder {
  /// Creates the shared app page transition builder.
  const AppPageTransitionsBuilder();

  /// Upward slide distance of the incoming page, logical pixels.
  static const double slideUpDistance = 24;

  @override
  Duration get transitionDuration => AppMotion.pageTransitionDuration;

  @override
  Duration get reverseTransitionDuration =>
      AppMotion.pageReverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return AppPageTransition(route: route, animation: animation, child: child);
  }
}

/// The one [PageTransitionsTheme] shared by every app theme and platform.
const PageTransitionsTheme appPageTransitionsTheme = PageTransitionsTheme(
  builders: <TargetPlatform, PageTransitionsBuilder>{
    TargetPlatform.android: AppPageTransitionsBuilder(),
    TargetPlatform.iOS: AppPageTransitionsBuilder(),
    TargetPlatform.linux: AppPageTransitionsBuilder(),
    TargetPlatform.macOS: AppPageTransitionsBuilder(),
    TargetPlatform.windows: AppPageTransitionsBuilder(),
    TargetPlatform.fuchsia: AppPageTransitionsBuilder(),
  },
);

/// Incoming page transition: fade on defaultEffects, 24 dp slide-up on
/// defaultSpatial. With reduced motion only a fastEffects fade is kept.
///
/// The widget is also the route's predictive back observer: while the route is
/// current it claims Android back gestures and drives the route animation with
/// the finger, so a custom transition still supports predictive back.
class AppPageTransition extends StatefulWidget {
  /// Creates an [AppPageTransition] for [route].
  const AppPageTransition({
    super.key,
    required this.route,
    required this.animation,
    required this.child,
  });

  /// Route whose transition and predictive back gesture this widget drives.
  final PageRoute<dynamic> route;

  /// Route animation: 0 — page hidden, 1 — page fully shown.
  final Animation<double> animation;

  /// Page content.
  final Widget child;

  /// Key of the fade wrapper around the page.
  static const ValueKey<String> fadeKey = ValueKey<String>(
    'app_page_transition_fade',
  );

  /// Key of the slide wrapper around the page.
  static const ValueKey<String> slideKey = ValueKey<String>(
    'app_page_transition_slide',
  );

  @override
  State<AppPageTransition> createState() => _AppPageTransitionState();
}

class _AppPageTransitionState extends State<AppPageTransition>
    with WidgetsBindingObserver {
  bool _ownsBackGesture = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _canStartBackGesture =>
      widget.route.isCurrent && widget.route.popGestureEnabled;

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    if (backEvent.isButtonEvent || !_canStartBackGesture) {
      return false;
    }
    _ownsBackGesture = true;
    widget.route.handleStartBackGesture(progress: 1 - backEvent.progress);
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (!_ownsBackGesture) {
      return;
    }
    widget.route.handleUpdateBackGestureProgress(
      progress: 1 - backEvent.progress,
    );
  }

  @override
  void handleCancelBackGesture() {
    if (!_ownsBackGesture) {
      return;
    }
    _ownsBackGesture = false;
    widget.route.handleCancelBackGesture();
  }

  @override
  void handleCommitBackGesture() {
    if (!_ownsBackGesture) {
      return;
    }
    _ownsBackGesture = false;
    widget.route.handleCommitBackGesture();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = AppMotion.reduceMotionOf(context);
    return AnimatedBuilder(
      animation: widget.animation,
      child: widget.child,
      builder: (context, child) {
        final raw = widget.animation.value;
        // Keep the wrapper tree stable for the whole lifetime of the page:
        // swapping the child between wrapped and unwrapped positions would
        // remount the page and lose its State when the transition completes.
        if (reduceMotion) {
          final fade = AppMotion.fastEffectsCurve
              .transform(raw)
              .clamp(0.0, 1.0);
          return Opacity(
            key: AppPageTransition.fadeKey,
            opacity: fade,
            child: Transform.translate(
              key: AppPageTransition.slideKey,
              offset: Offset.zero,
              child: child,
            ),
          );
        }
        final slide = AppMotion.defaultSpatialCurve.transform(raw);
        final fade = AppMotion.defaultEffectsCurve
            .transform(raw)
            .clamp(0.0, 1.0);
        return Opacity(
          key: AppPageTransition.fadeKey,
          opacity: fade,
          child: Transform.translate(
            key: AppPageTransition.slideKey,
            offset: Offset(
              0,
              (1 - slide) * AppPageTransitionsBuilder.slideUpDistance,
            ),
            child: child,
          ),
        );
      },
    );
  }
}
