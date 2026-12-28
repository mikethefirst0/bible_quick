import 'package:material_ui/material_ui.dart';

import '../motion.dart';

/// Entrance motion for modal surfaces (bottom sheets and dialogs): the surface
/// scales from [fromScale] (0.96) on defaultSpatial and fades in on
/// defaultEffects. With reduced motion only a short fastEffects fade plays.
class AppSurfaceMotion extends StatefulWidget {
  /// Wraps [child] with the shared modal surface entrance motion.
  const AppSurfaceMotion({super.key, required this.child});

  /// Scale the surface starts from.
  static const double fromScale = 0.96;

  /// Surface content.
  final Widget child;

  /// Key of the fade wrapper around the surface.
  static const ValueKey<String> fadeKey = ValueKey<String>('app_surface_fade');

  /// Key of the scale wrapper around the surface.
  static const ValueKey<String> scaleKey = ValueKey<String>(
    'app_surface_scale',
  );

  @override
  State<AppSurfaceMotion> createState() => _AppSurfaceMotionState();
}

class _AppSurfaceMotionState extends State<AppSurfaceMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _controller.duration = AppMotion.resolveDuration(
      AppMotion.defaultSpatialDuration,
      reduceMotion: AppMotion.reduceMotionOf(context),
    );
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = AppMotion.reduceMotionOf(context);
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final raw = _controller.value;
        // Keep the wrapper tree stable for the whole lifetime of the surface:
        // swapping the child between wrapped and unwrapped positions would
        // remount the sheet/dialog content and lose its State.
        if (reduceMotion) {
          final fade = AppMotion.fastEffectsCurve
              .transform(raw)
              .clamp(0.0, 1.0);
          return Opacity(
            key: AppSurfaceMotion.fadeKey,
            opacity: fade,
            child: Transform.scale(
              key: AppSurfaceMotion.scaleKey,
              scale: 1,
              child: child,
            ),
          );
        }
        final fadeSpan =
            AppMotion.defaultEffectsDuration.inMilliseconds /
            AppMotion.defaultSpatialDuration.inMilliseconds;
        final fade = AppMotion.defaultEffectsCurve
            .transform((raw / fadeSpan).clamp(0.0, 1.0))
            .clamp(0.0, 1.0);
        final scale =
            1 -
            (1 - AppSurfaceMotion.fromScale) *
                (1 - AppMotion.defaultSpatialCurve.transform(raw));
        return Opacity(
          key: AppSurfaceMotion.fadeKey,
          opacity: fade,
          child: Transform.scale(
            key: AppSurfaceMotion.scaleKey,
            scale: scale,
            child: child,
          ),
        );
      },
    );
  }
}

/// Shows a modal bottom sheet with the app motion: [AppSurfaceMotion] on the
/// content (scale 0.96 → 1 + fade) and the sheet slide timed with [AppMotion].
///
/// [useSafeArea] defaults to `true` so the sheet content and drag handle stay
/// clear of the status bar and display cutout in edge-to-edge mode.
Future<T?> showAppBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool showDragHandle = true,
  bool useSafeArea = true,
}) {
  final reduceMotion = AppMotion.reduceMotionOf(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: useSafeArea,
    showDragHandle: showDragHandle,
    sheetAnimationStyle: reduceMotion
        ? AnimationStyle(
            duration: AppMotion.fastEffectsDuration,
            reverseDuration: AppMotion.fastEffectsDuration,
            curve: AppMotion.fastEffectsCurve,
            reverseCurve: AppMotion.fastEffectsCurve,
          )
        : AnimationStyle(
            duration: AppMotion.defaultSpatialDuration,
            reverseDuration: AppMotion.fastSpatialDuration,
            curve: AppMotion.defaultSpatialCurve,
            reverseCurve: AppMotion.fastSpatialCurve,
          ),
    builder: (sheetContext) => AppSurfaceMotion(child: builder(sheetContext)),
  );
}

/// Shows a dialog with the app motion: [AppSurfaceMotion] on the content
/// (scale 0.96 → 1 + fade) over a defaultEffects route fade.
Future<T?> showAppDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final reduceMotion = AppMotion.reduceMotionOf(context);
  return showDialog<T>(
    context: context,
    barrierDismissible: barrierDismissible,
    animationStyle: reduceMotion
        ? AnimationStyle(
            duration: AppMotion.fastEffectsDuration,
            reverseDuration: AppMotion.fastEffectsDuration,
            curve: AppMotion.fastEffectsCurve,
            reverseCurve: AppMotion.fastEffectsCurve,
          )
        : AnimationStyle(
            duration: AppMotion.defaultEffectsDuration,
            reverseDuration: AppMotion.fastEffectsDuration,
            curve: AppMotion.defaultEffectsCurve,
            reverseCurve: AppMotion.defaultEffectsCurve,
          ),
    builder: (dialogContext) => AppSurfaceMotion(child: builder(dialogContext)),
  );
}
