import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'focus_order.dart';
import 'typography.dart';
import 'widgets/empty_state_view.dart';
import 'widgets/expressive_press.dart';

import '../data/android_launcher_bridge.dart';
import '../data/bible_repository.dart';
import '../domain/book_abbreviations.dart';
import '../domain/book_catalog_translation.dart';
import '../domain/bible_record_query.dart';
import '../domain/bookmarks_controller.dart';
import '../domain/input_controller.dart';
import '../domain/models/bible_record.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/book.dart';
import '../domain/models/bookmark.dart';
import '../domain/models/verse_highlight.dart';
import '../domain/study_notes_exporter.dart';
import '../domain/study_notes_importer.dart';
import '../domain/text_normalizer.dart';
import '../domain/versification_mapper.dart';
import 'app_settings_notifier.dart';
import 'bible_records_notifier.dart';
import 'bookmarks_notifier.dart';
import 'fast_page_route.dart';
import 'haptics.dart';
import 'reader_screen.dart';
import 'recent_passages_notifier.dart';
import 'verse_highlights_notifier.dart';
import 'widgets/bible_record_editor.dart';
import 'widgets/export_study_sheet.dart';
import 'widgets/list_motion.dart';
import 'widgets/loading_state.dart';
import 'widgets/responsive_container.dart';
import 'widgets/recent_passages_bar.dart';
import 'widgets/record_formatted_text.dart';
import 'widgets/search_match_text.dart';
import 'widgets/swipe_action.dart';
import 'widgets/verse_highlight_sheet.dart';
import 'widgets/verse_note_dialog.dart';
import 'widgets/app_surface_motion.dart';

/// Four-tab screen displaying saved bookmarks, personal notes, free-form
/// Bible records, and in-verse text highlights, with export to Markdown/JSON.
class BookmarksScreen extends StatefulWidget {
  /// Creates a [BookmarksScreen].
  const BookmarksScreen({
    required this.repository,
    required this.books,
    this.notifier,
    this.settingsNotifier,
    this.recentPassagesNotifier,
    this.launcherBridge,
    this.onOpenBookmark,
    this.copyToClipboard,
    this.pickBackupText,
    this.onSwitchTranslation,
    this.hasNwtImported = true,
    this.importedTranslations,
    this.initialTabIndex = 0,
    super.key,
  });

  /// Tab shown first: 0 bookmarks, 1 notes, 2 records (notebook), 3 highlights.
  final int initialTabIndex;

  /// SQLite repository used to load, remove, and restore study data.
  final BibleRepository repository;

  /// Catalog of Bible books used to resolve abbreviations and names.
  final List<Book> books;

  /// Optional external [BookmarksNotifier] (created and disposed locally if omitted).
  final BookmarksNotifier? notifier;

  /// Optional shared settings notifier forwarded to [BibleReaderPage].
  final AppSettingsNotifier? settingsNotifier;

  /// Optional shared recent-passages notifier updated when opening a passage.
  final RecentPassagesNotifier? recentPassagesNotifier;

  /// Optional Android launcher bridge forwarded to [BibleReaderPage] and export.
  final AndroidLauncherBridge? launcherBridge;

  /// Optional override invoked when tapping a bookmark instead of opening
  /// [BibleReaderPage].
  final void Function(Bookmark bookmark, Book book)? onOpenBookmark;

  /// Optional clipboard writer forwarded to [showExportStudySheet].
  final Future<void> Function(String text)? copyToClipboard;

  /// Optional source of the JSON text for «Восстановить из файла» (the
  /// system file chooser when omitted).
  final Future<String?> Function()? pickBackupText;

  /// Optional callback invoked when the user switches translation inside [BibleReaderPage].
  final Future<bool> Function(BibleTranslation target)? onSwitchTranslation;

  /// Whether NWT verses are currently imported in the local database.
  final bool hasNwtImported;

  /// Optional set of translations currently imported in the local database.
  final Set<BibleTranslation>? importedTranslations;

  @override
  State<BookmarksScreen> createState() => _BookmarksScreenState();
}

class _BookmarksScreenState extends State<BookmarksScreen> {
  late final BookmarksNotifier _notifier;
  late final BibleRecordsNotifier _recordsNotifier;
  late final VerseHighlightsNotifier _highlightsNotifier;
  late final ValueNotifier<Map<VerseKey, String>> _verseTextsNotifier;
  late final bool _ownsNotifier;
  late final Map<int, Book> _booksById;
  late BibleTranslation _loadedTranslation;
  bool _recordsLoading = true;
  bool _recordsError = false;
  final TextEditingController _recordSearchController = TextEditingController();
  final ScrollController _recordFilterController = ScrollController();
  bool _recordFilterLeading = false;
  bool _recordFilterTrailing = false;
  bool _recordFilterEdgesScheduled = false;
  String _recordSearchQuery = '';
  List<BibleRecord>? _recordSearchResults;
  bool _recordSearchLoading = false;
  bool _recordSearchError = false;
  int _recordSearchGeneration = 0;
  BibleRecordSort _recordSort = BibleRecordSort.updated;
  BibleRecordFilter? _recordFilter;
  final Map<String, _CollapseGhost<Bookmark>> _collapsingBookmarks =
      <String, _CollapseGhost<Bookmark>>{};
  final Map<int, _CollapseGhost<BibleRecord>> _collapsingRecords =
      <int, _CollapseGhost<BibleRecord>>{};
  int _ghostSequence = 0;

  String _bookmarkSuffix(Bookmark bookmark) =>
      '${bookmark.bookId}_${bookmark.chapter}_${bookmark.verse}';

  BibleTranslation get _activeTranslation =>
      widget.settingsNotifier?.value.translation ?? BibleTranslation.nwt;

  Book? _localizedBookById(int bookId) {
    final base = _booksById[bookId];
    return base != null
        ? localizeBookForTranslation(base, _activeTranslation)
        : null;
  }

  Bookmark _displayBookmark(Bookmark bookmark) {
    if (_activeTranslation == BibleTranslation.nwt) {
      return bookmark;
    }
    final mapped = convertVerseReference(
      VerseRef(
        bookId: bookmark.bookId,
        chapter: bookmark.chapter,
        verse: bookmark.verse,
      ),
      from: BibleTranslation.nwt,
      to: _activeTranslation,
    );
    return bookmark.copyWith(
      bookId: mapped.bookId,
      chapter: mapped.chapter,
      verse: mapped.verse,
    );
  }

  @override
  void initState() {
    super.initState();
    _booksById = <int, Book>{for (final book in widget.books) book.id: book};
    if (widget.notifier != null) {
      _notifier = widget.notifier!;
      _ownsNotifier = false;
    } else {
      _notifier = BookmarksNotifier(widget.repository);
      _ownsNotifier = true;
    }
    _recordsNotifier = BibleRecordsNotifier(widget.repository);
    _highlightsNotifier = VerseHighlightsNotifier(
      widget.repository,
      translation: _activeTranslation,
    );
    _verseTextsNotifier = ValueNotifier<Map<VerseKey, String>>(
      const <VerseKey, String>{},
    );
    _loadedTranslation = _activeTranslation;
    widget.settingsNotifier?.addListener(_handleSettingsChanged);
    _notifier.addListener(_pruneFinishedBookmarkGhosts);
    _recordsNotifier.addListener(_pruneFinishedRecordGhosts);
    _reloadAll();
    _loadRecords();
  }

