import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'widgets/empty_state_view.dart';
import 'widgets/expressive_press.dart';
import 'widgets/loading_state.dart';

import '../data/android_launcher_bridge.dart';
import '../data/bible_repository.dart';
import '../domain/book_catalog_translation.dart';
import '../domain/input_controller.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/book.dart';
import '../domain/models/search_hit.dart';
import '../domain/query_parser.dart';
import '../domain/search_query.dart';
import '../domain/search_snippet.dart';
import '../domain/versification_mapper.dart';
import 'app_settings_notifier.dart';
import 'bookmarks_notifier.dart';
import 'haptics.dart';
import 'reveal_page_route.dart';
import 'reader_screen.dart';
import 'recent_passages_notifier.dart';
import 'search_notifier.dart';
import 'tabular_figures.dart';
import 'typography.dart';
import 'widgets/list_motion.dart';
import 'widgets/recent_passages_bar.dart';
import 'widgets/responsive_container.dart';

/// Non-blocking search screen supporting both scripture references and
/// normalized full-text search with pagination and highlighted snippets.
class SearchScreen extends StatefulWidget {
  /// Creates a [SearchScreen].
  const SearchScreen({
    required this.repository,
    required this.books,
    this.maxVersesByChapter = const <({int bookId, int chapter}), int>{},
    this.bookmarksNotifier,
    this.settingsNotifier,
    this.recentPassagesNotifier,
    this.launcherBridge,
    this.debounceDuration = const Duration(milliseconds: 250),
    this.pageSize = 100,
    this.forceLikeFallback = false,
    this.onOpenPassage,
    this.translation,
    this.onSwitchTranslation,
    this.hasNwtImported = true,
    this.importedTranslations,
    super.key,
  });

  /// Repository executing SQLite FTS4 / LIKE queries.
  final BibleRepository repository;

  /// Catalog of Bible books used for reference parsing.
  final List<Book> books;

  /// Per-chapter maximum verse bounds enforced for scripture references.
  final ChapterVerseCounts maxVersesByChapter;

  /// Optional shared bookmarks notifier forwarded to [BibleReaderPage].
  final BookmarksNotifier? bookmarksNotifier;

  /// Optional shared settings notifier forwarded to [BibleReaderPage].
  final AppSettingsNotifier? settingsNotifier;

  /// Optional shared recent-passages notifier updated on navigation.
  final RecentPassagesNotifier? recentPassagesNotifier;

  /// Optional Android launcher bridge forwarded to [BibleReaderPage].
  final AndroidLauncherBridge? launcherBridge;

  /// Typing debounce duration for text queries.
  final Duration debounceDuration;

  /// Maximum hits loaded per page.
  final int pageSize;

  /// Forces LIKE fallback search when set (primarily for tests).
  final bool forceLikeFallback;

  /// Optional override invoked when selecting a passage or search hit.
  final void Function(Book book, int chapter, int? verse)? onOpenPassage;

  /// Optional active translation override (defaults to [settingsNotifier]'s translation).
  final BibleTranslation? translation;

  /// Optional callback invoked when switching translation inside [BibleReaderPage].
  final Future<bool> Function(BibleTranslation target)? onSwitchTranslation;

  /// Whether NWT verses are currently imported in the local database.
  final bool hasNwtImported;

  /// Optional set of translations currently imported in the local database.
  final Set<BibleTranslation>? importedTranslations;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final TextEditingController _textController;
  late final FocusNode _searchFocusNode;
  late final ScrollController _scrollController;
  final ScrollController _filterScrollController = ScrollController();
  bool _filterLeading = false;
  bool _filterTrailing = false;
  bool _filterEdgesScheduled = false;
  late SearchNotifier _notifier;
  late BibleTranslation _loadedTranslation;

  BibleTranslation get _effectiveTranslation =>
      widget.translation ??
      widget.settingsNotifier?.value.translation ??
      BibleTranslation.nwt;

