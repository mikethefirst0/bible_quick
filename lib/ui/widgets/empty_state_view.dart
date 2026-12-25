import 'package:material_ui/material_ui.dart';

import 'metallic_shimmer.dart';

/// Illustrated empty state (Google Tasks style): metallic glyph in a soft
/// halo, a title and a hint.
class EmptyStateView extends StatelessWidget {
  /// Creates an [EmptyStateView].
  const EmptyStateView({
    required this.icon,
    required this.title,
    this.message,
    this.titleKey,
    super.key,
  });

  /// Illustration glyph.
  final IconData icon;

  /// Main line; [titleKey] is attached to it for tests.
  final String title;

  /// Optional secondary hint.
  final String? message;

  /// Key of the title [Text].
  final Key? titleKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.85, end: 1),
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutBack,
          builder: (context, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 112,
                height: 112,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: <Color>[
                      scheme.primaryContainer,
                      scheme.primaryContainer.withValues(alpha: 0),
                    ],
                  ),
                ),
                alignment: Alignment.center,
                child: MetallicIcon(icon, size: 56),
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
                const SizedBox(height: 6),
                Text(
                  message!,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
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
