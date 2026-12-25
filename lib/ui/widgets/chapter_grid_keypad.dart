import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/book_abbreviations.dart';
import '../../domain/book_sections.dart';
import '../../domain/models/book.dart';

/// Chapter picker shown after a book is tapped in «выбор книги из списка»
/// mode: one tile per chapter, so a chapter is a single tap instead of
/// typing digits. Verse entry then continues on the numeric keypad.
class ChapterGridKeypad extends StatelessWidget {
  /// Creates a [ChapterGridKeypad].
  const ChapterGridKeypad({
    required this.book,
    required this.onChapterSelected,
    required this.onBack,
    super.key,
  });

  /// Selected book.
  final Book book;

  /// Called with the tapped chapter (1-based).
  final ValueChanged<int> onChapterSelected;

  /// Returns to the book grid.
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hue = BookSection.of(book.id).hue;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.5;
    return ConstrainedBox(
      key: const Key('chapter_grid_keypad'),
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                key: const Key('chapter_grid_back'),
                tooltip: 'К списку книг',
                onPressed: () {
                  HapticFeedback.selectionClick();
                  onBack();
                },
                icon: const Icon(Icons.arrow_back),
              ),
              Expanded(
                child: Text(
                  '${bookAbbreviationFor(book)} · выберите главу',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ],
          ),
          Flexible(
            child: GridView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 64,
                mainAxisExtent: 48,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              itemCount: book.chapters,
              itemBuilder: (context, i) {
                final chapter = i + 1;
                return Material(
                  key: Key('chapter_grid_tile_$chapter'),
                  color: Color.alphaBlend(
                    hue.withValues(alpha: 0.14),
                    scheme.surfaceContainerHigh,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onChapterSelected(chapter);
                    },
                    child: Center(
                      child: Text(
                        '$chapter',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
