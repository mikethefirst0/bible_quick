import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../extended_mode_notifier.dart';
import '../../data/bible_repository.dart';
import '../../domain/book_abbreviations.dart';
import '../../domain/book_catalog_translation.dart';
import '../../domain/models/bible_translation.dart';
import '../../domain/models/book.dart';
import '../../domain/study_notes_exporter.dart';
import '../../domain/versification_mapper.dart';
import '../haptics.dart';
import '../typography.dart';
import 'expressive_press.dart';
import 'app_surface_motion.dart';
import 'loading_state.dart';

/// User selection returned by [showParallelPassagesSheet].
sealed class ParallelPassagesAction {
  const ParallelPassagesAction();
}

/// Opens another scripture cross-reference in the active translation.
final class OpenParallelReferenceAction extends ParallelPassagesAction {
  /// Creates an [OpenParallelReferenceAction].
  const OpenParallelReferenceAction(this.ref);

  /// Target reference localized for the active translation.
  final VerseRef ref;
}

/// Switches the reader to [translation] centered on [ref].
final class SwitchParallelTranslationAction extends ParallelPassagesAction {
  /// Creates a [SwitchParallelTranslationAction].
  const SwitchParallelTranslationAction({
    required this.translation,
    required this.ref,
  });

  /// Target translation selected from the comparison list.
  final BibleTranslation translation;

  /// Mapped coordinate of the inspected verse in [translation].
  final VerseRef ref;
}

/// Which section [showParallelPassagesSheet] displays.
enum ParallelSheetMode {
  /// The inspected verse in other imported translations.
  translations,

  /// Cross-referenced scriptures in the active translation.
  crossReferences,
}

typedef _TranslationVerseEntry = ({
  BibleTranslation translation,
  VerseRef ref,
  String referenceLabel,
  String? verseText,
});

typedef _ParallelSheetData = ({
  Map<int, Book> booksById,
  Map<VerseKey, String> crossRefTexts,
  List<_TranslationVerseEntry> translationEntries,
  String? currentText,
});

/// Displays a modal bottom sheet showing:
/// 1) the current verse across all other imported translations (with mapped
///    versification and tap-to-switch), and
/// 2) cross-referenced parallel scriptures in [translation].
Future<ParallelPassagesAction?> showParallelPassagesSheet(
  BuildContext context, {
  required BibleRepository repository,
  required VerseRef sourceRef,
  required String sourceTitle,
  required List<VerseRef> parallels,
  required BibleTranslation translation,
  ParallelSheetMode mode = ParallelSheetMode.translations,
}) {
  return showAppBottomSheet<ParallelPassagesAction>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _ParallelPassagesSheet(
      repository: repository,
      sourceRef: sourceRef,
      sourceTitle: sourceTitle,
      parallels: parallels,
      translation: translation,
      mode: mode,
    ),
  );
}

class _ParallelPassagesSheet extends StatefulWidget {
  const _ParallelPassagesSheet({
    required this.repository,
    required this.sourceRef,
    required this.sourceTitle,
    required this.parallels,
    required this.translation,
    required this.mode,
  });

  final BibleRepository repository;
  final VerseRef sourceRef;
  final String sourceTitle;
  final List<VerseRef> parallels;
  final BibleTranslation translation;
  final ParallelSheetMode mode;

  @override
  State<_ParallelPassagesSheet> createState() => _ParallelPassagesSheetState();
}

class _ParallelPassagesSheetState extends State<_ParallelPassagesSheet> {
  late final Future<_ParallelSheetData> _dataFuture;

