import 'package:material_ui/material_ui.dart';

import 'widgets/empty_state_view.dart';

import '../data/android_launcher_bridge.dart';
import '../data/bible_repository.dart';
import '../domain/book_abbreviations.dart';
import '../domain/book_catalog_translation.dart';
import '../domain/bookmarks_controller.dart';
import '../domain/input_controller.dart';
import '../domain/models/bible_record.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/book.dart';
import '../domain/models/bookmark.dart';
import '../domain/models/verse_highlight.dart';
import '../domain/study_notes_exporter.dart';
import '../domain/study_notes_importer.dart';
import '../domain/versification_mapper.dart';
import 'app_settings_notifier.dart';
import 'bible_records_notifier.dart';
import 'bookmarks_notifier.dart';
import 'fast_page_route.dart';
import 'reader_screen.dart';
import 'recent_passages_notifier.dart';
import 'verse_highlights_notifier.dart';
import 'widgets/bible_record_dialog.dart';
import 'widgets/export_study_sheet.dart';
import 'widgets/responsive_container.dart';
import 'widgets/scripture_text.dart';
import 'widgets/verse_highlight_sheet.dart';
import 'widgets/verse_note_dialog.dart';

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
    super.key,
  });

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
    _reloadAll();
    _loadRecords();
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

  void _handleSettingsChanged() {
    final nextTranslation = _activeTranslation;
    if (nextTranslation != _loadedTranslation && mounted) {
      _loadedTranslation = nextTranslation;
      setState(() {});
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
      widget.onOpenBookmark!(mapped, book);
      return;
    }

    await _openPassage(
      bookId: book.id,
      chapter: mapped.chapter,
      verse: mapped.verse,
    );
  }

  Future<void> _createRecord() async {
    final result = await showBibleRecordDialog(context, books: widget.books);
    if (!mounted || result == null || result.deleted || result.text == null) {
      return;
    }

    try {
      await _recordsNotifier.save(text: result.text!);
      if (!mounted) {
        return;
      }
      _showRecordMessage('Запись сохранена');
    } catch (_) {
      if (!mounted) {
        return;
      }
      _showRecordMessage('Не удалось сохранить запись');
    }
  }

  Future<void> _editRecord(BibleRecord record) async {
    final result = await showBibleRecordDialog(
      context,
      books: widget.books,
      initialText: record.text,
    );
    if (!mounted || result == null) {
      return;
    }

    final id = record.id;
    if (id == null) {
      return;
    }

    try {
      if (result.deleted) {
        await _recordsNotifier.remove(id);
        if (!mounted) {
          return;
        }
        _showRecordMessage('Запись удалена');
        return;
      }
      final text = result.text;
      if (text == null) {
        return;
      }
      await _recordsNotifier.save(id: id, text: text);
      if (!mounted) {
        return;
      }
      _showRecordMessage('Запись сохранена');
    } catch (_) {
      if (!mounted) {
        return;
      }
      _showRecordMessage('Не удалось сохранить запись');
    }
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
    await _notifier.remove(
      bookId: bookmark.bookId,
      chapter: bookmark.chapter,
      verse: bookmark.verse,
    );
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
    if (mounted) {
      await _reloadAll();
    }
    final added = plan.bookmarks.length + plan.highlights.length;
    if (added == 0) {
      return plan.skipped == 0
          ? 'В файле нет закладок, заметок и выделений'
          : 'Всё из файла уже есть: ${plan.skipped}';
    }
    return 'Восстановлено: закладок и заметок ${plan.bookmarks.length}, '
        'выделений ${plan.highlights.length}'
        '${plan.skipped > 0 ? '. Уже было: ${plan.skipped}' : ''}';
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
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Закладки и заметки'),
          actions: <Widget>[
            IconButton(
              key: const Key('export_study_data_button'),
              tooltip: 'Экспорт и восстановление заметок',
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: const Icon(Icons.ios_share),
              onPressed: _openExport,
            ),
          ],
          bottom: const TabBar(
            labelPadding: EdgeInsets.symmetric(horizontal: 8),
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
            child: TabBarView(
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
    );
  }

  Widget _buildBookmarksTab(ColorScheme colorScheme) {
    return ValueListenableBuilder<List<Bookmark>>(
      valueListenable: _notifier,
      builder: (context, bookmarks, _) {
        if (bookmarks.isEmpty) {
          return const EmptyStateView(
            icon: Icons.bookmark_border,
            title: 'Закладок пока нет',
            titleKey: Key('bookmarks_empty_text'),
            message: 'Долгое нажатие на стих → «Закладка».',
          );
        }

        return ListView.separated(
          itemCount: bookmarks.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final bookmark = bookmarks[index];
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

            final keySuffix =
                '${bookmark.bookId}_${bookmark.chapter}_${bookmark.verse}';

            return Dismissible(
              key: Key('bookmark_dismiss_$keySuffix'),
              direction: DismissDirection.endToStart,
              background: Container(
                color: colorScheme.errorContainer,
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Icon(Icons.delete, color: colorScheme.onErrorContainer),
              ),
              onDismissed: (_) => _deleteWithUndo(bookmark),
              child: ListTile(
                key: Key('bookmark_tile_$keySuffix'),
                minTileHeight: 48,
                leading: const Icon(Icons.bookmark),
                title: Text(title),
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
                        hasNote ? Icons.edit_note : Icons.note_add_outlined,
                      ),
                      onPressed: () => _editBookmarkNote(bookmark, book),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
                onTap: () => _openBookmark(bookmark),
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
          return const EmptyStateView(
            icon: Icons.edit_note,
            title: 'Заметок пока нет',
            titleKey: Key('notes_empty_text'),
            message: 'Добавьте заметку к стиху из меню стиха.',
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
            final keySuffix =
                '${bookmark.bookId}_${bookmark.chapter}_${bookmark.verse}';

            return ListTile(
              key: Key('note_tile_$keySuffix'),
              minTileHeight: 48,
              leading: const Icon(Icons.sticky_note_2_outlined),
              title: Text(
                book != null ? '$title · ${book.name}' : title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(noteText),
              ),
              trailing: IconButton(
                key: Key('note_edit_button_$keySuffix'),
                tooltip: 'Изменить заметку',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.edit_note),
                onPressed: () => _editBookmarkNote(bookmark, book),
              ),
              onTap: () => _openBookmark(bookmark),
            );
          },
        );
      },
    );
  }

  Widget _buildRecordsTab(ThemeData theme) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const Key('add_bible_record_button'),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: _createRecord,
              icon: const Icon(Icons.add),
              label: const Text('Новая запись'),
            ),
          ),
        ),
        Expanded(child: _buildRecordsBody(theme)),
      ],
    );
  }

  Widget _buildRecordsBody(ThemeData theme) {
    final colorScheme = theme.colorScheme;
    if (_recordsLoading) {
      return const Center(
        child: CircularProgressIndicator(key: Key('bible_records_loading')),
      );
    }
    if (_recordsError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.cloud_off_outlined,
                size: 48,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(
                'Не удалось загрузить записи',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Попробуйте ещё раз.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                key: const Key('bible_records_retry_button'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: () => _loadRecords(showLoading: true),
                icon: const Icon(Icons.refresh),
                label: const Text('Повторить'),
              ),
            ],
          ),
        ),
      );
    }

    return ValueListenableBuilder<List<BibleRecord>>(
      valueListenable: _recordsNotifier,
      builder: (context, records, _) {
        if (records.isEmpty) {
          return const EmptyStateView(
            icon: Icons.menu_book_outlined,
            title: 'Записей пока нет',
            titleKey: Key('bible_records_empty_text'),
            message:
                'Нажмите «Новая запись». Ссылка вида «MF 6 33» '
                'станет «Матфея 6:33».',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.only(top: 4, bottom: 24),
          itemCount: records.length,
          separatorBuilder: (_, _) => const SizedBox(height: 8),
          itemBuilder: (context, index) {
            final record = records[index];
            final recordId = record.id ?? 0;
            return Card(
              key: Key('record_card_$recordId'),
              elevation: 0,
              color: colorScheme.surfaceContainerLow,
              margin: const EdgeInsets.symmetric(horizontal: 16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          ScriptureText(
                            key: Key('record_text_$recordId'),
                            text: record.text,
                            books: widget.books,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              height: 1.35,
                            ),
                            referenceKeyPrefix: 'record_ref_$recordId',
                            onOpenReference: _openRecordReference,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Изменено ${_formatRecordTimestamp(record.updatedAt)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: Key('record_edit_button_$recordId'),
                      tooltip: 'Редактировать запись',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _editRecord(record),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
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
          return const EmptyStateView(
            icon: Icons.border_color_outlined,
            title: 'Выделений пока нет',
            titleKey: Key('highlights_empty_text'),
            message: 'Выделите текст стиха цветом из меню стиха.',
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

                return ListTile(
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
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  subtitle: excerpt.isNotEmpty
                      ? Text(
                          '«$excerpt»',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        )
                      : null,
                  trailing: IconButton(
                    key: Key('highlight_list_delete_${highlight.id}'),
                    tooltip: 'Удалить выделение',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: highlight.id == null
                        ? null
                        : () => _highlightsNotifier.remove(highlight.id!),
                  ),
                  onTap: () => _openPassage(
                    bookId: highlight.bookId,
                    chapter: highlight.chapter,
                    verse: highlight.verse,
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
