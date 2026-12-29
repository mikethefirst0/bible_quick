import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/bible_repository.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/search_hit.dart';
import '../domain/query_parser.dart';
import '../domain/search_query.dart';

/// Immutable UI state snapshot for [SearchNotifier].
class SearchState {
  /// Creates a [SearchState].
  const SearchState({
    required this.mode,
    required this.rawQuery,
    required this.parsedQuery,
    required this.results,
    required this.isLoading,
    required this.isLoadingMore,
    required this.hasMore,
    this.errorMessage,
    this.totalCount = 0,
    this.scope = SearchScope.all,
    this.allWordForms = true,
    this.compiledQuery,
  });

  /// Initial empty search state.
  const SearchState.initial({
    this.mode = SearchMode.auto,
    this.scope = SearchScope.all,
    this.allWordForms = true,
  }) : rawQuery = '',
       totalCount = 0,
       compiledQuery = null,
       parsedQuery = const EmptyQuery(),
       results = const <SearchHit>[],
       isLoading = false,
       isLoadingMore = false,
       hasMore = false,
       errorMessage = null;

  /// Active query interpretation mode.
  final SearchMode mode;

  /// Raw text currently in the search field.
  final String rawQuery;

  /// Parsed interpretation of [rawQuery] under [mode].
  final ParsedQuery parsedQuery;

  /// Loaded search hits for a [TextQuery].
  final List<SearchHit> results;

  /// Whether an initial search query is in flight.
  final bool isLoading;

  /// Whether the next page is currently loading.
  final bool isLoadingMore;

  /// Whether more results may exist beyond [results.length].
  final bool hasMore;

  /// Optional error message from a failed query.
  final String? errorMessage;

  /// Total number of matching verses for the current text query.
  final int totalCount;

  /// Part of the canon searched.
  final SearchScope scope;

  /// Whether all Russian word forms are matched (otherwise plain prefix).
  final bool allWordForms;

  /// Compiled query used for result highlighting, or `null`.
  final CompiledSearchQuery? compiledQuery;

  /// Returns a copy with overridden properties.
  SearchState copyWith({
    SearchMode? mode,
    String? rawQuery,
    ParsedQuery? parsedQuery,
    List<SearchHit>? results,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    String? errorMessage,
    bool clearError = false,
    int? totalCount,
    SearchScope? scope,
    bool? allWordForms,
    CompiledSearchQuery? compiledQuery,
  }) {
    return SearchState(
      mode: mode ?? this.mode,
      rawQuery: rawQuery ?? this.rawQuery,
      parsedQuery: parsedQuery ?? this.parsedQuery,
      results: results ?? this.results,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      totalCount: totalCount ?? this.totalCount,
      scope: scope ?? this.scope,
      allWordForms: allWordForms ?? this.allWordForms,
      compiledQuery: compiledQuery ?? this.compiledQuery,
    );
  }
}

/// Non-blocking debounced and paginated [ValueNotifier] for [SearchScreen].
class SearchNotifier extends ValueNotifier<SearchState> {
  /// Creates a [SearchNotifier].
  SearchNotifier({
    required this.repository,
    required this.parser,
    this.translation = BibleTranslation.nwt,
    this.pageSize = 100,
    this.debounceDuration = const Duration(milliseconds: 250),
    this.forceLikeFallback = false,
  }) : super(const SearchState.initial());

  /// Repository executing SQLite FTS4 / LIKE queries asynchronously.
  final BibleRepository repository;

  /// Pure parser distinguishing references from text queries.
  final QueryParser parser;

  /// Active Bible translation queried by [repository].
  final BibleTranslation translation;

  /// Maximum results fetched per page.
  final int pageSize;

  /// Debounce interval for typing full-text queries.
  final Duration debounceDuration;

  /// Testing hook to exercise LIKE fallback even when FTS4 is available.
  final bool forceLikeFallback;

  Timer? _debounceTimer;
  int _requestGeneration = 0;
  bool _disposed = false;
  List<SearchHit> _allHits = const <SearchHit>[];

  /// Updates [rawQuery], parses immediately, and debounces DB full-text queries.
  void setQuery(String rawQuery) {
    _updateQuery(rawQuery, immediate: false);
  }

  /// Re-runs the current text query immediately after an error.
  void retry() {
    if (value.parsedQuery is! TextQuery) {
      return;
    }
    _updateQuery(value.rawQuery, immediate: true);
  }