  void _pruneFinishedBookmarkGhosts() {
    if (!mounted || _collapsingBookmarks.isEmpty) {
      return;
    }
    final present = <String>{
      for (final bookmark in _notifier.value) _bookmarkSuffix(bookmark),
    };
    final done = <String>[
      for (final entry in _collapsingBookmarks.entries)
        if (entry.value.finished && !present.contains(entry.key)) entry.key,
    ];
    if (done.isEmpty) {
      return;
    }
    setState(() {
      for (final suffix in done) {
        _collapsingBookmarks.remove(suffix);
      }
    });
  }

  void _pruneFinishedRecordGhosts() {
    if (!mounted || _collapsingRecords.isEmpty) {
      return;
    }
    final present = <int>{
      for (final record in _recordsNotifier.value)
        if (record.id != null) record.id!,
    };
    final done = <int>[
      for (final entry in _collapsingRecords.entries)
        if (entry.value.finished && !present.contains(entry.key)) entry.key,
    ];
    if (done.isEmpty) {
      return;
    }
    setState(() {
      for (final id in done) {
        _collapsingRecords.remove(id);
      }
    });
  }

  List<BibleRecord> _visibleRecords(List<BibleRecord> records) {
    final source = _recordSearchQuery.isNotEmpty
        ? (_recordSearchResults ?? const <BibleRecord>[])
        : records;
    return organizeBibleRecords(
      source,
      filter: _recordFilter,
      sort: _recordSort,
    ).where((r) => !_recordEditorOpen || r.id != _editorRecordId).toList();
  }

  void _startBookmarkCollapse(Bookmark bookmark) {
    final keySuffix = _bookmarkSuffix(bookmark);
    if (mounted && !_collapsingBookmarks.containsKey(keySuffix)) {
      final base = <Bookmark>[
        for (final item in _notifier.value)
          if (!_collapsingBookmarks.containsKey(_bookmarkSuffix(item))) item,
      ];
      final index = base.indexWhere(
        (item) => _bookmarkSuffix(item) == keySuffix,
      );
      if (index >= 0) {
        final rank = _registerGhost(_collapsingBookmarks.values, index);
        setState(() {
          _collapsingBookmarks[keySuffix] = _CollapseGhost<Bookmark>(
            item: bookmark,
            index: index,
            rank: rank,
            sequence: _ghostSequence++,
          );
        });
      }
    }
    _deleteWithUndo(bookmark);
  }

  void _finishBookmarkCollapse(String keySuffix) {
    if (!mounted) {
      return;
    }
    final stillStored = _notifier.value.any(
      (item) => _bookmarkSuffix(item) == keySuffix,
    );
    setState(() {
      final ghost = _collapsingBookmarks[keySuffix];
      if (ghost == null) {
        return;
      }
      ghost.finished = true;
      if (!stillStored || ghost.removalFinished) {
        _collapsingBookmarks.remove(keySuffix);
      }
    });
  }

  void _startRecordCollapse(BibleRecord record) {
    final id = record.id;
    if (id == null || !mounted || _collapsingRecords.containsKey(id)) {
      return;
    }
    final base = <BibleRecord>[
      for (final item in _visibleRecords(_recordsNotifier.value))
        if (item.id == null || !_collapsingRecords.containsKey(item.id)) item,
    ];
    final index = base.indexWhere((item) => item.id == id);
    if (index < 0) {
      return;
    }
    final rank = _registerGhost(_collapsingRecords.values, index);
    setState(() {
      _collapsingRecords[id] = _CollapseGhost<BibleRecord>(
        item: record,
        index: index,
        rank: rank,
        sequence: _ghostSequence++,
      );
    });
  }

  void _finishRecordCollapse(int id) {
    if (!mounted) {
      return;
    }
    final stillStored = _recordsNotifier.value.any((item) => item.id == id);
    setState(() {
      final ghost = _collapsingRecords[id];
      if (ghost == null) {
        return;
      }
      ghost.finished = true;
      if (!stillStored || ghost.removalFinished) {
        _collapsingRecords.remove(id);
      }
    });
  }

