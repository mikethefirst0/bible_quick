import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../haptics.dart';
import '../motion.dart';
import 'expressive_press.dart';

/// Quiet empty state: neutral glyph on a tonal surface, a title and a hint.
class EmptyStateView extends StatelessWidget {
  /// Creates an [EmptyStateView].
  const EmptyStateView({
    required this.icon,
    required this.title,
    this.message,
    this.titleKey,
    this.actionLabel,
    this.onAction,
    this.actionKey,
    super.key,
  }) : assert(
         (actionLabel == null) == (onAction == null),
         'actionLabel and onAction must be provided together',
       );

  /// Illustration glyph.
  final IconData icon;

  /// Main line; [titleKey] is attached to it for tests.
  final String title;

  /// Optional secondary hint.
  final String? message;

  /// Key of the title [Text].
  final Key? titleKey;

  /// Optional primary action label; requires [onAction].
  final String? actionLabel;

  /// Called when the primary action is tapped.
  final VoidCallback? onAction;

  /// Key of the primary action button.
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final reduceMotion = AppMotion.reduceMotionOf(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxxl),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: reduceMotion ? 1.0 : 0.85, end: 1),
          duration: AppMotion.resolveDuration(
            AppMotion.defaultSpatialDuration,
            reduceMotion: reduceMotion,
          ),
          curve: AppMotion.resolveCurve(
            AppMotion.defaultSpatialCurve,
            reduceMotion: reduceMotion,
          ),
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 56, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                key: titleKey,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (message != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (onAction != null) ...<Widget>[
                const SizedBox(height: 20),
                ExpressivePress(
                  pressedScale: ExpressivePress.cardScale,
                  child: FilledButton.tonal(
                    key: actionKey,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () {
                      AppHaptics.tap();
                      onAction!();
                    },
                    child: Text(actionLabel!, textAlign: TextAlign.center),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
