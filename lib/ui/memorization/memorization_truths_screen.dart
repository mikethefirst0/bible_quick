import 'package:material_ui/material_ui.dart';

import '../../data/android_launcher_bridge.dart';
import '../../data/bible_repository.dart';
import '../../domain/book_catalog_translation.dart';
import '../../domain/memorization/memorization_catalog.dart';
import '../../domain/memorization/memory_models.dart';
import '../../domain/memorization/memory_progress.dart';
import '../../domain/models/bible_translation.dart';
import '../../domain/models/book.dart';
import '../../domain/models/verse.dart';
import '../../domain/versification_mapper.dart';
import '../app_settings_notifier.dart';
import '../app_theme.dart';
import '../bookmarks_notifier.dart';
import '../haptics.dart';
import '../fast_page_route.dart';
import '../reader_screen.dart';
import '../recent_passages_notifier.dart';
import '../widgets/responsive_container.dart';
import 'memorization_notifier.dart';

/// Reference guide listing all 9 Appendix A topics, 34 truths, and clickable
/// scripture chips that open directly in [BibleReaderPage].
class MemorizationTruthsScreen extends StatelessWidget {
  /// Creates a [MemorizationTruthsScreen].
  const MemorizationTruthsScreen({
    required this.repository,
    required this.books,
    required this.hubNotifier,
    this.bookmarksNotifier,
    this.settingsNotifier,
    this.recentPassagesNotifier,
    this.launcherBridge,
    this.onSwitchTranslation,
    this.hasNwtImported = true,
    this.importedTranslations,
    super.key,
  });

  /// SQLite repository forwarded to [BibleReaderPage].
  final BibleRepository repository;

  /// Catalog of Bible books used to format scripture references.
  final List<Book> books;

  /// Hub notifier supplying mastery status and imported-verse availability.
  final MemorizationHubNotifier hubNotifier;

  /// Optional shared bookmarks notifier.
  final BookmarksNotifier? bookmarksNotifier;

  /// Optional shared app settings notifier.
  final AppSettingsNotifier? settingsNotifier;

  /// Optional shared recent-passages notifier.
  final RecentPassagesNotifier? recentPassagesNotifier;

  /// Optional Android launcher bridge.
  final AndroidLauncherBridge? launcherBridge;

  /// Optional callback invoked when switching translation inside a reader.
  final Future<bool> Function(BibleTranslation target)? onSwitchTranslation;

  /// Whether NWT verses are currently imported in the local database.
  final bool hasNwtImported;

  /// Optional set of translations currently imported in the local database.
  final Set<BibleTranslation>? importedTranslations;

  Future<void> _openCardInReader(
    BuildContext context,
    Book book,
    MemoryCard card,
  ) async {
    final canonical = convertVerseReference(
      VerseRef(bookId: book.id, chapter: card.chapter, verse: card.firstVerse),
      from: hubNotifier.translation,
      to: BibleTranslation.nwt,
    );
    await recentPassagesNotifier?.record(
      bookId: canonical.bookId,
      chapter: canonical.chapter,
      verse: canonical.verse,
    );
    if (!context.mounted) {
      return;
    }
    await Navigator.of(context).push<void>(
      FastPageRoute<void>(
        builder: (_) => BibleReaderPage(
          repository: repository,
          book: book,
          initialChapter: card.chapter,
          highlightedVerse: card.firstVerse,
          bookmarksNotifier: bookmarksNotifier,
          settingsNotifier: settingsNotifier,
          recentPassagesNotifier: recentPassagesNotifier,
          launcherBridge: launcherBridge,
          onSwitchTranslation: onSwitchTranslation,
          hasNwtImported: hasNwtImported,
          importedTranslations: importedTranslations,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final translation = hubNotifier.translation;
    final localizedBooks = localizeBooksForTranslation(books, translation);
    final booksById = <int, Book>{for (final b in localizedBooks) b.id: b};

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.auto_awesome_rounded, size: 24),
            SizedBox(width: 8),
            Flexible(child: Text('34 библейские истины')),
          ],
        ),
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 820,
          child: ValueListenableBuilder<MemorizationHubState>(
            valueListenable: hubNotifier,
            builder: (context, hubState, _) {
              return ListView.builder(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.xxl,
                ),
                itemCount: memoryTopics.length,
                itemBuilder: (context, topicIndex) {
                  final topic = memoryTopics[topicIndex];
                  final truths = memoryTruths
                      .where((t) => t.topicId == topic.id)
                      .toList(growable: false);

                  return Card(
                    key: Key('truths_topic_card_${topic.id.name}'),
                    margin: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Text(
                            topic.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 12),
                          for (var i = 0; i < truths.length; i++) ...<Widget>[
                            _buildTruthBlock(
                              context,
                              truth: truths[i],
                              booksById: booksById,
                              progressByCardId: hubState.progressByCardId,
                              versesByCardId: hubState.versesByCardId,
                              theme: theme,
                              colorScheme: colorScheme,
                            ),
                            if (i < truths.length - 1)
                              const Divider(height: 20),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTruthBlock(
    BuildContext context, {
    required MemoryTruth truth,
    required Map<int, Book> booksById,
    required Map<String, MemoryProgress> progressByCardId,
    required Map<String, List<Verse>> versesByCardId,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    final cards = memoryCardsForTruth(truth.number);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '${truth.number}. ${truth.statement}',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            for (final rawCard in cards)
              if (localizeMemoryCardForTranslation(
                    rawCard,
                    hubNotifier.translation,
                  )
                  case final card)
                if (booksById[card.bookId] case final Book book)
                  _buildCardChip(
                    context,
                    book: book,
                    card: card,
                    isMastered: progressByCardId[card.id]?.isMastered ?? false,
                    hasImportedText: versesByCardId.containsKey(card.id),
                    colorScheme: colorScheme,
                  ),
          ],
        ),
      ],
    );
  }

  Widget _buildCardChip(
    BuildContext context, {
    required Book book,
    required MemoryCard card,
    required bool isMastered,
    required bool hasImportedText,
    required ColorScheme colorScheme,
  }) {
    final label = card.formatReference(book);
    return HapticPress(
      child: ActionChip(
        key: Key('truth_card_chip_${card.id}'),
        avatar: isMastered
            ? Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              )
            : hasImportedText
            ? const Icon(Icons.menu_book_rounded, size: 18)
            : null,
        label: Text(label),
        materialTapTargetSize: MaterialTapTargetSize.padded,
        onPressed: () => _openCardInReader(context, book, card),
      ),
    );
  }
}