  /// Switches interpretation [mode] and re-evaluates the current query immediately.
  void setMode(SearchMode mode) {
    if (value.mode == mode) {
      return;
    }
    value = value.copyWith(mode: mode);
    _updateQuery(value.rawQuery, immediate: true);
  }

  /// Limits text search to [scope] and re-runs the current query.
  void setScope(SearchScope scope) {
    if (value.scope == scope) {
      return;
    }
    value = value.copyWith(scope: scope);
    _updateQuery(value.rawQuery, immediate: true);
  }

  /// Toggles matching of all Russian word forms and re-runs the query.
  void setAllWordForms(bool enabled) {
    if (value.allWordForms == enabled) {
      return;
    }
    value = value.copyWith(allWordForms: enabled);
    _updateQuery(value.rawQuery, immediate: true);
  }

  /// Clears the search query and cancels any pending debounce/in-flight result.
  void clear() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _requestGeneration++;
    _allHits = const <SearchHit>[];
    value = SearchState.initial(
      mode: value.mode,
      scope: value.scope,
      allWordForms: value.allWordForms,
    );
  }

  /// Reveals the next page of already ranked results.
  Future<void> loadMore() async {
    if (value.parsedQuery is! TextQuery ||
        !value.hasMore ||
        value.isLoading ||
        value.isLoadingMore) {
      return;
    }
    _publishPage(value.results.length + pageSize);
  }

  void _publishPage(int visible) {
    final count = visible.clamp(0, _allHits.length);
    value = value.copyWith(
      results: List<SearchHit>.unmodifiable(_allHits.take(count)),
      isLoading: false,
      isLoadingMore: false,
      hasMore: count < _allHits.length,
      totalCount: _allHits.length,
      clearError: true,
    );
  }

  void _updateQuery(String rawQuery, {required bool immediate}) {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    final generation = ++_requestGeneration;
    final parsed = parser.parse(rawQuery, mode: value.mode);
    _allHits = const <SearchHit>[];

    SearchState base({required bool loading, CompiledSearchQuery? compiled}) =>
        SearchState(
          mode: value.mode,
          rawQuery: rawQuery,
          parsedQuery: parsed,
          results: const <SearchHit>[],
          isLoading: loading,
          isLoadingMore: false,
          hasMore: false,
          scope: value.scope,
          allWordForms: value.allWordForms,
          compiledQuery: compiled,
        );

    switch (parsed) {
      case EmptyQuery():
      case ReferenceQuery():
      case InvalidReferenceQuery():
        value = base(loading: false);
      case TextQuery():
        final compiled = CompiledSearchQuery.compile(
          parsed.raw,
          allWordForms: value.allWordForms,
        );
        if (compiled == null) {
          value = base(loading: false);
          return;
        }
        value = base(loading: true, compiled: compiled);
        void run() {
          _pendingQuery = compiled;
          _pendingGeneration = generation;
          unawaited(_drainSearches());
        }
        if (immediate || debounceDuration == Duration.zero) {
          run();
        } else {
          _debounceTimer = Timer(debounceDuration, run);
        }
    }
  }

  CompiledSearchQuery? _pendingQuery;
  int _pendingGeneration = 0;
  bool _searchInFlight = false;

  /// Single-flight: SQLite runs queries sequentially, so stale keystrokes must
  /// not queue up ahead of the latest one. Only the newest pending query runs
  /// after the current one finishes.
  Future<void> _drainSearches() async {
    if (_searchInFlight) return;
    _searchInFlight = true;
    try {
      while (_pendingQuery != null && !_disposed) {
        final query = _pendingQuery!;
        final generation = _pendingGeneration;
        _pendingQuery = null;
        if (generation != _requestGeneration) continue;
        await _runSearch(query, generation: generation);
      }
    } finally {
      _searchInFlight = false;
    }
  }

  Future<void> _runSearch(
    CompiledSearchQuery query, {
    required int generation,
  }) async {
    try {
      final hits = await repository.searchVersesRanked(
        query,
        translation: translation,
        scope: value.scope,
        forceLikeFallback: forceLikeFallback,
      );
      if (_disposed || generation != _requestGeneration) {
        return;
      }
      _allHits = hits;
      _publishPage(pageSize);
    } catch (error) {
      if (_disposed || generation != _requestGeneration) {
        return;
      }
      value = value.copyWith(
        isLoading: false,
        isLoadingMore: false,
        hasMore: false,
        errorMessage: 'Не удалось выполнить поиск по этому запросу.',
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    super.dispose();
  }
}