  SearchNotifier _createSearchNotifier(BibleTranslation translation) {
    return SearchNotifier(
      repository: widget.repository,
      parser: QueryParser(
        localizeBooksForTranslation(widget.books, translation),
        maxVersesByChapter: widget.maxVersesByChapter,
      ),
      translation: translation,
      pageSize: widget.pageSize,
      debounceDuration: widget.debounceDuration,
      forceLikeFallback: widget.forceLikeFallback,
    );
  }

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
    _searchFocusNode = FocusNode();
    _scrollController = ScrollController()..addListener(_handleScroll);
    _loadedTranslation = _effectiveTranslation;
    _notifier = _createSearchNotifier(_loadedTranslation);
    if (widget.translation == null) {
      widget.settingsNotifier?.addListener(_handleSettingsChanged);
    }
  }

  void _handleSettingsChanged() {
    final nextTranslation = _effectiveTranslation;
    if (nextTranslation == _loadedTranslation || !mounted) {
      return;
    }
    final query = _textController.text;
    final mode = _notifier.value.mode;
    _notifier.dispose();
    _loadedTranslation = nextTranslation;
    _notifier = _createSearchNotifier(nextTranslation);
    _notifier.setMode(mode);
    if (query.isNotEmpty) {
      _notifier.setQuery(query);
    }
    setState(() {});
  }

  @override
  void dispose() {
    if (widget.translation == null) {
      widget.settingsNotifier?.removeListener(_handleSettingsChanged);
    }
    _scrollController
      ..removeListener(_handleScroll)
      ..dispose();
    _filterScrollController.dispose();
    _searchFocusNode.dispose();
    _textController.dispose();
    _notifier.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      _notifier.loadMore();
    }
  }

  bool _handleFilterNotification(Notification notification) {
    final ScrollMetrics? metrics = switch (notification) {
      ScrollNotification(:final metrics) => metrics,
      ScrollMetricsNotification(:final metrics) => metrics,
      _ => null,
    };
    if (metrics != null && metrics.axis == Axis.horizontal) {
      _scheduleFilterEdgesSync();
    }
    return false;
  }

  /// Measures the horizontally scrolled filter row after layout and fades
  /// whichever edge is clipped, matching the records filter row.
  void _scheduleFilterEdgesSync() {
    if (_filterEdgesScheduled) return;
    _filterEdgesScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _filterEdgesScheduled = false;
      if (!mounted || !_filterScrollController.hasClients) return;
      final ScrollPosition position = _filterScrollController.position;
      if (!position.hasContentDimensions || !position.hasViewportDimension) {
        return;
      }
      const double edgeTolerance = 0.5;
      final double maxExtent = position.maxScrollExtent;
      final double pixels = position.pixels;
      final bool leading = pixels > edgeTolerance;
      final bool trailing = maxExtent > 0 && pixels < maxExtent - edgeTolerance;
      if (leading == _filterLeading && trailing == _filterTrailing) {
        return;
      }
      setState(() {
        _filterLeading = leading;
        _filterTrailing = trailing;
      });
    });
  }

  void _editSearchQuery() {
    _searchFocusNode.requestFocus();
    final text = _textController.text;
    _textController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: text.length,
    );
  }

  Future<void> _openPassage(Book book, int chapter, int? verse) async {
    AppHaptics.tap();
    final activeTranslation = _effectiveTranslation;
    final localizedBook = localizeBookForTranslation(book, activeTranslation);
    if (widget.onOpenPassage != null) {
      widget.onOpenPassage!(localizedBook, chapter, verse);
      return;
    }

    final canonical = convertVerseReference(
      VerseRef(bookId: localizedBook.id, chapter: chapter, verse: verse ?? 1),
      from: activeTranslation,
      to: BibleTranslation.nwt,
    );

    await widget.recentPassagesNotifier?.record(
      bookId: canonical.bookId,
      chapter: canonical.chapter,
      verse: canonical.verse,
    );

    if (!mounted) {
      return;
    }

    await Navigator.of(context).push<void>(
      RevealPageRoute<void>(
        builder: (_) => BibleReaderPage(
          repository: widget.repository,
          book: localizedBook,
          initialChapter: chapter,
          highlightedVerse: verse ?? 1,
          searchQuery: _notifier.value.parsedQuery is TextQuery
              ? _notifier.value.compiledQuery
              : null,
          bookmarksNotifier: widget.bookmarksNotifier,
          settingsNotifier: widget.settingsNotifier,
          recentPassagesNotifier: widget.recentPassagesNotifier,
          launcherBridge: widget.launcherBridge,
          onSwitchTranslation: widget.onSwitchTranslation,
          hasNwtImported: widget.hasNwtImported,
          importedTranslations: widget.importedTranslations,
        ),
      ),
    );
  }

  String _formatReferenceLabel(ReferenceQuery ref) {
    final base = '${ref.book.abbr} ${ref.chapter}';
    if (ref.verse == null) {
      return base;
    }
    if (ref.endVerse != null && ref.endVerse != ref.verse) {
      return '$base:${ref.verse}-${ref.endVerse}';
    }
    return '$base:${ref.verse}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Поиск')),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 860,
          child: ValueListenableBuilder<SearchState>(
            valueListenable: _notifier,
            builder: (context, state, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      AppSpacing.xs,
                    ),
                    child: TextField(
                      key: const Key('search_input_field'),
                      controller: _textController,
                      focusNode: _searchFocusNode,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: 'Мф 6:33 или слова из текста...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: state.rawQuery.isNotEmpty
                            ? IconButton(
                                key: const Key('search_clear_button'),
                                tooltip: 'Очистить',
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () {
                                  _textController.clear();
                                  _notifier.clear();
                                },
                              )
                            : null,
                      ),
                      onChanged: _notifier.setQuery,
                      onSubmitted: (_) {
                        final parsed = _notifier.value.parsedQuery;
                        if (parsed is ReferenceQuery) {
                          _openPassage(
                            parsed.book,
                            parsed.chapter,
                            parsed.verse,
                          );
                        }
                      },
                    ),
                  ),
                  NotificationListener<Notification>(
                    onNotification: _handleFilterNotification,
                    child: RecentChipsFade(
                      key: const Key('search_filter_fade'),
                      leading: _filterLeading,
                      trailing: _filterTrailing,
                      fadeWidth: RecentPassagesBar.fadeWidth,
                      child: SizedBox(
                        height: 48,
                        child: SingleChildScrollView(
                          key: const Key('search_filter_scroll'),
                          controller: _filterScrollController,
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          child: Row(
                            children: <Widget>[
                              Center(
                                child: HapticPress(
                                  child: ChoiceChip(
                                    key: const Key('search_mode_auto'),
                                    label: const Text('Авто'),
                                    selected: state.mode == SearchMode.auto,
                                    onSelected: (_) =>
                                        _notifier.setMode(SearchMode.auto),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Center(
                                child: HapticPress(
                                  child: ChoiceChip(
                                    key: const Key('search_mode_text'),
                                    label: const Text('Текст'),
                                    selected: state.mode == SearchMode.text,
                                    onSelected: (_) =>
                                        _notifier.setMode(SearchMode.text),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Center(
                                child: HapticPress(
                                  child: ChoiceChip(
                                    key: const Key('search_mode_reference'),
                                    label: const Text('Ссылка'),
                                    selected:
                                        state.mode == SearchMode.reference,
                                    onSelected: (_) =>
                                        _notifier.setMode(SearchMode.reference),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Center(
                                child: HapticPress(
                                  child: FilterChip(
                                    key: const Key('search_word_forms_chip'),
                                    label: const Text('Все формы слова'),
                                    selected: state.allWordForms,
                                    onSelected: _notifier.setAllWordForms,
                                  ),
                                ),
                              ),
                              for (final scope
                                  in SearchScope.values) ...<Widget>[
                                const SizedBox(width: 8),
                                Center(
                                  child: HapticPress(
                                    child: ChoiceChip(
                                      key: Key('search_scope_${scope.name}'),
                                      label: Text(switch (scope) {
                                        SearchScope.all => 'Вся Библия',
                                        SearchScope.oldTestament =>
                                          'Евр. Писания',
                                        SearchScope.newTestament =>
                                          'Греч. Писания',
                                      }),
                                      selected: state.scope == scope,
                                      onSelected: (_) =>
                                          _notifier.setScope(scope),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: _buildBody(context, state, theme, colorScheme),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    SearchState state,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final parsed = state.parsedQuery;

    switch (parsed) {
      case EmptyQuery():
        return EmptyStateView(
          icon: Icons.search_rounded,
          title: 'Найдите стих',
          titleKey: const Key('search_prompt_text'),
          message: 'Введите ссылку вроде «Мф 6:33» или слова из текста стиха.',
          actionLabel: 'Ввести запрос',
          actionKey: const Key('search_prompt_action'),
          onAction: _editSearchQuery,
        );

      case InvalidReferenceQuery():
        return EmptyStateView(
          icon: Icons.edit_rounded,
          title: 'Ссылка не распознана',
          titleKey: const Key('search_invalid_reference_text'),
          message: 'Попробуйте формат «Мф 6:33» или «Ин 3:16-18».',
          actionLabel: 'Исправить запрос',
          actionKey: const Key('search_invalid_reference_action'),
          onAction: _editSearchQuery,
        );

      case ReferenceQuery():
        final referenceTitle = _formatReferenceLabel(parsed);
        return Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: Card(
                child: ListTile(
                  key: const Key('search_reference_tile'),
                  minTileHeight: 48,
                  leading: const Icon(Icons.menu_book_rounded),
                  title: Text(
                    referenceTitle,
                    style: AppTypography.reference(null),
                  ),
                  subtitle: Text(parsed.book.name),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () =>
                      _openPassage(parsed.book, parsed.chapter, parsed.verse),
                ),
              ),
            ),
          ),
        );

      case TextQuery():
        if (state.isLoading && state.results.isEmpty) {
          return DelayedLoading(
            semanticLabel: 'Поиск...',
            builder: (context) =>
                _SearchResultsSkeleton(theme: theme, colorScheme: colorScheme),
          );
        }
        if (state.errorMessage != null) {
          return EmptyStateView(
            icon: Icons.search_off_rounded,
            title: 'Поиск не удался',
            message: 'Проверьте запрос и попробуйте ещё раз.',
            actionLabel: 'Повторить',
            actionKey: const Key('search_retry_button'),
            onAction: _notifier.retry,
          );
        }
        if (state.results.isEmpty) {
          return EmptyStateView(
            icon: Icons.search_off_rounded,
            title: 'Ничего не найдено',
            titleKey: const Key('search_empty_results'),
            message: 'Попробуйте другое слово или измените условия поиска.',
            actionLabel: 'Изменить запрос',
            actionKey: const Key('search_empty_action'),
            onAction: _editSearchQuery,
          );
        }

        final showFooter = state.isLoadingMore;
        return ListView.separated(
          controller: _scrollController,
          itemCount: state.results.length + 1 + (showFooter ? 1 : 0),
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                key: const Key('search_total_count'),
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Text(
                  'Найдено стихов: ${state.totalCount}',
                  style: theme.textTheme.labelLarge
                      ?.copyWith(color: colorScheme.onSurfaceVariant)
                      .withTabularFigures,
                ),
              );
            }
            index -= 1;
            if (index >= state.results.length) {
              return DelayedLoading(
                semanticLabel: 'Загрузка следующих результатов',
                builder: (context) => const Padding(
                  padding: EdgeInsets.all(AppSpacing.lg),
                  child: Center(
                    child: CircularProgressIndicator(
                      key: Key('search_more_loading'),
                    ),
                  ),
                ),
              );
            }
            final rawHit = state.results[index];
            final localizedHit = SearchHit(
              book: localizeBookForTranslation(
                rawHit.book,
                _effectiveTranslation,
              ),
              verse: rawHit.verse,
            );
            return ListEntranceItem(
              key: ValueKey<String>(
                'search_entry_${localizedHit.verse.bookId}_'
                '${localizedHit.verse.chapter}_${localizedHit.verse.verse}',
              ),
              index: index,
              child: _SearchHitTile(
                hit: localizedHit,
                queryTokens: parsed.tokens,
                compiledQuery: state.compiledQuery,
                theme: theme,
                colorScheme: colorScheme,
                onTap: (hit) =>
                    _openPassage(hit.book, hit.verse.chapter, hit.verse.verse),
              ),
            );
          },
        );
    }
  }
}

/// Quiet skeleton with the same geometry as the search results list.
class _SearchResultsSkeleton extends StatelessWidget {
  const _SearchResultsSkeleton({
    required this.theme,
    required this.colorScheme,
  });

  final ThemeData theme;
  final ColorScheme colorScheme;

  static const int _rowCount = 6;

  @override
  Widget build(BuildContext context) {
    final labelLine = skeletonLineHeight(
      context,
      theme.textTheme.labelLarge?.copyWith(color: colorScheme.onSurfaceVariant),
    );
    final titleLine = skeletonLineHeight(
      context,
      theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    );
    final bodyLine = skeletonLineHeight(context, theme.textTheme.bodyMedium);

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
      child: ListView.separated(
        key: const Key('search_results_skeleton'),
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _rowCount + 1,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.sm,
              ),
              child: lineSlot(labelLine, 0.42),
            );
          }
          final secondLineFactor = index.isEven ? 0.82 : 0.64;
          return ListTile(
            minTileHeight: 48,
            title: lineSlot(titleLine, 0.3),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  lineSlot(bodyLine, 0.96),
                  lineSlot(bodyLine, secondLineFactor),
                ],
              ),
            ),
            trailing: const SkeletonBox(width: 24, height: 24),
          );
        },
      ),
    );
  }
}

class _SearchHitTile extends StatelessWidget {
  const _SearchHitTile({
    required this.hit,
    required this.queryTokens,
    required this.compiledQuery,
    required this.theme,
    required this.colorScheme,
    required this.onTap,
  });

  final SearchHit hit;
  final List<String> queryTokens;
  final CompiledSearchQuery? compiledQuery;
  final ThemeData theme;
  final ColorScheme colorScheme;
  final ValueChanged<SearchHit> onTap;

  @override
  Widget build(BuildContext context) {
    final snippet = buildHighlightedSnippet(
      hit.verse.text,
      queryTokens,
      maxLength: 220,
      matches: compiledQuery?.findMatches(hit.verse.text),
    );
    final spans = _buildHighlightedSpans(snippet);
    final verse = hit.verse;

    return ExpressivePress(
      pressedScale: ExpressivePress.cardScale,
      child: ListTile(
        key: Key('search_hit_${verse.bookId}_${verse.chapter}_${verse.verse}'),
        minTileHeight: 48,
        title: Text(
          '${hit.book.abbr} ${verse.chapter}:${verse.verse}',
          style: AppTypography.reference(
            theme.textTheme.titleSmall,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Text.rich(
            TextSpan(
              style: AppTypography.scripture(base: theme.textTheme.bodyMedium),
              children: spans,
            ),
          ),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => onTap(hit),
      ),
    );
  }

  List<InlineSpan> _buildHighlightedSpans(HighlightedSnippet snippet) {
    if (snippet.highlights.isEmpty) {
      return <InlineSpan>[TextSpan(text: snippet.text)];
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final range in snippet.highlights) {
      if (range.start > cursor) {
        spans.add(TextSpan(text: snippet.text.substring(cursor, range.start)));
      }
      spans.add(
        TextSpan(
          text: snippet.text.substring(range.start, range.end),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            backgroundColor: colorScheme.primaryContainer,
            color: colorScheme.onPrimaryContainer,
          ),
        ),
      );
      cursor = range.end;
    }
    if (cursor < snippet.text.length) {
      spans.add(TextSpan(text: snippet.text.substring(cursor)));
    }
    return spans;
  }
}
