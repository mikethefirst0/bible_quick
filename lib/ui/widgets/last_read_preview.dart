import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../haptics.dart';
import '../typography.dart';
import 'expressive_press.dart';

/// Minimum height at which the home last-read card is shown above the input
/// block. Shorter areas belong to the input card and the keypad.
const double kLastReadPreviewMinHeight = 132;

/// Maximum height of the home last-read card; taller screens keep breathing
/// room instead of stretching a single verse across an empty panel.
const double kLastReadPreviewMaxHeight = 380;

/// Home card with the last-read verse: a reference line and two lines of
/// Scripture in serif. Tapping the card opens the passage.
class LastReadPreview extends StatelessWidget {
  /// Creates a [LastReadPreview].
  const LastReadPreview({
    required this.reference,
    required this.verseText,
    this.onTap,
    super.key,
  });

  /// Formatted reference label, e.g. «Мф 6:33».
  final String reference;

  /// Verse text shown in serif; clipped after two lines.
  final String verseText;

  /// Opens the passage when the card is tapped.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      label: 'Открыть последний стих: $reference',
      child: HapticPress(
        kind: HapticKind.tap,
        enabled: enabled,
        child: ExpressivePress(
          pressedScale: ExpressivePress.cardScale,
          enabled: enabled,
          child: Card(
            key: const Key('home_last_read_card'),
            elevation: AppElevation.flat,
            margin: EdgeInsets.zero,
            color: colorScheme.surfaceContainerLow,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadii.largeAll,
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: AppRadii.largeAll,
              child: Padding(
                padding: AppSpacing.card,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            reference,
                            key: const Key('home_last_read_reference'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTypography.reference(
                              theme.textTheme.labelLarge?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          verseText,
                          key: const Key('home_last_read_text'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.scripture(
                            base: theme.textTheme.bodyLarge,
                            fontSize: 20,
                            height: 1.5,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Calm one-line hint shown above the input block while there is no
/// last-read verse to preview yet.
class LastReadHint extends StatelessWidget {
  /// Creates a [LastReadHint].
  const LastReadHint({super.key});

  /// Hint copy shown on an empty home screen.
  static const String defaultText =
      'Последний прочитанный стих появится здесь';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      defaultText,
      key: const Key('home_preview_hint'),
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}
