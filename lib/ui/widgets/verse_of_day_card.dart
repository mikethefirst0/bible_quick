import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'metallic_shimmer.dart';

/// Resolved «стих дня» ready for display.
class VerseOfDayView {
  /// Creates a [VerseOfDayView].
  const VerseOfDayView({
    required this.bookId,
    required this.chapter,
    required this.verse,
    required this.reference,
    required this.text,
  });

  /// Canonical NWT coordinates used to open the passage.
  final int bookId;

  /// Canonical chapter.
  final int chapter;

  /// Canonical verse.
  final int verse;

  /// Localized label, e.g. «Пс 82:19».
  final String reference;

  /// Verse text in the active translation.
  final String text;
}

/// Compact card on the home screen showing the verse of the day.
class VerseOfDayCard extends StatelessWidget {
  /// Creates a [VerseOfDayCard].
  const VerseOfDayCard({required this.data, this.onOpen, super.key});

  /// Verse to show.
  final VerseOfDayView data;

  /// Opens the passage in the reader.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final metal = theme.extension<MetalPalette>();
    return Card(
      key: const Key('verse_of_day_card'),
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onOpen,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                width: 3,
                color: metal?.colors.first ?? scheme.primary,
              ),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: <Widget>[
              const MetallicIcon(Icons.auto_awesome, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      'Стих дня · ${data.reference}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      data.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
