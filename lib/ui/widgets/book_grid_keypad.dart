import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/book_abbreviations.dart';
import '../../domain/book_sections.dart';
import '../../domain/models/book.dart';
import '../app_theme.dart';
import '../book_section_tone.dart';
import '../haptics.dart';
import '../motion.dart';
import 'expressive_press.dart';
import 'metallic_shimmer.dart';

/// Optional «выбор книги из списка» mode: every book of the active
/// translation as a small tile with its localized abbreviation, in canon
/// order. Books are split into the two parts of the canon and into their ten
/// colour-coded sections; sections differ by colour and a small extra gap
/// only, with no text headers. All 66 books fit on one phone screen. Tapping a
/// tile fixes the book.
class BookGridKeypad extends StatelessWidget {
  /// Creates a [BookGridKeypad].
  const BookGridKeypad({
    required this.books,
    required this.onBookSelected,
    this.recentBookIds = const <int>{},
    this.frequentBookIds = const <int>[],
    this.frequentExpanded = false,
    this.onToggleFrequent,
    this.newWorldNaming = false,
    super.key,
  });

  /// Use the part headings from publications of Jehovah's Witnesses
  /// («Еврейско-арамейские Писания») instead of «Ветхий Завет».
  final bool newWorldNaming;

  /// Most opened books (most frequent first). They live in the collapsible
  /// «Частые» panel above the canon.
  final List<int> frequentBookIds;

  /// Whether the «Частые» panel is open (closed by default).
  final bool frequentExpanded;

  /// Called when the «Частые» header is tapped; the app persists the state in
  /// settings. Without a callback the header stays still.
  final VoidCallback? onToggleFrequent;

  /// Books that get a small «recently opened» dot.
  final Set<int> recentBookIds;

  /// Localized catalog of the active translation (any language).
  final List<Book> books;

  /// Called with the tapped book.
  final ValueChanged<Book> onBookSelected;

  static const double _gap = 5;
  static const double _rowGap = 4;

  /// Extra vertical gap between colour sections: grouping reads from colour
  /// and this gap alone (no group text labels).
  static const double _sectionGap = 8;
  static const double _minTileWidth = 48;

  // The home screen owns the 16 dp page gutter for every block, so the grid
  // spends the full offered width: seven 50 dp columns fit at 412 dp
  // (380 dp inner width, 5 dp gaps) without losing the touch target.
  static const double _sidePadding = 0;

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
    final grouped =
        <Testament, List<({BookSection section, List<Book> books})>>{};
    for (final testament in Testament.values) {
      final bySection = <BookSection, List<Book>>{};
      for (final book in sorted) {
        if (Testament.of(book.id) != testament) continue;
        bySection
            .putIfAbsent(BookSection.of(book.id), () => <Book>[])
            .add(book);
      }
      final sections = <({BookSection section, List<Book> books})>[];
      for (final section in BookSection.values) {
        final sectionBooks = bySection[section];
        if (sectionBooks != null && sectionBooks.isNotEmpty) {
          sections.add((section: section, books: sectionBooks));
        }
      }
      if (sections.isNotEmpty) grouped[testament] = sections;
    }
    final tones = <BookSection, BookSectionTone>{
      for (final section in BookSection.values)
        section: BookSectionTone.fromScheme(scheme, section),
    };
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
          if (frequent.isNotEmpty)
            ..._frequentPanel(
              context,
              frequent,
              tones: tones,
              tileWidth: tileWidth,
            ),
          for (final (i, entry) in grouped.entries.indexed) ...[
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.xs,
                i == 0 ? AppSpacing.xs : AppSpacing.sm,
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
            // Colour sections: one flow per section, so each section reads as
            // a solid colour block and the gap between blocks separates
            // groups without any text label.
            for (final (j, group) in entry.value.indexed) ...[
              if (j > 0) const SizedBox(height: _sectionGap),
              Wrap(
                key: Key('book_grid_section_${group.section.name}'),
                spacing: _gap,
                runSpacing: _rowGap,
                children: <Widget>[
                  for (final book in group.books)
                    _BookTile(
                      index: book.id - 1,
                      width: tileWidth,
                      book: book,
                      tone: tones[group.section]!,
                      recent: recentBookIds.contains(book.id),
                      onTap: () => onBookSelected(book),
                    ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  List<Widget> _frequentPanel(
    BuildContext context,
    List<Book> frequent, {
    required Map<BookSection, BookSectionTone> tones,
    required double tileWidth,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final headingStyle = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w700,
      color: scheme.onSurfaceVariant,
      letterSpacing: 0,
    );
    final reduceMotion = AppMotion.reduceMotionOf(context);
    return <Widget>[
      Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('book_grid_frequent_toggle'),
          borderRadius: AppRadii.mediumAll,
          onTap: onToggleFrequent == null
              ? null
              : () {
                  AppHaptics.selection();
                  onToggleFrequent!();
                },
          child: Semantics(
            button: true,
            expanded: frequentExpanded,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Частые',
                        key: const Key('book_grid_heading_frequent'),
                        style: headingStyle,
                      ),
                    ),
                    AnimatedRotation(
                      turns: frequentExpanded ? 0.5 : 0,
                      duration: AppMotion.resolveDuration(
                        AppMotion.defaultSpatialDuration,
                        reduceMotion: reduceMotion,
                      ),
                      curve: AppMotion.defaultSpatialCurve,
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      if (frequentExpanded) ...<Widget>[
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: _gap,
          runSpacing: _rowGap,
          children: <Widget>[
            for (final book in frequent)
              _BookTile(
                keyPrefix: 'book_grid_frequent',
                index: 0,
                width: tileWidth,
                book: book,
                tone: tones[BookSection.of(book.id)]!,
                recent: false,
                onTap: () => onBookSelected(book),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
    ];
  }
}

class _BookTile extends StatelessWidget {
  const _BookTile({
    this.keyPrefix = 'book_grid_tile',
    required this.index,
    required this.width,
    required this.book,
    required this.tone,
    required this.recent,
    required this.onTap,
  });

  final String keyPrefix;
  final int index;
  final double width;
  final Book book;
  final BookSectionTone tone;
  final bool recent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final abbr = bookAbbreviationFor(book);
    final tile = HapticPress(
      child: ExpressivePress(
        child: Tooltip(
          message: '${book.name} · ${BookSection.of(book.id).title}',
          child: Material(
            key: Key('${keyPrefix}_${book.id}'),
            color: tone.container,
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
                              color: tone.onContainer,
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
                            color: tone.onContainer,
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
