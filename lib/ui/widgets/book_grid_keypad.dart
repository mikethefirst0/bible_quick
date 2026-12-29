import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/book_abbreviations.dart';
import '../../domain/book_sections.dart';
import '../../domain/models/book.dart';
import '../app_theme.dart';
import '../haptics.dart';
import '../motion.dart';
import 'expressive_press.dart';
import 'metallic_shimmer.dart';

/// Optional «выбор книги из списка» mode: every book of the active
/// translation as a small tile with its localized abbreviation, in canon
/// order. Books are split into the two parts of the canon and use flat
/// tonal tiles, so all 66 books fit on one phone screen. Tapping a tile fixes
/// the book.
class BookGridKeypad extends StatelessWidget {
  /// Creates a [BookGridKeypad].
  const BookGridKeypad({
    required this.books,
    required this.onBookSelected,
    this.recentBookIds = const <int>{},
    this.frequentBookIds = const <int>[],
    this.newWorldNaming = false,
    super.key,
  });

  /// Use the part headings from publications of Jehovah's Witnesses
  /// («Еврейско-арамейские Писания») instead of «Ветхий Завет».
  final bool newWorldNaming;

  /// Most opened books (most frequent first), repeated in one row above the
  /// canon so they are reachable without looking for them.
  final List<int> frequentBookIds;

  /// Books that get a small «recently opened» dot.
  final Set<int> recentBookIds;

  /// Localized catalog of the active translation (any language).
  final List<Book> books;

  /// Called with the tapped book.
  final ValueChanged<Book> onBookSelected;

  static const double _gap = 8;
  static const double _rowGap = 4;
  static const double _minTileWidth = 56;
  // Leaves room for six columns at 412 dp without losing the 8 dp gap.
  static const double _sidePadding = 4;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        // Fill the space the parent offers; inside an unbounded scroll view
        // fall back to half of the screen.
        final maxHeight = box.maxHeight.isFinite
            ? box.maxHeight
            : MediaQuery.sizeOf(context).height * 0.5;
        // Tiles share the row width evenly so rows end flush on the right.
        final inner = box.maxWidth - _sidePadding * 2;
        final columns = ((inner + _gap) / (_minTileWidth + _gap)).floor().clamp(
          1,
          12,
        );
        final tileWidth = ((inner - _gap * (columns - 1)) / columns)
            .floorToDouble();
        return _buildList(context, maxHeight, tileWidth, columns);
      },
    );
  }

  Widget _buildList(
    BuildContext context,
    double maxHeight,
    double tileWidth,
    int columns,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sorted = [...books]..sort((a, b) => a.id.compareTo(b.id));
    final groups = <Testament, List<Book>>{};
    for (final b in sorted) {
      groups.putIfAbsent(Testament.of(b.id), () => <Book>[]).add(b);
    }
    final byId = <int, Book>{for (final b in sorted) b.id: b};
    // One row at most: the canon below must stay as close as possible.
    final frequent = <Book>[
      for (final id in frequentBookIds.take(columns))
        if (byId[id] != null) byId[id]!,
    ];
    final headingStyle = theme.textTheme.labelSmall?.copyWith(
      fontWeight: FontWeight.w700,
      color: scheme.onSurfaceVariant,
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: ListView(
        shrinkWrap: true,
        key: const Key('book_grid_keypad'),
        padding: const EdgeInsets.fromLTRB(
          _sidePadding,
          AppSpacing.xs,
          _sidePadding,
          AppSpacing.sm,
        ),
        children: [
          if (frequent.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xs,
                AppSpacing.xs,
                AppSpacing.xs,
                AppSpacing.xs,
              ),
              child: Text(
                'Частые',
                key: const Key('book_grid_heading_frequent'),
                style: headingStyle,
              ),
            ),
            Wrap(
              spacing: _gap,
              runSpacing: _rowGap,
              children: [
                for (final book in frequent)
                  _BookTile(
                    keyPrefix: 'book_grid_frequent',
                    index: 0,
                    width: tileWidth,
                    book: book,
                    recent: false,
                    onTap: () => onBookSelected(book),
                  ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          for (final (i, entry) in groups.entries.indexed) ...[
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.xs,
                i == 0 ? AppSpacing.xs : AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.xs,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      entry.key.title(newWorldNaming: newWorldNaming),
                      key: Key('book_grid_heading_${entry.key.name}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: headingStyle,
                    ),
                  ),
                  // Legend of the «recently opened» dot, kept in the heading
                  // row so it costs no extra height.
                  if (i == 0 && recentBookIds.isNotEmpty) ...<Widget>[
                    Container(
                      key: const Key('book_grid_legend'),
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: scheme.onSurfaceVariant,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'недавно',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Wrap(
              spacing: _gap,
              runSpacing: _rowGap,
              children: [
                for (final book in entry.value)
                  _BookTile(
                    index: book.id - 1,
                    width: tileWidth,
                    book: book,
                    recent: recentBookIds.contains(book.id),
                    onTap: () => onBookSelected(book),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _BookTile extends StatelessWidget {
  const _BookTile({
    this.keyPrefix = 'book_grid_tile',
    required this.index,
    required this.width,
    required this.book,
    required this.recent,
    required this.onTap,
  });

  final String keyPrefix;
  final int index;
  final double width;
  final Book book;
  final bool recent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final abbr = bookAbbreviationFor(book);
    final tile = HapticPress(
      child: ExpressivePress(
        child: Tooltip(
          message: '${book.name} · ${BookSection.of(book.id).title}',
          child: Material(
            key: Key('${keyPrefix}_${book.id}'),
            color: scheme.surfaceContainerHigh,
            shape: const RoundedRectangleBorder(
              borderRadius: AppRadii.mediumAll,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                width: width,
                height: 48,
                child: Stack(
                  children: <Widget>[
                    Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                          ),
                          child: Text(
                            abbr,
                            maxLines: 1,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (recent)
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Container(
                          key: Key('book_grid_mark_${book.id}'),
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: scheme.onSurfaceVariant,
                            shape: BoxShape.circle,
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
    if (!MetallicShimmer.enabled) return tile;
    if (AppMotion.reduceMotionOf(context)) {
      return tile.animate().fadeIn(
        duration: AppMotion.fastEffectsDuration,
        curve: AppMotion.fastEffectsCurve,
      );
    }
    // Cascading entrance: tiles pop in book by book.
    return tile
        .animate(delay: AppMotion.tileCascadeStep * index)
        .fadeIn(
          duration: AppMotion.defaultEffectsDuration,
          curve: AppMotion.defaultEffectsCurve,
        )
        .scaleXY(
          begin: 0.6,
          end: 1,
          duration: AppMotion.fastSpatialDuration,
          curve: AppMotion.fastSpatialCurve,
        );
  }
}