  bool get _showTranslations => widget.mode == ParallelSheetMode.translations;

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  Future<_ParallelSheetData> _loadData() async {
    final results = await Future.wait<Object>(<Future<Object>>[
      widget.repository.getAllBooks(),
      widget.repository.getImportedTranslations(),
    ]);
    final baseBooks = results[0] as List<Book>;
    final imported = results[1] as Set<BibleTranslation>;

    final localizedBooks = localizeBooksForTranslation(
      baseBooks,
      widget.translation,
    );
    final booksById = <int, Book>{for (final b in localizedBooks) b.id: b};
    final baseBooksById = <int, Book>{for (final b in baseBooks) b.id: b};

    final keys = <VerseKey>{
      for (final p in widget.parallels)
        (bookId: p.bookId, chapter: p.chapter, verse: p.verse),
    };
    final crossRefTexts = await widget.repository.loadVerseTextsForKeys(
      keys,
      translation: widget.translation,
    );

    // The verse in the translation being read, shown first so that all
    // versions can be compared in one place.
    final currentVerse = _showTranslations
        ? await widget.repository.getVerse(
            widget.sourceRef.bookId,
            widget.sourceRef.chapter,
            widget.sourceRef.verse,
            translation: widget.translation,
          )
        : null;

    final translationEntries = <_TranslationVerseEntry>[];
    for (final targetTranslation in visibleTranslations()) {
      if (targetTranslation == widget.translation ||
          !imported.contains(targetTranslation)) {
        continue;
      }
      final mappedRef = convertVerseReference(
        widget.sourceRef,
        from: widget.translation,
        to: targetTranslation,
      );
      final verse = await widget.repository.getVerse(
        mappedRef.bookId,
        mappedRef.chapter,
        mappedRef.verse,
        translation: targetTranslation,
      );
      final rawBook = baseBooksById[mappedRef.bookId];
      final localizedBook = rawBook != null
          ? localizeBookForTranslation(rawBook, targetTranslation)
          : null;
      final abbr = localizedBook != null
          ? bookAbbreviationFor(localizedBook)
          : 'Кн.${mappedRef.bookId}';
      translationEntries.add((
        translation: targetTranslation,
        ref: mappedRef,
        referenceLabel: '$abbr ${mappedRef.chapter}:${mappedRef.verse}',
        verseText: verse?.text,
      ));
    }

    return (
      booksById: booksById,
      crossRefTexts: crossRefTexts,
      translationEntries: translationEntries,
      currentText: currentVerse?.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      key: const Key('parallel_passages_sheet'),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xs,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${_showTranslations ? 'Другие переводы' : 'Перекрёстные ссылки'}'
                    ' · ${widget.sourceTitle}',
                    key: const Key('parallel_passages_title'),
                    style: AppTypography.reference(
                      theme.textTheme.titleMedium,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.translation.displayName,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: FutureBuilder<_ParallelSheetData>(
                future: _dataFuture,
                builder: (context, snapshot) {
                  final isWaiting =
                      snapshot.connectionState == ConnectionState.waiting;
                  final booksById =
                      snapshot.data?.booksById ?? const <int, Book>{};
                  final texts =
                      snapshot.data?.crossRefTexts ??
                      const <VerseKey, String>{};
                  final translationEntries =
                      snapshot.data?.translationEntries ??
                      const <_TranslationVerseEntry>[];
                  final currentText = snapshot.data?.currentText;

                  return ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    children: <Widget>[
                      if (_showTranslations) ...<Widget>[
                        if (currentText != null && currentText.isNotEmpty)
                          ListTile(
                            key: const Key('parallel_translation_current'),
                            minTileHeight: 48,
                            leading: Container(
                              width: 48,
                              height: 28,
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.xs,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: colorScheme.primaryContainer,
                                borderRadius: AppRadii.smallAll,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  widget.translation.shortLabel,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: colorScheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                            ),
                            title: Text(
                              '${widget.sourceTitle} · '
                              '${widget.translation.displayName}',
                              style: AppTypography.reference(
                                theme.textTheme.titleSmall,
                              ).copyWith(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              currentText,
                              style: AppTypography.scripture(
                                base: theme.textTheme.bodyMedium,
                              ),
                            ),
                          ),
                        _SectionHeader(
                          title: 'В других переводах',
                          theme: theme,
                          colorScheme: colorScheme,
                        ),
                        if (isWaiting && translationEntries.isEmpty)
                          DelayedLoading(
                            semanticLabel: 'Загрузка переводов',
                            builder: (context) => _ParallelTranslationsSkeleton(
                              key: const Key('parallel_translations_skeleton'),
                              theme: theme,
                            ),
                          )
                        else if (translationEntries.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.md,
                            ),
                            child: Text(
                              'Другие переводы ещё не загружены.',
                              key: const Key('parallel_translations_empty'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        else
                          for (final entry in translationEntries)
                            ExpressivePress(
                              pressedScale: ExpressivePress.cardScale,
                              child: ListTile(
                                key: Key(
                                  'parallel_translation_${entry.translation.id}',
                                ),
                                minTileHeight: 48,
                                leading: Container(
                                  width: 48,
                                  height: 28,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppSpacing.xs,
                                  ),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: colorScheme.surfaceContainerHigh,
                                    borderRadius: AppRadii.smallAll,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      entry.translation.shortLabel,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: colorScheme.onSurface,
                                          ),
                                    ),
                                  ),
                                ),
                                title: Text(
                                  '${entry.referenceLabel} · ${entry.translation.displayName}',
                                  style: AppTypography.reference(
                                    theme.textTheme.titleSmall,
                                  ).copyWith(fontWeight: FontWeight.w700),
                                ),
                                subtitle:
                                    entry.verseText != null &&
                                        entry.verseText!.isNotEmpty
                                    // Full text: a cut verse cannot be compared.
                                    ? Text(
                                        entry.verseText!,
                                        style: AppTypography.scripture(
                                          base: theme.textTheme.bodyMedium,
                                        ),
                                      )
                                    : const Text(
                                        'Стих отсутствует в этом переводе',
                                      ),
                                trailing: const Icon(Icons.swap_horiz_rounded),
                                onTap: () {
                                  AppHaptics.selection();
                                  Navigator.of(context).pop(
                                    SwitchParallelTranslationAction(
                                      translation: entry.translation,
                                      ref: entry.ref,
                                    ),
                                  );
                                },
                              ),
                            ),
                      ],
                      if (!_showTranslations) ...<Widget>[
                        _SectionHeader(
                          title: 'Перекрёстные ссылки',
                          theme: theme,
                          colorScheme: colorScheme,
                        ),
                        if (widget.parallels.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.lg,
                              vertical: AppSpacing.md,
                            ),
                            child: Text(
                              'Перекрёстные ссылки для этого стиха не добавлены.',
                              key: const Key('parallel_crossrefs_empty'),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          )
                        else
                          for (final item in widget.parallels)
                            () {
                              final book = booksById[item.bookId];
                              final abbr = book != null
                                  ? bookAbbreviationFor(book)
                                  : 'Кн.${item.bookId}';
                              final refLabel =
                                  '$abbr ${item.chapter}:${item.verse}';
                              final verseText =
                                  texts[(
                                    bookId: item.bookId,
                                    chapter: item.chapter,
                                    verse: item.verse,
                                  )];

                              return ExpressivePress(
                                pressedScale: ExpressivePress.cardScale,
                                child: ListTile(
                                  key: Key(
                                    'parallel_passage_${item.bookId}_${item.chapter}_${item.verse}',
                                  ),
                                  minTileHeight: 48,
                                  leading: const Icon(Icons.compare_arrows_rounded),
                                  title: Text(
                                    book != null
                                        ? '$refLabel · ${book.name}'
                                        : refLabel,
                                    style: AppTypography.reference(
                                      theme.textTheme.titleSmall,
                                    ).copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  subtitle:
                                      verseText != null && verseText.isNotEmpty
                                      ? Text(
                                          verseText,
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTypography.scripture(
                                            base: theme.textTheme.bodyMedium,
                                          ),
                                        )
                                      : isWaiting
                                      ? const Text('Загрузка стиха...')
                                      : null,
                                  trailing: const Icon(Icons.chevron_right_rounded),
                                  onTap: () {
                                    AppHaptics.tap();
                                    Navigator.of(context)
                                        .pop(OpenParallelReferenceAction(item));
                                  },
                                ),
                              );
                            }(),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.lg,
                            AppSpacing.md,
                            AppSpacing.lg,
                            0,
                          ),
                          child: Text(
                            'Данные ссылок: OpenBible.info, CC BY 4.0',
                            key: const Key('cross_refs_attribution'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.theme,
    required this.colorScheme,
  });

  final String title;
  final ThemeData theme;
  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xs,
      ),
      child: Text(
        title,
        style: theme.textTheme.labelMedium?.copyWith(
          color: colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Quiet skeleton with the same ListTile geometry as translation rows.
class _ParallelTranslationsSkeleton extends StatelessWidget {
  const _ParallelTranslationsSkeleton({super.key, required this.theme});

  final ThemeData theme;

  static const int _rowCount = 3;

  @override
  Widget build(BuildContext context) {
    final titleLine = skeletonLineHeight(
      context,
      theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    );
    final subtitleLine = skeletonLineHeight(
      context,
      theme.textTheme.bodyMedium,
    );

    Widget lineSlot(double slotHeight, double factor) {
      final barHeight = (slotHeight * 0.55).clamp(10.0, 16.0);
      return SizedBox(
        height: slotHeight,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: factor,
            child: SkeletonBox(height: barHeight),
          ),
        ),
      );
    }

    return SkeletonShimmer(
      child: Column(
        children: <Widget>[
          for (var index = 0; index < _rowCount; index++)
            ListTile(
              minTileHeight: 48,
              leading: const SkeletonBox(width: 48, height: 28),
              title: lineSlot(titleLine, 0.62),
              subtitle: lineSlot(subtitleLine, 0.94),
              trailing: const SkeletonBox(width: 24, height: 24),
            ),
        ],
      ),
    );
  }
}
