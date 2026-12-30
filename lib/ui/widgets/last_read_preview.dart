import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../haptics.dart';
import '../typography.dart';
import 'expressive_press.dart';

/// Minimum height at which the home last-read card is shown above the input
/// block. Shorter areas belong to the input card and the keypad.
const double kLastReadPreviewMinHeight = 132;

/// Largest number of verse lines on the home last-read card.
const int kLastReadPreviewMaxLines = 4;

/// Verse font size on the home last-read card, in logical pixels at text
/// scale 1.0.
const double kLastReadPreviewFontSize = 20;

/// Verse line-height multiplier on the home last-read card.
const double kLastReadPreviewLineHeight = 1.5;

/// Home card with the last-read verse: a reference line and up to
/// [maxLines] lines of Scripture in serif. The card is sized to its content
/// (no fixed height) and tapping it opens the passage.
class LastReadPreview extends StatelessWidget {
  /// Creates a [LastReadPreview].
  const LastReadPreview({
    required this.reference,
    required this.verseText,
    this.onTap,
    this.maxLines = kLastReadPreviewMaxLines,
    this.semanticsLabel,
    super.key,
  });

  /// Formatted reference label, e.g. «Мф 6:33».
  final String reference;

  /// Verse text shown in serif; clipped with an ellipsis after [maxLines]
  /// lines.
  final String verseText;

  /// Opens the passage when the card is tapped.
  final VoidCallback? onTap;

  /// Maximum number of verse lines shown before the ellipsis (1..4).
  final int maxLines;

  /// Optional accessibility label; defaults to the last-read wording.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      label: semanticsLabel ?? 'Открыть последний стих: $reference',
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
                  mainAxisSize: MainAxisSize.min,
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
                              theme.textTheme.labelMedium?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: colorScheme.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      verseText,
                      key: const Key('home_last_read_text'),
                      maxLines: maxLines,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.scripture(
                        base: theme.textTheme.bodyLarge,
                        fontSize: kLastReadPreviewFontSize,
                        height: kLastReadPreviewLineHeight,
                        color: colorScheme.onSurface,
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
  const LastReadHint({this.text = defaultText, super.key});

  /// Hint copy shown on an empty home screen.
  static const String defaultText =
      'Последний прочитанный стих появится здесь';

  /// Hint copy; defaults to [defaultText].
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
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