  Future<void> _loadRecords({bool showLoading = false}) async {
    if (showLoading && mounted) {
      setState(() {
        _recordsLoading = true;
        _recordsError = false;
      });
    }
    try {
      await _recordsNotifier.load();
      if (!mounted) {
        return;
      }
      setState(() {
        _recordsLoading = false;
        _recordsError = false;
      });
      if (_recordSearchQuery.isNotEmpty) {
        await _retryRecordSearch();
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _recordsLoading = false;
        _recordsError = true;
      });
    }
  }

  void _handleRecordSearchChanged(String value) {
    final query = value.trim();
    final generation = ++_recordSearchGeneration;
    if (query.isEmpty) {
      setState(() {
        _recordSearchQuery = '';
        _recordSearchResults = null;
        _recordSearchLoading = false;
        _recordSearchError = false;
      });
      return;
    }
    setState(() {
      _recordSearchQuery = query;
      _recordSearchLoading = true;
      _recordSearchError = false;
    });
    _executeRecordSearch(query, generation);
  }

  Future<void> _executeRecordSearch(String query, int generation) async {
    try {
      final results = await _recordsNotifier.search(query);
      if (!mounted || generation != _recordSearchGeneration) {
        return;
      }
      setState(() {
        _recordSearchResults = results;
        _recordSearchLoading = false;
        _recordSearchError = false;
      });
    } catch (_) {
      if (!mounted || generation != _recordSearchGeneration) {
        return;
      }
      setState(() {
        _recordSearchLoading = false;
        _recordSearchError = true;
      });
    }
  }

  Future<void> _retryRecordSearch() async {
    final query = _recordSearchQuery;
    if (query.isEmpty) {
      return;
    }
    final generation = ++_recordSearchGeneration;
    setState(() {
      _recordSearchLoading = true;
      _recordSearchError = false;
    });
    await _executeRecordSearch(query, generation);
  }

  void _refreshRecordListing() {
    if (_recordSearchQuery.isNotEmpty) {
      _retryRecordSearch();
    } else if (mounted) {
      setState(() {});
    }
  }

  void _clearRecordSearch() {
    _recordSearchController.clear();
    _handleRecordSearchChanged('');
  }

  Future<void> _toggleRecordPinned(BibleRecord record) async {
    final id = record.id;
    if (id == null) {
      return;
    }
    try {
      await _recordsNotifier.setPinned(id, !record.pinned);
      if (!mounted) {
        return;
      }
      _refreshRecordListing();
    } catch (_) {
      if (!mounted) {
        return;
      }
      _showRecordMessage('Не удалось изменить закрепление');
    }
  }

  void _handleSettingsChanged() {
    if (!mounted) return;
    final nextTranslation = _activeTranslation;
    final translationChanged = nextTranslation != _loadedTranslation;
    if (translationChanged) {
      _loadedTranslation = nextTranslation;
    }
    // Record cards and the open editor follow the live-links setting, so
    // rebuild on every settings change, not only on a translation switch.
    setState(() {});
    if (translationChanged) {
      _reloadAll();
    }
  }

  Future<void> _reloadAll() async {
    final translation = _activeTranslation;
    _loadedTranslation = translation;
    _highlightsNotifier.setTranslation(translation);
    await _notifier.load();
    await _highlightsNotifier.loadAll();
    final keys = <VerseKey>{
      for (final h in _highlightsNotifier.value)
        (bookId: h.bookId, chapter: h.chapter, verse: h.verse),
    };
    final texts = await widget.repository.loadVerseTextsForKeys(
      keys,
      translation: translation,
    );
    if (!mounted) {
      return;
    }
    _verseTextsNotifier.value = Map<VerseKey, String>.unmodifiable(texts);
    setState(() {});
  }

  @override
  void dispose() {
    widget.settingsNotifier?.removeListener(_handleSettingsChanged);
    _notifier.removeListener(_pruneFinishedBookmarkGhosts);
    _recordsNotifier.removeListener(_pruneFinishedRecordGhosts);
    _recordSearchController.dispose();
    _recordFilterController.dispose();
    _recordsNotifier.dispose();
    _highlightsNotifier.dispose();
    _verseTextsNotifier.dispose();
    if (_ownsNotifier) {
      _notifier.dispose();
    }
    super.dispose();
  }

  Future<void> _openPassage({
    required int bookId,
    required int chapter,
    required int verse,
  }) async {
    final rawBook =
        _booksById[bookId] ?? await widget.repository.getBookById(bookId);
    if (!mounted || rawBook == null) {
      return;
    }
    AppHaptics.tap();
    final translation = _activeTranslation;
    final book = localizeBookForTranslation(rawBook, translation);
    final canonical = convertVerseReference(
      VerseRef(bookId: book.id, chapter: chapter, verse: verse),
      from: translation,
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
      FastPageRoute<void>(
        builder: (_) => BibleReaderPage(
          repository: widget.repository,
          book: book,
          initialChapter: chapter,
          highlightedVerse: verse,
          bookmarksNotifier: _notifier,
          settingsNotifier: widget.settingsNotifier,
          recentPassagesNotifier: widget.recentPassagesNotifier,
          launcherBridge: widget.launcherBridge,
          onSwitchTranslation: widget.onSwitchTranslation,
          hasNwtImported: widget.hasNwtImported,
          importedTranslations: widget.importedTranslations,
        ),
      ),
    );
    await _reloadAll();
  }

  Future<void> _openBookmark(Bookmark bookmark) async {
    final mapped = _displayBookmark(bookmark);
    final book =
        _localizedBookById(mapped.bookId) ??
        await widget.repository.getBookById(mapped.bookId);
    if (!mounted || book == null) {
      return;
    }

    if (widget.onOpenBookmark != null) {
      AppHaptics.tap();
      widget.onOpenBookmark!(mapped, book);
      return;
    }

    await _openPassage(
      bookId: book.id,
      chapter: mapped.chapter,
      verse: mapped.verse,
    );
  }

  /// Record open in the inline editor; `null` with [_recordEditorOpen] means a
  /// new record.
  BibleRecord? _editingRecord;
  bool _recordEditorOpen = false;

  /// Id of the record shown in the inline editor (set after the first
  /// autosave of a new record); its regular card is hidden meanwhile.
  int? _editorRecordId;

  void _createRecord() {
    setState(() {
      _editingRecord = null;
      _editorRecordId = null;
      _recordEditorOpen = true;
    });
  }

  void _editRecord(BibleRecord record) {
    setState(() {
      _editingRecord = record;
      _editorRecordId = record.id;
      _recordEditorOpen = true;
    });
  }

  void _closeRecordEditor() {
    if (!mounted) return;
    setState(() {
      _recordEditorOpen = false;
      _editingRecord = null;
      _editorRecordId = null;
    });
    _refreshRecordListing();
  }

  Future<BibleRecord> _autosaveRecord(BibleRecordDraft draft, int? id) async {
    final saved = await _recordsNotifier.save(
      id: id,
      text: draft.text,
      title: draft.title,
      folder: draft.folder,
      tags: draft.tags,
    );
    if (mounted && _editorRecordId != saved.id) {
      setState(() => _editorRecordId = saved.id);
    }
    return saved;
  }

  /// Plain text of the verses in [reference] for the active translation.
  Future<String?> _loadPassageText(ScriptureReference reference) async {
    final first = reference.verse;
    if (first == null) return null;
    final last = reference.endVerse ?? first;
    final verses = await widget.repository.getVerses(
      reference.book.id,
      reference.chapter,
      <int>[for (var v = first; v <= last; v++) v],
      translation: _activeTranslation,
    );
    if (verses.isEmpty) return null;
    return verses.map((v) => v.text.trim()).join(' ');
  }

  Future<void> _deleteRecordFromEditor(int id) async {
    BibleRecord? record;
    for (final item in _recordsNotifier.value) {
      if (item.id == id) {
        record = item;
        break;
      }
    }
    if (record != null) {
      await _deleteRecordWithUndo(record, collapse: false);
      return;
    }
    try {
      await _recordsNotifier.remove(id);
      if (mounted) _showRecordMessage('Запись удалена');
    } catch (_) {
      if (mounted) _showRecordMessage('Не удалось удалить запись');
    }
  }

  Future<void> _copyRecord(BibleRecord record) async {
    await Clipboard.setData(
      ClipboardData(
        text: bibleRecordPlainText(
          title: record.title,
          text: record.text,
          folder: record.folder,
          tags: record.tags,
        ),
      ),
    );
    if (mounted) _showRecordMessage('Запись скопирована');
  }

  Future<void> _duplicateRecord(BibleRecord record) async {
    try {
      final title = record.title.trim();
      await _recordsNotifier.save(
        text: record.text,
        title: title.isEmpty ? '' : '$title (копия)',
        folder: record.folder,
        tags: record.tags,
      );
      if (mounted) {
        AppHaptics.confirm();
        _showRecordMessage('Создана копия записи');
      }
    } catch (_) {
      AppHaptics.reject();
      if (mounted) _showRecordMessage('Не удалось создать копию');
    }
  }

  Future<bool> _confirmDeleteRecord(BibleRecord record) async {
    final title = record.title.trim();
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('record_delete_dialog'),
        icon: const Icon(Icons.delete_outline_rounded),
        title: const Text('Удалить запись?'),
        content: Text(
          title.isEmpty
              ? 'Запись будет удалена. Отменить можно сразу после удаления.'
              : '«$title» будет удалена. Отменить можно сразу после удаления.',
        ),
        actions: <Widget>[
          ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Оставить'),
            ),
          ),
          ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: FilledButton.tonal(
              key: const Key('record_delete_confirm_button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Удалить'),
            ),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  /// Deletes [record] and offers to restore it from the snackbar.
  ///
  /// When [collapse] is true the card stays on screen as an invisible ghost
  /// until the defaultSpatial collapse finishes, while the record is already
  /// removed from storage.
  Future<void> _deleteRecordWithUndo(
    BibleRecord record, {
    bool collapse = true,
  }) async {
    final id = record.id;
    if (id == null) return;
    if (collapse) _startRecordCollapse(record);
    try {
      final removed = await _recordsNotifier.remove(id);
      if (!removed) {
        if (mounted) {
          setState(() => _collapsingRecords.remove(id));
          _showRecordMessage('Не удалось удалить запись');
        }
        return;
      }
      if (mounted) {
        final ghost = _collapsingRecords[id];
        if (ghost != null) ghost.removalFinished = true;
      }
    } catch (_) {
      if (mounted) {
        setState(() => _collapsingRecords.remove(id));
        _showRecordMessage('Не удалось удалить запись');
      }
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Запись удалена'),
          action: SnackBarAction(
            label: 'Отменить',
            onPressed: () {
              if (mounted) {
                setState(() => _collapsingRecords.remove(id));
              }
              _recordsNotifier.save(
                text: record.text,
                title: record.title,
                folder: record.folder,
                tags: record.tags,
                pinned: record.pinned,
              );
            },
          ),
        ),
      );
  }

  void _showRecordMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openRecordReference(ScriptureReference reference) async {
    final mapped = convertVerseReference(
      VerseRef(
        bookId: reference.book.id,
        chapter: reference.chapter,
        verse: reference.verse ?? 1,
      ),
      from: BibleTranslation.nwt,
      to: _activeTranslation,
    );
    await _openPassage(
      bookId: mapped.bookId,
      chapter: mapped.chapter,
      verse: mapped.verse,
    );
  }

  Future<void> _deleteWithUndo(Bookmark bookmark) async {
    final keySuffix = _bookmarkSuffix(bookmark);
    try {
      await _notifier.remove(
        bookId: bookmark.bookId,
        chapter: bookmark.chapter,
        verse: bookmark.verse,
      );
      if (mounted) {
        final ghost = _collapsingBookmarks[keySuffix];
        if (ghost != null) ghost.removalFinished = true;
      }
    } catch (_) {
      if (mounted) {
        setState(() => _collapsingBookmarks.remove(keySuffix));
        _showRecordMessage('Не удалось удалить закладку');
      }
      return;
    }
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Закладка удалена'),
          action: SnackBarAction(
            label: 'Отменить',
            onPressed: () {
              if (mounted) {
                setState(() => _collapsingBookmarks.remove(keySuffix));
              }
              _notifier.add(
                bookId: bookmark.bookId,
                chapter: bookmark.chapter,
                verse: bookmark.verse,
                note: bookmark.note,
                createdAt: bookmark.createdAt,
              );
            },
          ),
        ),
      );
  }

  Future<void> _editBookmarkNote(Bookmark bookmark, Book? book) async {
    final display = _displayBookmark(bookmark);
    final localizedBook = book != null
        ? localizeBookForTranslation(book, _activeTranslation)
        : null;
    final referenceTitle = localizedBook != null
        ? BookmarksController.formatReference(display, localizedBook)
        : 'Книга ${display.bookId} ${display.chapter}:${display.verse}';
    final result = await showVerseNoteDialog(
      context,
      referenceTitle: referenceTitle,
      initialNote: bookmark.note,
    );
    if (!mounted || result == null) {
      return;
    }

    await _notifier.saveNote(
      bookId: bookmark.bookId,
      chapter: bookmark.chapter,
      verse: bookmark.verse,
      note: result.note,
    );
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result.note != null ? 'Заметка сохранена' : 'Заметка удалена',
          ),
        ),
      );
  }

  /// Adds what is missing from a JSON export; returns the message to show.
  Future<String> _restoreFromBackup(String raw) async {
    final backup = parseStudyBackupJson(raw);
    // Old exports do not name their translation: assume the active one.
    final translation = BibleTranslation.values.firstWhere(
      (t) => t.id == backup.translationId,
      orElse: () => _activeTranslation,
    );
    final plan = planStudyRestore(
      backup,
      translation: translation,
      existingBookmarks: _notifier.value,
      existingHighlights: await widget.repository.listAllHighlights(
        translation: translation,
      ),
      existingRecords: _recordsNotifier.value,
    );
    for (final bookmark in plan.bookmarks) {
      await _notifier.add(
        bookId: bookmark.bookId,
        chapter: bookmark.chapter,
        verse: bookmark.verse,
        note: bookmark.note,
        createdAt: bookmark.createdAt,
      );
    }
    for (final highlight in plan.highlights) {
      await widget.repository.addVerseHighlight(
        bookId: highlight.bookId,
        chapter: highlight.chapter,
        verse: highlight.verse,
        startOffset: highlight.startOffset,
        endOffset: highlight.endOffset,
        color: highlight.color,
        translation: translation,
        createdAt: highlight.createdAt,
      );
    }
    for (final record in plan.records) {
      await widget.repository.addBibleRecord(
        text: record.text,
        title: record.title,
        folder: record.folder,
        tags: record.tags,
        pinned: record.pinned,
        createdAt: record.createdAt,
        updatedAt: record.updatedAt,
      );
    }
    if (mounted) {
      await _reloadAll();
      await _loadRecords();
    }
    final added =
        plan.bookmarks.length + plan.highlights.length + plan.records.length;
    if (added == 0) {
      if (plan.skipped == 0) {
        return backup.records.isEmpty
            ? 'В файле нет закладок, заметок и выделений'
            : 'В файле нет закладок, заметок, выделений и записей';
      }
      return 'Всё из файла уже есть: ${plan.skipped}';
    }
    final base =
        'Восстановлено: закладок и заметок ${plan.bookmarks.length}, '
        'выделений ${plan.highlights.length}'
        '${plan.records.isNotEmpty ? ', записей ${plan.records.length}' : ''}';
    return '$base${plan.skipped > 0 ? '. Уже было: ${plan.skipped}' : ''}';
  }

  Future<void> _openExport() {
    final translation = _activeTranslation;
    final exportBooks = localizeBooksForTranslation(widget.books, translation);
    final exportBookmarks = <Bookmark>[
      for (final bookmark in _notifier.value) _displayBookmark(bookmark),
    ];
    return showExportStudySheet(
      context,
      repository: widget.repository,
      books: exportBooks,
      bookmarks: exportBookmarks,
      highlights: _highlightsNotifier.value,
      records: _recordsNotifier.value,
      translation: translation,
      launcherBridge: widget.launcherBridge,
      copyToClipboard: widget.copyToClipboard,
      onRestore: _restoreFromBackup,
      pickBackupText: widget.pickBackupText,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return DefaultTabController(
      length: 4,
      initialIndex: widget.initialTabIndex.clamp(0, 3),
      // Deterministic Tab order: app bar and tabs first, then list content.
      child: AppFocusTraversalGroup(
        child: Scaffold(
          // I1: the record editor owns the whole screen. App bar and tabs are
          // hidden while it is open, and Scaffold resizes the body above the
          // keyboard, so the editor spans from the top safe area down to the
          // keyboard instead of sharing height with the list chrome.
          appBar: _recordEditorOpen
              ? null
              : AppBar(
                  title: const Text('Закладки и заметки'),
                  actions: <Widget>[
                    IconButton(
                      key: const Key('export_study_data_button'),
                      tooltip: 'Экспорт и восстановление заметок',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: const Icon(Icons.ios_share_rounded),
                      onPressed: _openExport,
                    ),
                  ],
                  bottom: const TabBar(
                    key: Key('records_tab_bar'),
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    padding: EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                    labelPadding: EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    tabs: <Tab>[
                      Tab(key: Key('tab_bookmarks'), text: 'Закладки'),
                      Tab(key: Key('tab_notes'), text: 'Заметки'),
                      Tab(key: Key('tab_records'), text: 'Записи'),
                      Tab(key: Key('tab_highlights'), text: 'Выделения'),
                    ],
                  ),
                ),
          body: SafeArea(
            child: ResponsiveContainer(
              maxWidth: 860,
              child: _recordEditorOpen
                  ? _buildRecordEditorPage()
                  : TabBarView(
                      children: <Widget>[
                        _buildBookmarksTab(colorScheme),
                        _buildNotesTab(theme),
                        _buildRecordsTab(theme),
                        _buildHighlightsTab(theme),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBookmarksTab(ColorScheme colorScheme) {
    return ValueListenableBuilder<List<Bookmark>>(
      valueListenable: _notifier,
      builder: (context, bookmarks, _) {
        final base = <Bookmark>[
          for (final bookmark in bookmarks)
            if (!_collapsingBookmarks.containsKey(_bookmarkSuffix(bookmark)))
              bookmark,
        ];
        if (base.isEmpty && _collapsingBookmarks.isEmpty) {
          return EmptyStateView(
            icon: Icons.bookmark_border_rounded,
            title: 'Закладок пока нет',
            titleKey: const Key('bookmarks_empty_text'),
            message: 'Отметьте стих, к которому хочется вернуться, — он появится здесь.',
            actionLabel: 'К стихам',
            actionKey: const Key('bookmarks_empty_action'),
            onAction: () => Navigator.of(context).maybePop(),
          );
        }
        final rows = _mergeGhostRows<Bookmark>(
          base,
          _collapsingBookmarks.values,
        );

        return ListView.separated(
          itemCount: rows.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final row = rows[index];
            final bookmark = row.item;
            final isGhost = row.ghost;
            final display = _displayBookmark(bookmark);
            final book = _localizedBookById(display.bookId);
            final title = book != null
                ? BookmarksController.formatReference(display, book)
                : 'Книга ${display.bookId} ${display.chapter}:${display.verse}';
            final trimmedNote = BookmarksController.normalizeNote(
              bookmark.note,
            );
            final hasNote = trimmedNote != null;
            final subtitleParts = <String>[
              if (book != null) book.name,
              if (hasNote) trimmedNote,
            ];

            final keySuffix = _bookmarkSuffix(bookmark);
            final tile = ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: ListTile(
                key: Key('bookmark_tile_$keySuffix'),
                minTileHeight: 48,
                leading: const Icon(Icons.bookmark_rounded),
                title: Text(title, style: AppTypography.reference(null)),
                subtitle: subtitleParts.isNotEmpty
                    ? Text(
                        subtitleParts.join(' · '),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      )
                    : null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      key: Key('bookmark_note_button_$keySuffix'),
                      tooltip: hasNote
                          ? 'Изменить заметку'
                          : 'Добавить заметку',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: Icon(
                        hasNote
                            ? Icons.edit_note_rounded
                            : Icons.note_add_rounded,
                      ),
                      onPressed: () => _editBookmarkNote(bookmark, book),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                onTap: () => _openBookmark(bookmark),
              ),
            );

            return ListEntranceItem(
              key: ValueKey<String>('bookmark_entry_$keySuffix'),
              index: index,
              child: CollapsibleListItem(
                key: ValueKey<String>('bookmark_collapse_$keySuffix'),
                collapsing: isGhost,
                onCollapsed: () => _finishBookmarkCollapse(keySuffix),
                child: isGhost
                    ? Opacity(opacity: 0, child: tile)
                    : AppSwipeAction(
                        key: Key('bookmark_dismiss_$keySuffix'),
                        background: Container(
                          color: colorScheme.errorContainer,
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xl,
                          ),
                          child: Icon(
                            Icons.delete_rounded,
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                        onDismissed: () => _startBookmarkCollapse(bookmark),
                        child: tile,
                      ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildNotesTab(ThemeData theme) {
    return ValueListenableBuilder<List<Bookmark>>(
      valueListenable: _notifier,
      builder: (context, bookmarks, _) {
        final withNotes = bookmarks
            .where((b) => BookmarksController.normalizeNote(b.note) != null)
            .toList(growable: false);
        if (withNotes.isEmpty) {
          return EmptyStateView(
            icon: Icons.edit_note_rounded,
            title: 'Заметок пока нет',
            titleKey: const Key('notes_empty_text'),
            message:
                'Добавьте заметку к стиху из его меню — она останется здесь.',
            actionLabel: 'К стихам',
            actionKey: const Key('notes_empty_action'),
            onAction: () => Navigator.of(context).maybePop(),
          );
        }

        return ListView.separated(
          itemCount: withNotes.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final bookmark = withNotes[index];
            final display = _displayBookmark(bookmark);
            final book = _localizedBookById(display.bookId);
            final title = book != null
                ? BookmarksController.formatReference(display, book)
                : 'Книга ${display.bookId} ${display.chapter}:${display.verse}';
            final noteText = BookmarksController.normalizeNote(bookmark.note)!;
            final keySuffix = _bookmarkSuffix(bookmark);

            return ListEntranceItem(
              key: ValueKey<String>('note_entry_$keySuffix'),
              index: index,
              child: ExpressivePress(
                pressedScale: ExpressivePress.cardScale,
                child: ListTile(
                  key: Key('note_tile_$keySuffix'),
                  minTileHeight: 48,
                  leading: const Icon(Icons.sticky_note_2_rounded),
                  title: Text(
                    book != null ? '$title · ${book.name}' : title,
                    style: AppTypography.reference(theme.textTheme.titleSmall)
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(noteText),
                  ),
                  trailing: IconButton(
                    key: Key('note_edit_button_$keySuffix'),
                    tooltip: 'Изменить заметку',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.edit_note_rounded),
                    onPressed: () => _editBookmarkNote(bookmark, book),
                  ),
                  onTap: () => _openBookmark(bookmark),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildRecordsTab(ThemeData theme) {
    if (_recordEditorOpen) {
      // The editor replaces the tab body and owns system back: it flushes
      // pending edits and closes itself.
      return _buildRecordEditorPage();
    }
    return ValueListenableBuilder<List<BibleRecord>>(
      valueListenable: _recordsNotifier,
      builder: (context, records, _) {
        return CustomScrollView(
          key: const Key('records_scroll_view'),
          slivers: <Widget>[
            SliverToBoxAdapter(child: _buildRecordsHeader()),
            ..._buildRecordsSlivers(theme, records),
          ],
        );
      },
    );
  }

  /// Search field and the «Новая запись» / sort row. They live inside the
  /// scroll view (not pinned), so scrolling the list frees the screen for
  /// records and scrolling back to the top brings them back.
  Widget _buildRecordsHeader() {
    return Column(
      key: const Key('records_header'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            0,
          ),
          child: TextField(
            key: const Key('record_search_input'),
            controller: _recordSearchController,
            textInputAction: TextInputAction.search,
            onChanged: _handleRecordSearchChanged,
            decoration: InputDecoration(
              hintText: 'Поиск по записям',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _recordSearchQuery.isNotEmpty
                  ? IconButton(
                      key: const Key('record_search_clear_button'),
                      tooltip: 'Очистить поиск',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: _clearRecordSearch,
                    )
                  : null,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                vertical: AppSpacing.md,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: ExpressivePress(
                  pressedScale: ExpressivePress.cardScale,
                  child: FilledButton.icon(
                    key: const Key('add_bible_record_button'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _createRecord,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Новая запись'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              PopupMenuButton<BibleRecordSort>(
                key: const Key('record_sort_button'),
                tooltip: 'Сортировка',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.sort_rounded),
                initialValue: _recordSort,
                onSelected: (value) => setState(() => _recordSort = value),
                itemBuilder: (menuContext) => <PopupMenuEntry<BibleRecordSort>>[
                  _recordSortMenuItem(
                    sort: BibleRecordSort.updated,
                    key: 'record_sort_updated',
                    label: 'По дате изменения',
                  ),
                  _recordSortMenuItem(
                    sort: BibleRecordSort.created,
                    key: 'record_sort_created',
                    label: 'По дате создания',
                  ),
                  _recordSortMenuItem(
                    sort: BibleRecordSort.title,
                    key: 'record_sort_title',
                    label: 'По названию',
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Full-height editor shown instead of the list: new record or editing an
  /// existing one.
  Widget _buildRecordEditorPage() {
    return BibleRecordEditor(
      key: ValueKey<int?>(_editingRecord?.id),
      books: widget.books,
      record: _editingRecord,
      onSave: _autosaveRecord,
      onDelete: _deleteRecordFromEditor,
      onClose: _closeRecordEditor,
      loadPassageText: _loadPassageText,
      autoVerseText:
          widget.settingsNotifier?.value.notebookAutoVerseText ?? true,
      onAutoVerseTextChanged: widget.settingsNotifier?.setNotebookAutoVerseText,
      liveLinks: widget.settingsNotifier?.value.notebookLiveLinks ?? true,
      onOpenReference: _openRecordReference,
      // This context sits above the Scaffold, whose body gets its bottom
      // viewInsets removed by resizeToAvoidBottomInset.
      keyboardVisible: MediaQuery.viewInsetsOf(context).bottom > 0,
    );
  }

  PopupMenuItem<BibleRecordSort> _recordSortMenuItem({
    required BibleRecordSort sort,
    required String key,
    required String label,
  }) {
    final selected = _recordSort == sort;
    return PopupMenuItem<BibleRecordSort>(
      key: Key(key),
      value: sort,
      child: Row(
        children: <Widget>[
          Icon(selected ? Icons.check_rounded : Icons.sort_rounded, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(label)),
        ],
      ),
    );
  }

  bool _handleRecordFilterNotification(Notification notification) {
    final ScrollMetrics? metrics = switch (notification) {
      ScrollNotification(:final metrics) => metrics,
      ScrollMetricsNotification(:final metrics) => metrics,
      _ => null,
    };
    if (metrics != null && metrics.axis == Axis.horizontal) {
      _scheduleRecordFilterEdgesSync();
    }
    return false;
  }

  /// Measures the horizontally scrolled filter row after layout and fades
  /// whichever edge is clipped, matching the recent-chips row on home.
  void _scheduleRecordFilterEdgesSync() {
    if (_recordFilterEdgesScheduled) return;
    _recordFilterEdgesScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _recordFilterEdgesScheduled = false;
      if (!mounted || !_recordFilterController.hasClients) return;
      final ScrollPosition position = _recordFilterController.position;
      if (!position.hasContentDimensions || !position.hasViewportDimension) {
        return;
      }
      const double edgeTolerance = 0.5;
      final double maxExtent = position.maxScrollExtent;
      final double pixels = position.pixels;
      final bool leading = pixels > edgeTolerance;
      final bool trailing = maxExtent > 0 && pixels < maxExtent - edgeTolerance;
      if (leading == _recordFilterLeading &&
          trailing == _recordFilterTrailing) {
        return;
      }
      setState(() {
        _recordFilterLeading = leading;
        _recordFilterTrailing = trailing;
      });
    });
  }

  List<Widget> _buildRecordsSlivers(
    ThemeData theme,
    List<BibleRecord> records,
  ) {
    final colorScheme = theme.colorScheme;
    if (_recordsLoading) {
      return <Widget>[
        SliverFillRemaining(
          child: DelayedLoading(
            semanticLabel: 'Загрузка записей',
            builder: (context) => _RecordsListSkeleton(
              key: const Key('bible_records_loading'),
              theme: theme,
            ),
          ),
        ),
      ];
    }
    if (_recordsError) {
      return <Widget>[
        SliverFillRemaining(
          child: EmptyStateView(
            icon: Icons.cloud_off_rounded,
            title: 'Не удалось загрузить записи',
            message: 'Попробуйте открыть список ещё раз.',
            actionLabel: 'Повторить',
            actionKey: const Key('bible_records_retry_button'),
            onAction: () => _loadRecords(showLoading: true),
          ),
        ),
      ];
    }
    if (records.isEmpty && _collapsingRecords.isEmpty) {
      return <Widget>[
        const SliverFillRemaining(
          child: EmptyStateView(
            icon: Icons.menu_book_rounded,
            title: 'Записей пока нет',
            titleKey: Key('bible_records_empty_text'),
            message:
                'Нажмите «Новая запись». Ссылка вида «MF 6 33» '
                'станет «Матфея 6:33».',
          ),
        ),
      ];
    }

    final folders = bibleRecordFolders(records);
    final tags = bibleRecordTags(records);
    final hasFilterChips = folders.isNotEmpty || tags.isNotEmpty;
    if (hasFilterChips) {
      _scheduleRecordFilterEdgesSync();
    }

    if (_recordSearchLoading) {
      return <Widget>[
        if (hasFilterChips) _buildRecordFilterSliver(folders, tags),
        SliverFillRemaining(
          child: DelayedLoading(
            semanticLabel: 'Поиск записей',
            builder: (context) => _RecordsListSkeleton(
              key: const Key('records_search_loading'),
              theme: theme,
            ),
          ),
        ),
      ];
    }
    if (_recordSearchError) {
      return <Widget>[
        if (hasFilterChips) _buildRecordFilterSliver(folders, tags),
        SliverFillRemaining(
          child: EmptyStateView(
            icon: Icons.search_off_rounded,
            title: 'Не удалось выполнить поиск',
            message: 'Попробуйте повторить поиск по этому запросу.',
            actionLabel: 'Повторить',
            actionKey: const Key('records_search_retry_button'),
            onAction: _retryRecordSearch,
          ),
        ),
      ];
    }

    final visible = _visibleRecords(records);
    final base = <BibleRecord>[
      for (final record in visible)
        if (record.id == null || !_collapsingRecords.containsKey(record.id))
          record,
    ];
    final rows = _mergeGhostRows<BibleRecord>(base, _collapsingRecords.values);

    if (visible.isEmpty && _collapsingRecords.isEmpty) {
      return <Widget>[
        if (hasFilterChips) _buildRecordFilterSliver(folders, tags),
        SliverFillRemaining(child: _buildRecordsEmptyState()),
      ];
    }

    return <Widget>[
      if (hasFilterChips) _buildRecordFilterSliver(folders, tags),
      SliverPadding(
        padding: const EdgeInsets.only(
          top: AppSpacing.xs,
          bottom: AppSpacing.xxl,
        ),
        sliver: SliverList.separated(
          itemCount: rows.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, rowIndex) {
            final row = rows[rowIndex];
            final record = row.item;
            final recordId = record.id ?? 0;
            final isGhost = row.ghost;
            final card = _buildRecordCard(theme, record, recordId);
            return ListEntranceItem(
              key: ValueKey<String>('record_entry_$recordId'),
              index: rowIndex,
              child: CollapsibleListItem(
                key: ValueKey<String>('record_collapse_$recordId'),
                collapsing: isGhost,
                onCollapsed: () => _finishRecordCollapse(recordId),
                child: isGhost
                    ? Opacity(opacity: 0, child: card)
                    : AppSwipeAction(
                        key: Key('record_dismiss_$recordId'),
                        onConfirmDismiss: () => _confirmDeleteRecord(record),
                        onDismissed: () => _deleteRecordWithUndo(record),
                        background: Container(
                          margin: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xxl,
                          ),
                          alignment: Alignment.centerRight,
                          decoration: BoxDecoration(
                            color: colorScheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.delete_outline_rounded,
                            color: colorScheme.onErrorContainer,
                          ),
                        ),
                        child: card,
                      ),
              ),
            );
          },
        ),
      ),
    ];
  }

  Widget _buildRecordsEmptyState() {
    final filter = _recordFilter;
    final filterValue = filter?.value.trim() ?? '';
    if (_recordSearchQuery.isNotEmpty) {
      if (filter != null) {
        final isFolder = filter.kind == BibleRecordFilterKind.folder;
        return EmptyStateView(
          icon: Icons.search_off_rounded,
          title: isFolder
              ? 'В папке «$filterValue» ничего не найдено'
              : 'С тегом #$filterValue ничего не найдено',
          titleKey: const Key('records_search_empty_text'),
          message: isFolder
              ? 'Измените запрос или очистите поиск — выбранная папка сохранится.'
              : 'Измените запрос или очистите поиск — выбранный тег сохранится.',
          actionLabel: 'Очистить поиск',
          actionKey: const Key('records_search_empty_action'),
          onAction: _clearRecordSearch,
        );
      }
      return EmptyStateView(
        icon: Icons.search_off_rounded,
        title: 'Ничего не найдено',
        titleKey: const Key('records_search_empty_text'),
        message: 'Измените запрос или очистите поиск.',
        actionLabel: 'Очистить поиск',
        actionKey: const Key('records_search_empty_action'),
        onAction: _clearRecordSearch,
      );
    }

    if (filter != null) {
      final isFolder = filter.kind == BibleRecordFilterKind.folder;
      return EmptyStateView(
        icon: isFolder
            ? Icons.folder_open_rounded
            : Icons.filter_alt_off_rounded,
        title: isFolder
            ? 'Папка «$filterValue» пуста'
            : 'Нет записей с тегом #$filterValue',
        titleKey: const Key('records_filter_empty_text'),
        message: isFolder
            ? 'В этой папке пока нет записей. Сбросьте фильтр или добавьте запись в неё.'
            : 'Сбросьте фильтр или добавьте запись с этим тегом.',
        actionLabel: 'Сбросить фильтр',
        actionKey: const Key('records_reset_filter_button'),
        onAction: () => setState(() => _recordFilter = null),
      );
    }

    return EmptyStateView(
      icon: Icons.filter_alt_off_rounded,
      title: 'Нет записей по фильтру',
      titleKey: const Key('records_filter_empty_text'),
      message: 'Выберите другую папку или тег.',
      actionLabel: 'Сбросить фильтр',
      actionKey: const Key('records_reset_filter_button'),
      onAction: () => setState(() => _recordFilter = null),
    );
  }

  Widget _buildRecordFilterSliver(List<String> folders, List<String> tags) {
    return SliverToBoxAdapter(
      child: NotificationListener<Notification>(
        onNotification: _handleRecordFilterNotification,
        child: RecentChipsFade(
          key: const Key('records_filter_fade'),
          leading: _recordFilterLeading,
          trailing: _recordFilterTrailing,
          fadeWidth: RecentPassagesBar.fadeWidth,
          child: SingleChildScrollView(
            key: const Key('records_filter_scroll'),
            controller: _recordFilterController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.xs,
            ),
            child: Row(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: HapticPress(
                    child: ChoiceChip(
                      key: const Key('record_filter_all'),
                      label: const Text('Все'),
                      selected: _recordFilter == null,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      onSelected: (_) => setState(() => _recordFilter = null),
                    ),
                  ),
                ),
                for (final folder in folders)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: HapticPress(
                      child: ChoiceChip(
                        key: Key('record_filter_folder_$folder'),
                        label: Text(folder),
                        selected:
                            _recordFilter == BibleRecordFilter.folder(folder),
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (_) {
                          final filter = BibleRecordFilter.folder(folder);
                          setState(() {
                            _recordFilter = _recordFilter == filter
                                ? null
                                : filter;
                          });
                        },
                      ),
                    ),
                  ),
                for (final tag in tags)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: HapticPress(
                      child: ChoiceChip(
                        key: Key('record_filter_tag_$tag'),
                        label: Text('#$tag'),
                        selected: _recordFilter == BibleRecordFilter.tag(tag),
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (_) {
                          final filter = BibleRecordFilter.tag(tag);
                          setState(() {
                            _recordFilter = _recordFilter == filter
                                ? null
                                : filter;
                          });
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRecordCard(ThemeData theme, BibleRecord record, int recordId) {
    final colorScheme = theme.colorScheme;
    final hasMeta = record.folder.trim().isNotEmpty || record.tags.isNotEmpty;
    final highlightTokens = _recordSearchQuery.isEmpty
        ? const <String>[]
        : tokenizeSearchQuery(_recordSearchQuery);
    final highlightStyle = searchMatchHighlightStyle(colorScheme);
    return ExpressivePress(
      pressedScale: ExpressivePress.cardScale,
      child: Card(
        key: Key('record_card_$recordId'),
        elevation: 0,
        color: colorScheme.surfaceContainerLow,
        margin: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.xs,
            AppSpacing.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (record.title.trim().isNotEmpty &&
                        !(bibleRecordTitleIsFirstLine(
                              record.title,
                              record.text,
                            ) &&
                            !record.text.trim().contains('\n')))
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: buildSearchHighlightedText(
                          text: record.title,
                          queryTokens: highlightTokens,
                          highlightStyle: highlightStyle,
                          key: Key('record_title_$recordId'),
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    RecordFormattedText(
                      key: Key('record_text_$recordId'),
                      text: bibleRecordBodyWithoutTitle(
                        record.title,
                        record.text,
                      ),
                      books: widget.books,
                      style: theme.textTheme.bodyLarge?.copyWith(height: 1.35),
                      referenceKeyPrefix: 'record_ref_$recordId',
                      interactiveLinks:
                          widget.settingsNotifier?.value.notebookLiveLinks ??
                          true,
                      highlightQuery: _recordSearchQuery,
                      onOpenReference: _openRecordReference,
                    ),
                    if (hasMeta) ...<Widget>[
                      const SizedBox(height: AppSpacing.md),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          if (record.folder.trim().isNotEmpty)
                            highlightTokens.isEmpty
                                ? Text(
                                    'Папка: ${record.folder}',
                                    key: Key('record_folder_$recordId'),
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  )
                                : Text.rich(
                                    TextSpan(
                                      children: <InlineSpan>[
                                        const TextSpan(text: 'Папка: '),
                                        ...buildSearchMatchSpans(
                                          record.folder,
                                          highlightTokens,
                                          highlightStyle,
                                        ),
                                      ],
                                    ),
                                    key: Key('record_folder_$recordId'),
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                          for (final tag in record.tags)
                            buildSearchHighlightedText(
                              text: '#$tag',
                              queryTokens: highlightTokens,
                              highlightStyle: highlightStyle,
                              key: Key('record_tag_${recordId}_$tag'),
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                        ],
                      ),
                    ],
                    SizedBox(height: hasMeta ? AppSpacing.xs : AppSpacing.sm),
                    Text(
                      'Изменено ${_formatRecordTimestamp(record.updatedAt)}',
                      key: Key('record_timestamp_$recordId'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  IconButton(
                    key: Key('record_pin_button_$recordId'),
                    tooltip: record.pinned ? 'Открепить' : 'Закрепить',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: Icon(
                      Icons.push_pin_rounded,
                      color: record.pinned ? colorScheme.primary : null,
                    ),
                    onPressed: () => _toggleRecordPinned(record),
                  ),
                  IconButton(
                    key: Key('record_edit_button_$recordId'),
                    tooltip: 'Редактировать запись',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.edit_rounded),
                    onPressed: () => _editRecord(record),
                  ),
                  PopupMenuButton<String>(
                    key: Key('record_menu_button_$recordId'),
                    tooltip: 'Ещё',
                    icon: const Icon(Icons.more_vert_rounded),
                    onSelected: (action) async {
                      switch (action) {
                        case 'copy':
                          await _copyRecord(record);
                        case 'duplicate':
                          await _duplicateRecord(record);
                        case 'delete':
                          if (await _confirmDeleteRecord(record)) {
                            await _deleteRecordWithUndo(record);
                          }
                      }
                    },
                    itemBuilder: (_) => <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        key: Key('record_copy_item_$recordId'),
                        value: 'copy',
                        child: const ListTile(
                          leading: Icon(Icons.copy_all_rounded),
                          title: Text('Копировать'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      PopupMenuItem<String>(
                        key: Key('record_duplicate_item_$recordId'),
                        value: 'duplicate',
                        child: const ListTile(
                          leading: Icon(Icons.library_add_rounded),
                          title: Text('Дублировать'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      const PopupMenuDivider(),
                      PopupMenuItem<String>(
                        key: Key('record_delete_item_$recordId'),
                        value: 'delete',
                        child: ListTile(
                          leading: Icon(
                            Icons.delete_outline_rounded,
                            color: colorScheme.error,
                          ),
                          title: Text(
                            'Удалить',
                            style: TextStyle(color: colorScheme.error),
                          ),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatRecordTimestamp(int milliseconds) {
    final value = DateTime.fromMillisecondsSinceEpoch(milliseconds).toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${two(value.day)}.${two(value.month)}.${value.year}, '
        '${two(value.hour)}:${two(value.minute)}';
  }

  Widget _buildHighlightsTab(ThemeData theme) {
    return ValueListenableBuilder<List<VerseHighlight>>(
      valueListenable: _highlightsNotifier,
      builder: (context, highlights, _) {
        if (highlights.isEmpty) {
          return EmptyStateView(
            icon: Icons.border_color_rounded,
            title: 'Выделений пока нет',
            titleKey: const Key('highlights_empty_text'),
            message:
                'Выделите важное в стихе из его меню — оно соберётся здесь.',
            actionLabel: 'К стихам',
            actionKey: const Key('highlights_empty_action'),
            onAction: () => Navigator.of(context).maybePop(),
          );
        }

        return ValueListenableBuilder<Map<VerseKey, String>>(
          valueListenable: _verseTextsNotifier,
          builder: (context, verseTexts, _) {
            return ListView.separated(
              itemCount: highlights.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final highlight = highlights[index];
                final book = _localizedBookById(highlight.bookId);
                final abbr = book != null
                    ? bookAbbreviationFor(book)
                    : 'Кн.${highlight.bookId}';
                final refTitle =
                    '$abbr ${highlight.chapter}:${highlight.verse}';
                final verseText =
                    verseTexts[(
                      bookId: highlight.bookId,
                      chapter: highlight.chapter,
                      verse: highlight.verse,
                    )] ??
                    '';
                final excerpt = highlight.extractExcerpt(verseText).trim();

                return ListEntranceItem(
                  key: ValueKey<String>('highlight_entry_${highlight.id}'),
                  index: index,
                  child: ExpressivePress(
                    pressedScale: ExpressivePress.cardScale,
                    child: ListTile(
                      key: Key('highlight_list_tile_${highlight.id}'),
                      minTileHeight: 48,
                      leading: CircleAvatar(
                        radius: 12,
                        backgroundColor: resolveHighlightSwatchColor(
                          highlight.color,
                        ),
                      ),
                      title: Text(
                        '$refTitle · ${highlight.color.labelRu}',
                        style: AppTypography.reference(
                          theme.textTheme.titleSmall,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                      subtitle: excerpt.isNotEmpty
                          ? Text(
                              '«$excerpt»',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.scripture(
                                base: theme.textTheme.bodyMedium,
                              ),
                            )
                          : null,
                      trailing: IconButton(
                        key: Key('highlight_list_delete_${highlight.id}'),
                        tooltip: 'Удалить выделение',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: highlight.id == null
                            ? null
                            : () => _highlightsNotifier.remove(highlight.id!),
                      ),
                      onTap: () => _openPassage(
                        bookId: highlight.bookId,
                        chapter: highlight.chapter,
                        verse: highlight.verse,
                      ),
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

class _CollapseGhost<T> {
  _CollapseGhost({
    required this.item,
    required this.index,
    required this.rank,
    required this.sequence,
  });

  final T item;
  int index;
  int rank;
  final int sequence;
  bool finished = false;
  bool removalFinished = false;
}

class _RowEntry<T> {
  const _RowEntry({required this.item, required this.ghost});

  final T item;
  final bool ghost;
}

/// Registers a new collapsing row at [index] and shifts positions of older
/// ghosts so their order relative to the list stays stable.
int _registerGhost<T>(Iterable<_CollapseGhost<T>> ghosts, int index) {
  var maxRank = -1;
  final movedFromNextGap = <_CollapseGhost<T>>[];
  for (final ghost in ghosts) {
    if (ghost.index > index) {
      if (ghost.index == index + 1) movedFromNextGap.add(ghost);
      ghost.index -= 1;
    } else if (ghost.index == index && ghost.rank > maxRank) {
      maxRank = ghost.rank;
    }
  }
  final rank = maxRank + 1;
  for (final ghost in movedFromNextGap) {
    ghost.rank += rank + 1;
  }
  return rank;
}

List<_RowEntry<T>> _mergeGhostRows<T>(
  List<T> base,
  Iterable<_CollapseGhost<T>> ghosts,
) {
  if (ghosts.isEmpty) {
    return <_RowEntry<T>>[
      for (final item in base) _RowEntry<T>(item: item, ghost: false),
    ];
  }
  final sorted = ghosts.toList()
    ..sort((a, b) {
      final byIndex = a.index.compareTo(b.index);
      return byIndex != 0 ? byIndex : a.rank.compareTo(b.rank);
    });
  final rows = <_RowEntry<T>>[];
  var ghostCursor = 0;
  for (var pos = 0; pos <= base.length; pos++) {
    while (ghostCursor < sorted.length &&
        (pos == base.length || sorted[ghostCursor].index <= pos)) {
      rows.add(_RowEntry<T>(item: sorted[ghostCursor].item, ghost: true));
      ghostCursor++;
    }
    if (pos < base.length) {
      rows.add(_RowEntry<T>(item: base[pos], ghost: false));
    }
  }
  return rows;
}

/// Quiet skeleton mirroring the record card list geometry.
class _RecordsListSkeleton extends StatelessWidget {
  const _RecordsListSkeleton({super.key, required this.theme});

  final ThemeData theme;

  static const int _cardCount = 4;
  static const List<List<double>> _bodyPatterns = <List<double>>[
    <double>[0.96, 0.9, 0.62],
    <double>[0.94, 0.7],
    <double>[0.96, 0.88, 0.55],
    <double>[0.92, 0.65],
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = theme.colorScheme;
    final titleLine = skeletonLineHeight(
      context,
      theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    );
    final bodyLine = skeletonLineHeight(
      context,
      theme.textTheme.bodyLarge?.copyWith(height: 1.35),
    );
    final metaLine = skeletonLineHeight(context, theme.textTheme.labelMedium);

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
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(
          top: AppSpacing.xs,
          bottom: AppSpacing.xxl,
        ),
        itemCount: _cardCount,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (context, index) => Card(
          elevation: 0,
          color: colorScheme.surfaceContainerLow,
          margin: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      lineSlot(titleLine, 0.55),
                      const SizedBox(height: 4),
                      for (final factor in _bodyPatterns[index])
                        lineSlot(bodyLine, factor),
                      const SizedBox(height: 4),
                      lineSlot(metaLine, 0.42),
                    ],
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const <Widget>[
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(child: SkeletonBox(width: 24, height: 24)),
                    ),
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(child: SkeletonBox(width: 24, height: 24)),
                    ),
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(child: SkeletonBox(width: 24, height: 24)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
