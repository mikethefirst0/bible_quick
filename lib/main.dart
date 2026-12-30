import 'dart:math';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'data/android_launcher_bridge.dart';
import 'data/app_updater.dart';
import 'data/bible_database.dart';
import 'data/bible_repository.dart';
import 'data/cross_reference_loader.dart';
import 'data/epub_importer.dart';
import 'data/synodal_asset_importer.dart';
import 'domain/book_abbreviations.dart';
import 'domain/book_catalog_translation.dart';
import 'domain/book_usage.dart';
import 'domain/input_controller.dart';
import 'domain/models/app_settings.dart';
import 'domain/models/bible_translation.dart';
import 'domain/models/book.dart';
import 'domain/models/home_verse.dart';
import 'domain/models/launch_passage.dart';
import 'domain/models/recent_passage.dart';
import 'domain/models/verse.dart';
import 'domain/verse_copy_formatter.dart';
import 'domain/verse_list.dart';
import 'domain/versification_mapper.dart';
import 'ui/about_screen.dart';
import 'ui/app_update_dialog.dart';
import 'ui/app_settings_notifier.dart';
import 'ui/app_theme.dart';
import 'ui/book_usage_notifier.dart';
import 'ui/bookmarks_notifier.dart';
import 'ui/bookmarks_screen.dart';
import 'ui/cross_reference_notifier.dart';
import 'ui/epub_import_notifier.dart';
import 'ui/extended_mode_notifier.dart';
import 'ui/fast_page_route.dart';
import 'ui/reveal_page_route.dart';
import 'ui/import_epub_screen.dart';
import 'ui/memorization/memorization_hub_screen.dart';
import 'ui/quick_input_screen.dart';
import 'ui/reader_screen.dart';
import 'ui/recent_passages_notifier.dart';
import 'ui/search_screen.dart';
import 'ui/settings_sheet.dart';
import 'ui/system_ui.dart';
import 'ui/verse_list_notifier.dart';
import 'ui/verse_list_screen.dart';
import 'ui/widgets/bible_record_editor.dart';
import 'ui/widgets/loading_state.dart';
import 'ui/widgets/metallic_shimmer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppSystemUi.enableEdgeToEdge();
  runApp(const BibleQuickApp());
}

/// Root application widget connecting EPUB import, quick input, history,
/// reader, search, bookmarks, settings, and About screens.
class BibleQuickApp extends StatefulWidget {
  /// Creates a [BibleQuickApp].
  const BibleQuickApp({
    this.databaseFactory,
    this.databasePath,
    this.existingDatabase,
    this.filePicker,
    this.launcherBridge,
    this.onOpenReference,
    super.key,
  });

  /// Optional SQLite factory override (primarily for tests).
  final DatabaseFactory? databaseFactory;

  /// Optional SQLite database path override (primarily for tests).
  final String? databasePath;

  /// Optional pre-opened SQLite database (primarily for tests).
  final Database? existingDatabase;

  /// Optional EPUB file picker override (primarily for tests).
  final EpubFilePicker? filePicker;

  /// Optional Android launcher bridge override (primarily for tests).
  final AndroidLauncherBridge? launcherBridge;

  /// Optional listener invoked whenever a reference is opened from quick input.
  final ValueChanged<ScriptureReference>? onOpenReference;

  @override
  State<BibleQuickApp> createState() => _BibleQuickAppState();
}

class _BibleQuickAppState extends State<BibleQuickApp> {
  final ValueNotifier<AppSettings> _themeSettingsNotifier =
      ValueNotifier<AppSettings>(const AppSettings());

  @override
  void dispose() {
    _themeSettingsNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: _themeSettingsNotifier,
      builder: (context, settings, _) {
        return DynamicColorBuilder(
          builder: (lightDynamic, darkDynamic) {
            MetallicShimmer.userEnabled.value = settings.shimmerAnimations;
            final wallpaper = settings.themeMode == AppThemeMode.wallpaper;
            return MaterialApp(
              title: 'Bib_Go',
              debugShowCheckedModeBanner: false,
              builder: AppSystemUi.wrap,
              themeMode: AppTheme.resolveThemeMode(settings.themeMode),
              theme: wallpaper && lightDynamic != null
                  ? AppTheme.fromDynamicScheme(lightDynamic)
                  : AppTheme.resolveLightTheme(settings.themeMode),
              darkTheme: wallpaper && darkDynamic != null
                  ? AppTheme.fromDynamicScheme(darkDynamic)
                  : AppTheme.resolveDarkTheme(settings.themeMode),
              home: _AppRoot(
                databaseFactory: widget.databaseFactory,
                databasePath: widget.databasePath,
                existingDatabase: widget.existingDatabase,
                filePicker: widget.filePicker,
                launcherBridge: widget.launcherBridge,
                onOpenReference: widget.onOpenReference,
                onSettingsChanged: (next) =>
                    _themeSettingsNotifier.value = next,
              ),
            );
          },
        );
      },
    );
  }
}

class _AppState {
  const _AppState({
    required this.isLoading,
    required this.books,
    required this.hasImportedVerses,
    this.importedTranslations = const <BibleTranslation>{},
    this.maxVersesByChapter = const <({int bookId, int chapter}), int>{},
    this.errorMessage,
  });

  const _AppState.loading()
    : isLoading = true,
      books = const <Book>[],
      hasImportedVerses = false,
      importedTranslations = const <BibleTranslation>{},
      maxVersesByChapter = const <({int bookId, int chapter}), int>{},
      errorMessage = null;

  final bool isLoading;
  final List<Book> books;
  final bool hasImportedVerses;
  final Set<BibleTranslation> importedTranslations;
  final ChapterVerseCounts maxVersesByChapter;
  final String? errorMessage;

  bool get hasNwtVerses => importedTranslations.contains(BibleTranslation.nwt);
}

class _AppRoot extends StatefulWidget {
  const _AppRoot({
    required this.databaseFactory,
    required this.databasePath,
    required this.existingDatabase,
    required this.filePicker,
    required this.launcherBridge,
    required this.onOpenReference,
    required this.onSettingsChanged,
  });

  final DatabaseFactory? databaseFactory;
  final String? databasePath;
  final Database? existingDatabase;
  final EpubFilePicker? filePicker;
  final AndroidLauncherBridge? launcherBridge;
  final ValueChanged<ScriptureReference>? onOpenReference;
  final ValueChanged<AppSettings> onSettingsChanged;

  @override
  State<_AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<_AppRoot> {
  final AppUpdater _appUpdater = AppUpdater();
  bool _startupUpdateCheckScheduled = false;

  /// Once per app start, quietly asks GitHub for a newer release and offers
  /// it in a snack bar (Android only; offline and errors stay silent).
  void _scheduleStartupUpdateCheck(BuildContext context) {
    if (_startupUpdateCheckScheduled ||
        kIsWeb ||
        // Widget tests run on a test binding: never hit the network there.
        WidgetsBinding.instance is! WidgetsFlutterBinding ||
        defaultTargetPlatform != TargetPlatform.android) {
      return;
    }
    _startupUpdateCheckScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future<void>.delayed(const Duration(seconds: 3), () {
        if (context.mounted) {
          checkForAppUpdate(context, _appUpdater, silent: true);
        }
      });
    });
  }

  static const String _backgroundAssetPath = 'assets/branding/bg_pattern.png';

  final ValueNotifier<_AppState> _stateNotifier = ValueNotifier<_AppState>(
    const _AppState.loading(),
  );

  late final AndroidLauncherBridge _launcherBridge;
  late final bool _ownsLauncherBridge;
  Database? _openedDatabase;
  BibleRepository? _repository;
  EpubImporter? _importer;
  BookmarksNotifier? _bookmarksNotifier;
  VerseListNotifier? _verseListNotifier;
  BookUsageNotifier? _bookUsageNotifier;

  /// True while confirmed references are added to the «список стихов».
  final ValueNotifier<bool> _collectingVerseList = ValueNotifier<bool>(false);
  AppSettingsNotifier? _settingsNotifier;
  RecentPassagesNotifier? _recentPassagesNotifier;
  LaunchPassage? _pendingExternalPassage;
  bool _isHandlingExternalPassage = false;
  bool _disposed = false;

  /// Seed for the «random verse» home card source; regenerated per app launch.
  int _homeRandomSeed = 0;

  /// Cursor for the «recent verses in turn» home card source; advances once
  /// per app launch.
  int _homeRotationIndex = -1;

  @override
  void initState() {
    super.initState();
    if (widget.launcherBridge != null) {
      _launcherBridge = widget.launcherBridge!;
      _ownsLauncherBridge = false;
    } else {
      _launcherBridge = AndroidLauncherBridge();
      _ownsLauncherBridge = true;
    }
    _launcherBridge.setOnExternalPassageOpened(_handleExternalPassageOpened);
    _initialize();
    _loadCrossReferences();
  }

  Future<void> _loadCrossReferences() async {
    if (crossReferenceIndexNotifier.value.length > 0) return;
    try {
      final index = await const CrossReferenceLoader().load();
      crossReferenceIndexNotifier.value = index;
    } catch (e) {
      debugPrint('Cross-references unavailable: $e');
    }
  }

  BibleTranslation get _activeTranslation =>
      _settingsNotifier?.value.translation ?? BibleTranslation.nwt;

  void _syncThemeSettings() {
    final notifier = _settingsNotifier;
    if (notifier != null && !_disposed) {
      extendedModeNotifier.value =
          notifier.value.extendedMode || debugForceExtendedMode;
      widget.onSettingsChanged(notifier.value);
    }
  }

  /// Toggles hidden New World Translation editions after the secret gesture.
  Future<void> _toggleExtendedMode(BuildContext context) async {
    final notifier = _settingsNotifier;
    if (notifier == null || _disposed) {
      return;
    }
    final enable = !notifier.value.extendedMode;
    await notifier.update(notifier.value.copyWith(extendedMode: enable));
    if (!enable && !notifier.value.translation.isOfficial) {
      await _switchTranslation(BibleTranslation.synodal);
    }
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const Key('extended_mode_snackbar'),
          content: Text(
            enable
                ? 'Дополнительные переводы открыты'
                : 'Дополнительные переводы скрыты',
          ),
        ),
      );
  }

  void _syncWidgetFromRecent() {
    if (_disposed) {
      return;
    }
    final recent = _recentPassagesNotifier?.value;
    if (recent == null || recent.isEmpty) {
      return;
    }
    final latest = recent.first;
    final translation = _activeTranslation;
    final mapped = convertVerseReference(
      VerseRef(
        bookId: latest.bookId,
        chapter: latest.chapter,
        verse: latest.verse,
      ),
      from: BibleTranslation.nwt,
      to: translation,
    );
    final rawBook = _stateNotifier.value.books.cast<Book?>().firstWhere(
      (b) => b?.id == mapped.bookId,
      orElse: () => null,
    );
    if (rawBook == null) {
      return;
    }
    _launcherBridge.updateLastPassageWidget(
      book: localizeBookForTranslation(rawBook, translation),
      chapter: mapped.chapter,
      verse: mapped.verse,
    );
  }

  void _handleExternalPassageOpened(LaunchPassage passage) {
    if (_disposed) {
      return;
    }
    final currentState = _stateNotifier.value;
    if (currentState.isLoading || !currentState.hasImportedVerses) {
      _pendingExternalPassage = passage;
      return;
    }
    _openExternalPassage(passage);
  }

  Future<void> _openExternalPassage(LaunchPassage passage) async {
    if (_disposed || !mounted) {
      return;
    }
    if (_isHandlingExternalPassage) {
      _pendingExternalPassage = passage;
      return;
    }
    final rawBook = _stateNotifier.value.books.cast<Book?>().firstWhere(
      (b) => b?.id == passage.bookId,
      orElse: () => null,
    );
    if (rawBook == null) {
      return;
    }
    final translation = _activeTranslation;
    final book = localizeBookForTranslation(rawBook, translation);

    _isHandlingExternalPassage = true;
    try {
      final clampedChapter = passage.chapter.clamp(1, book.chapters);
      final maxVerse = _stateNotifier
          .value
          .maxVersesByChapter[(bookId: book.id, chapter: clampedChapter)];
      final rawVerse = passage.verse < 1 ? 1 : passage.verse;
      final clampedVerse = maxVerse != null
          ? rawVerse.clamp(1, maxVerse)
          : rawVerse;
      final repository = _repository;
      if (repository == null) {
        return;
      }

      final canLeave = await BibleRecordEditor.confirmCloseActiveEditors();
      if (!canLeave || _disposed || !mounted) {
        return;
      }
      Navigator.of(context).popUntil((route) => route.isFirst);
      final canonical = convertVerseReference(
        VerseRef(bookId: book.id, chapter: clampedChapter, verse: clampedVerse),
        from: translation,
        to: BibleTranslation.nwt,
      );
      await _recentPassagesNotifier?.record(
        bookId: canonical.bookId,
        chapter: canonical.chapter,
        verse: canonical.verse,
      );
      if (_disposed || !mounted) {
        return;
      }

      Navigator.of(context).push<void>(
        _buildReaderRoute(
          repository: repository,
          book: book,
          chapter: clampedChapter,
          verse: clampedVerse,
        ),
      );
    } finally {
      _isHandlingExternalPassage = false;
      final queued = _pendingExternalPassage;
      if (queued != null && !_disposed && mounted) {
        _pendingExternalPassage = null;
        _openExternalPassage(queued);
      }
    }
  }

  RevealPageRoute<void> _buildReaderRoute({
    required BibleRepository repository,
    required Book book,
    required int chapter,
    required int verse,
  }) {
    return RevealPageRoute<void>(
      builder: (_) => _buildReaderPage(
        repository: repository,
        book: book,
        chapter: chapter,
        verse: verse,
      ),
    );
  }

  Widget _buildReaderPage({
    required BibleRepository repository,
    required Book book,
    required int chapter,
    required int verse,
    Key? key,
  }) {
    return BibleReaderPage(
      key: key,
      repository: repository,
      book: localizeBookForTranslation(book, _activeTranslation),
      initialChapter: chapter,
      highlightedVerse: verse,
      bookmarksNotifier: _bookmarksNotifier,
      settingsNotifier: _settingsNotifier,
      recentPassagesNotifier: _recentPassagesNotifier,
      launcherBridge: _launcherBridge,
      onSwitchTranslation: _switchTranslation,
      hasNwtImported: _stateNotifier.value.hasNwtVerses,
      importedTranslations: _stateNotifier.value.importedTranslations,
    );
  }

  /// Opens the prepared «список стихов»; «Добавить» there returns here in
  /// collecting mode, where each confirmed reference goes to the list.
  Future<void> _openVerseList(BuildContext context, List<Book> books) async {
    final repository = _repository;
    final list = _verseListNotifier;
    if (repository == null || list == null) {
      return;
    }
    _collectingVerseList.value = false;
    // The «добавлено» message must not cover the buttons of the list.
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final addMore = await Navigator.of(context).push<bool>(
      FastPageRoute<bool>(
        builder: (_) => VerseListScreen(
          notifier: list,
          resolve: (item) => resolveVerseListItem(
            item,
            books: books,
            translation: _activeTranslation,
          ),
          readerBuilder: (context, target, key) => _buildReaderPage(
            key: key,
            repository: repository,
            book: target.book,
            chapter: target.chapter,
            verse: target.verse ?? 1,
          ),
        ),
      ),
    );
    if (addMore == true && !_disposed) {
      _collectingVerseList.value = true;
    }
  }

  Future<void> _addToVerseList(
    BuildContext context,
    List<Book> books,
    ScriptureReference reference,
  ) async {
    final list = _verseListNotifier;
    if (list == null) {
      return;
    }
    final item = verseListItemFromReference(
      reference,
      from: _activeTranslation,
    );
    final added = await list.add(item);
    if (!context.mounted) {
      return;
    }
    final target = resolveVerseListItem(
      item,
      books: books,
      translation: _activeTranslation,
    );
    final label = target == null ? '' : verseListLabel(target);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(milliseconds: 1500),
          content: Text(
            added
                ? 'Добавлено в список: $label'
                : 'Уже последний в списке: $label',
          ),
        ),
      );
  }

  Future<Set<BibleTranslation>> _loadImportedTranslations(
    BibleRepository repository,
  ) {
    return repository.getImportedTranslations();
  }

  Future<void> _initialize() async {
    _stateNotifier.value = const _AppState.loading();
    try {
      final db =
          widget.existingDatabase ??
          await BibleDatabase.open(
            factory: widget.databaseFactory,
            path: widget.databasePath,
          );
      if (widget.existingDatabase == null) {
        _openedDatabase = db;
      }

      final repository = BibleRepository(db);
      final importer = EpubImporter(db);
      final bookmarksNotifier = BookmarksNotifier(repository);
      final settingsNotifier = AppSettingsNotifier(repository);
      final recentPassagesNotifier = RecentPassagesNotifier(repository);
      final verseListNotifier = VerseListNotifier(repository);
      final bookUsageNotifier = BookUsageNotifier(repository);

      // Upsert every launch: keeps book codes in sync with assets/books.csv
      // after scheme changes (e.g. ИЯ→ИС, ДЯ→ДЕ in 1.2.1). The independent
      // startup reads run together so the first home frame waits for one
      // batch instead of a chain of sequential database round trips.
      await Future.wait<void>(<Future<void>>[
        repository.loadBooksFromAssets(),
        bookmarksNotifier.load(),
        settingsNotifier.load(),
        recentPassagesNotifier.load(),
        verseListNotifier.load(),
        bookUsageNotifier.load(),
      ]);
      final books = await repository.getAllBooks();
      _homeRandomSeed = Random().nextInt(1 << 31);
      _homeRotationIndex = nextRecentRotationIndex(
        _homeRotationIndex,
        recentPassagesNotifier.value.length,
      );

      final extended =
          settingsNotifier.value.extendedMode || debugForceExtendedMode;
      extendedModeNotifier.value = extended;
      if (!extended && !settingsNotifier.value.translation.isOfficial) {
        await settingsNotifier.update(
          settingsNotifier.value.copyWith(
            translation: BibleTranslation.synodal,
          ),
        );
      }

      var importedTranslations = await _loadImportedTranslations(repository);
      if (!extended &&
          settingsNotifier.value.translation == BibleTranslation.synodal &&
          !importedTranslations.contains(BibleTranslation.synodal)) {
        await SynodalAssetImporter(repository).ensureImported();
        importedTranslations = await _loadImportedTranslations(repository);
      }
      if (!importedTranslations.contains(settingsNotifier.value.translation) &&
          importedTranslations.isNotEmpty) {
        await settingsNotifier.update(
          settingsNotifier.value.copyWith(
            translation: importedTranslations.first,
          ),
        );
      }

      final activeTranslation = settingsNotifier.value.translation;
      final hasImported = importedTranslations.isNotEmpty;
      final maxVersesByChapter = hasImported
          ? await repository.getMaxVersesByChapter(
              translation: activeTranslation,
            )
          : const <({int bookId, int chapter}), int>{};

      if (_disposed) {
        bookmarksNotifier.dispose();
        settingsNotifier.dispose();
        recentPassagesNotifier.dispose();
        verseListNotifier.dispose();
        bookUsageNotifier.dispose();
        if (_openedDatabase != null) {
          await _openedDatabase!.close();
          _openedDatabase = null;
        }
        return;
      }

      _repository = repository;
      _importer = importer;
      _bookmarksNotifier = bookmarksNotifier;
      _settingsNotifier = settingsNotifier;
      _recentPassagesNotifier = recentPassagesNotifier;
      _verseListNotifier = verseListNotifier;
      _bookUsageNotifier = bookUsageNotifier;

      settingsNotifier.addListener(_syncThemeSettings);
      recentPassagesNotifier.addListener(_syncWidgetFromRecent);
      widget.onSettingsChanged(settingsNotifier.value);

      _stateNotifier.value = _AppState(
        isLoading: false,
        books: books,
        hasImportedVerses: hasImported,
        importedTranslations: importedTranslations,
        maxVersesByChapter: maxVersesByChapter,
      );
      _syncWidgetFromRecent();

      final initialLaunch = await _launcherBridge.consumeInitialLaunchPassage();
      if (_disposed) {
        return;
      }
      final targetLaunch = _pendingExternalPassage ?? initialLaunch;
      if (targetLaunch != null) {
        if (hasImported) {
          _pendingExternalPassage = null;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!_disposed && mounted) {
              _openExternalPassage(targetLaunch);
            }
          });
        } else {
          _pendingExternalPassage = targetLaunch;
        }
      }
    } catch (error) {
      if (_disposed) {
        return;
      }
      _stateNotifier.value = _AppState(
        isLoading: false,
        books: const <Book>[],
        hasImportedVerses: false,
        errorMessage: 'Ошибка инициализации базы данных: $error',
      );
    }
  }

  Future<void> _handleInitialImportCompleted(
    BuildContext context,
    EpubImportReport report, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) async {
    _repository?.clearChapterCache();
    final repository = _repository;
    if (repository == null || _disposed) {
      return;
    }

    await _settingsNotifier?.update(
      _settingsNotifier!.value.copyWith(translation: translation),
    );
    final books = await repository.getAllBooks();
    final maxVersesByChapter = await repository.getMaxVersesByChapter(
      translation: translation,
    );
    await _bookmarksNotifier?.load();
    await _recentPassagesNotifier?.load();
    final importedTranslations = await _loadImportedTranslations(repository);
    if (_disposed) {
      return;
    }

    _stateNotifier.value = _AppState(
      isLoading: false,
      books: books,
      hasImportedVerses: true,
      importedTranslations: importedTranslations,
      maxVersesByChapter: maxVersesByChapter,
    );
    _syncWidgetFromRecent();

    final pending = _pendingExternalPassage;
    if (pending != null) {
      _pendingExternalPassage = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && mounted) {
          _openExternalPassage(pending);
        }
      });
    }

    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Импортировано: ${report.booksCount} книг, '
            '${report.chaptersCount} глав',
          ),
        ),
      );
  }

  Future<void> _handleUseSynodalFromImport(BuildContext context) async {
    final repository = _repository;
    final settingsNotifier = _settingsNotifier;
    if (repository == null || settingsNotifier == null || _disposed) {
      return;
    }

    await SynodalAssetImporter(repository).ensureImported();
    await settingsNotifier.update(
      settingsNotifier.value.copyWith(translation: BibleTranslation.synodal),
    );
    final maxVersesByChapter = await repository.getMaxVersesByChapter(
      translation: BibleTranslation.synodal,
    );
    await _bookmarksNotifier?.load();
    await _recentPassagesNotifier?.load();
    final importedTranslations = await _loadImportedTranslations(repository);
    if (_disposed) {
      return;
    }

    _stateNotifier.value = _AppState(
      isLoading: false,
      books: _stateNotifier.value.books,
      hasImportedVerses: true,
      importedTranslations: importedTranslations,
      maxVersesByChapter: maxVersesByChapter,
    );
    _syncWidgetFromRecent();

    final pending = _pendingExternalPassage;
    if (pending != null) {
      _pendingExternalPassage = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && mounted) {
          _openExternalPassage(pending);
        }
      });
    }

    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Синодальный перевод готов к чтению')),
      );
  }

  Future<bool> _switchTranslation(BibleTranslation target) async {
    final repository = _repository;
    final settingsNotifier = _settingsNotifier;
    if (repository == null || settingsNotifier == null || _disposed) {
      return false;
    }
    if (target == settingsNotifier.value.translation) {
      return true;
    }

    if (target == BibleTranslation.synodal) {
      await SynodalAssetImporter(repository).ensureImported();
      final maxVersesByChapter = await repository.getMaxVersesByChapter(
        translation: BibleTranslation.synodal,
      );
      final importedTranslations = await _loadImportedTranslations(repository);
      if (_disposed) {
        return false;
      }
      await settingsNotifier.update(
        settingsNotifier.value.copyWith(translation: BibleTranslation.synodal),
      );
      // The root can be disposed while the settings row is being written.
      if (_disposed) {
        return false;
      }
      _stateNotifier.value = _AppState(
        isLoading: false,
        books: _stateNotifier.value.books,
        hasImportedVerses: true,
        importedTranslations: importedTranslations,
        maxVersesByChapter: maxVersesByChapter,
      );
      _syncWidgetFromRecent();
      return true;
    }

    final hasTarget = await repository.hasImportedVerses(translation: target);
    if (!hasTarget) {
      if (!mounted) {
        return false;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'Для «${target.displayName}» сначала импортируйте EPUB',
            ),
          ),
        );
      await _openReimport(
        context,
        targetTranslation: target,
        switchToTargetOnComplete: true,
      );
      return repository.hasImportedVerses(translation: target);
    }

    final maxVersesByChapter = await repository.getMaxVersesByChapter(
      translation: target,
    );
    final importedTranslations = await _loadImportedTranslations(repository);
    if (_disposed) {
      return false;
    }
    await settingsNotifier.update(
      settingsNotifier.value.copyWith(translation: target),
    );
    if (_disposed) {
      return false;
    }
    _stateNotifier.value = _AppState(
      isLoading: false,
      books: _stateNotifier.value.books,
      hasImportedVerses: true,
      importedTranslations: importedTranslations,
      maxVersesByChapter: maxVersesByChapter,
    );
    _syncWidgetFromRecent();
    return true;
  }

  Future<void> _openReaderForPassage(
    BuildContext context, {
    required Book book,
    required int chapter,
    required int verse,
  }) async {
    final repository = _repository;
    if (repository == null) {
      return;
    }

    final canonical = convertVerseReference(
      VerseRef(bookId: book.id, chapter: chapter, verse: verse),
      from: _activeTranslation,
      to: BibleTranslation.nwt,
    );
    await Future.wait<void>(<Future<void>>[
      if (_recentPassagesNotifier != null)
        _recentPassagesNotifier!.record(
          bookId: canonical.bookId,
          chapter: canonical.chapter,
          verse: canonical.verse,
        ),
      if (_bookUsageNotifier != null)
        _bookUsageNotifier!.record(canonical.bookId),
    ]);

    if (!context.mounted) {
      return;
    }

    await Navigator.of(context).push<void>(
      _buildReaderRoute(
        repository: repository,
        book: book,
        chapter: chapter,
        verse: verse,
      ),
    );
  }

  Future<void> _openReaderForReference(
    BuildContext context,
    ScriptureReference reference,
  ) async {
    widget.onOpenReference?.call(reference);
    // Copying the formatted verse is a convenience and must not hold up the
    // reader: start it alongside navigation and let both share the cached
    // chapter query.
    final copy = _copyReferenceToClipboard(reference);
    if (!context.mounted) {
      await copy;
      return;
    }
    await _openReaderForPassage(
      context,
      book: reference.book,
      chapter: reference.chapter,
      verse: reference.verse ?? 1,
    );
    await copy;
  }

  Future<void> _copyReferenceToClipboard(ScriptureReference reference) async {
    final repository = _repository;
    final verseNumber = reference.verse;
    if (repository == null || verseNumber == null) {
      return;
    }
    final endVerse = reference.endVerse ?? verseNumber;
    final lower = verseNumber <= endVerse ? verseNumber : endVerse;
    final upper = verseNumber <= endVerse ? endVerse : verseNumber;
    try {
      final verses = await repository.getChapter(
        reference.book.id,
        reference.chapter,
        translation: _activeTranslation,
      );
      final selected = verses
          .where((verse) => verse.verse >= lower && verse.verse <= upper)
          .toList(growable: false);
      if (selected.isEmpty) {
        return;
      }
      final formatted = formatVerseForCopy(
        bookAbbr: bookAbbreviationFor(reference.book),
        chapter: reference.chapter,
        verses: selected,
      );
      await Clipboard.setData(ClipboardData(text: formatted));
    } catch (_) {
      // Copying is a convenience; opening the verse must still succeed.
    }
  }

  Future<void> _openRecent(
    BuildContext context,
    List<Book> books,
    RecentPassage passage,
  ) async {
    final translation = _activeTranslation;
    final mapped = convertVerseReference(
      VerseRef(
        bookId: passage.bookId,
        chapter: passage.chapter,
        verse: passage.verse,
      ),
      from: BibleTranslation.nwt,
      to: translation,
    );
    final rawBook = books.cast<Book?>().firstWhere(
      (b) => b?.id == mapped.bookId,
      orElse: () => null,
    );
    if (rawBook == null) {
      return;
    }
    await _openReaderForPassage(
      context,
      book: localizeBookForTranslation(rawBook, translation),
      chapter: mapped.chapter,
      verse: mapped.verse,
    );
  }

  Future<void> _openHomeVerse(
    BuildContext context,
    List<Book> books,
    HomeVerse verse,
  ) async {
    final rawBook = books.cast<Book?>().firstWhere(
      (b) => b?.id == verse.bookId,
      orElse: () => null,
    );
    if (rawBook == null) {
      return;
    }
    final translation = _activeTranslation;
    await _openReaderForPassage(
      context,
      book: localizeBookForTranslation(rawBook, translation),
      chapter: verse.chapter,
      verse: verse.verse,
    );
  }

  String _recentSignature(List<RecentPassage> recent) {
    if (recent.isEmpty) {
      return '';
    }
    return recent
        .map((p) => '${p.bookId}:${p.chapter}:${p.verse}@${p.openedAt}')
        .join(',');
  }

  String _homeDayKey(DateTime now) =>
      '${now.year}-${now.month.toString().padLeft(2, '0')}-'
      '${now.day.toString().padLeft(2, '0')}';

  String _homeVerseToken(AppSettings settings, List<RecentPassage> recent) {
    return switch (settings.homeVerseSource) {
      HomeVerseSource.hidden => 'hidden',
      HomeVerseSource.lastRead => 'lastRead|${_recentSignature(recent)}',
      HomeVerseSource.favourite =>
        'favourite|${settings.favouriteVerse?.encode() ?? ''}',
      HomeVerseSource.random => 'random|$_homeRandomSeed',
      HomeVerseSource.recentRotation =>
        'rotation|$_homeRotationIndex|${_recentSignature(recent)}',
      HomeVerseSource.verseOfDay => 'day|${_homeDayKey(DateTime.now())}',
    };
  }

  HomeVerse? _homeVerseFromVerse(Verse? verse) {
    if (verse == null || verse.text.trim().isEmpty) {
      return null;
    }
    return HomeVerse.fromVerse(verse);
  }

  Future<HomeVerse?> _resolveHomeVerse(
    AppSettings settings,
    List<RecentPassage> recent,
  ) async {
    final repository = _repository;
    if (repository == null) {
      return null;
    }
    final translation = settings.translation;

    Future<HomeVerse?> loadCanonical(int bookId, int chapter, int verse) async {
      final mapped = convertVerseReference(
        VerseRef(bookId: bookId, chapter: chapter, verse: verse),
        from: BibleTranslation.nwt,
        to: translation,
      );
      final loaded = await repository.getVerse(
        mapped.bookId,
        mapped.chapter,
        mapped.verse,
        translation: translation,
      );
      return _homeVerseFromVerse(loaded);
    }

    switch (settings.homeVerseSource) {
      case HomeVerseSource.hidden:
        return null;
      case HomeVerseSource.lastRead:
        if (recent.isEmpty) {
          return null;
        }
        final latest = recent.first;
        return loadCanonical(latest.bookId, latest.chapter, latest.verse);
      case HomeVerseSource.favourite:
        final favourite = settings.favouriteVerse;
        if (favourite == null) {
          return null;
        }
        return loadCanonical(
          favourite.bookId,
          favourite.chapter,
          favourite.verse,
        );
      case HomeVerseSource.random:
        final count = await repository.getVersesCount(translation: translation);
        if (count <= 0) {
          return null;
        }
        final loaded = await repository.getVerseAtIndex(
          Random(_homeRandomSeed).nextInt(count),
          translation: translation,
        );
        return _homeVerseFromVerse(loaded);
      case HomeVerseSource.recentRotation:
        if (recent.isEmpty) {
          return null;
        }
        final index = _homeRotationIndex < 0
            ? 0
            : _homeRotationIndex % recent.length;
        final passage = recent[index];
        return loadCanonical(passage.bookId, passage.chapter, passage.verse);
      case HomeVerseSource.verseOfDay:
        final count = await repository.getVersesCount(translation: translation);
        if (count <= 0) {
          return null;
        }
        final loaded = await repository.getVerseAtIndex(
          homeVerseOfDayIndex(DateTime.now(), count),
          translation: translation,
        );
        return _homeVerseFromVerse(loaded);
    }
  }

  Future<void> _openSearch(BuildContext context, List<Book> books) async {
    final repository = _repository;
    if (repository == null) {
      return;
    }

    await Navigator.of(context).push<void>(
      FastPageRoute<void>(
        builder: (_) => SearchScreen(
          repository: repository,
          books: books,
          maxVersesByChapter: _stateNotifier.value.maxVersesByChapter,
          bookmarksNotifier: _bookmarksNotifier,
          settingsNotifier: _settingsNotifier,
          recentPassagesNotifier: _recentPassagesNotifier,
          launcherBridge: _launcherBridge,
          onSwitchTranslation: _switchTranslation,
          hasNwtImported: _stateNotifier.value.hasNwtVerses,
          importedTranslations: _stateNotifier.value.importedTranslations,
        ),
      ),
    );
  }

  Future<void> _openBookmarks(
    BuildContext context,
    List<Book> books, {
    int initialTabIndex = 0,
  }) async {
    final repository = _repository;
    if (repository == null) {
      return;
    }

    await Navigator.of(context).push<void>(
      FastPageRoute<void>(
        builder: (_) => BookmarksScreen(
          repository: repository,
          books: books,
          notifier: _bookmarksNotifier,
          settingsNotifier: _settingsNotifier,
          recentPassagesNotifier: _recentPassagesNotifier,
          launcherBridge: _launcherBridge,
          onSwitchTranslation: _switchTranslation,
          hasNwtImported: _stateNotifier.value.hasNwtVerses,
          importedTranslations: _stateNotifier.value.importedTranslations,
          initialTabIndex: initialTabIndex,
        ),
      ),
    );
  }

  Future<void> _openMemorization(BuildContext context, List<Book> books) async {
    final repository = _repository;
    if (repository == null) {
      return;
    }

    await Navigator.of(context).push<void>(
      FastPageRoute<void>(
        builder: (routeContext) => MemorizationHubScreen(
          repository: repository,
          books: books,
          maxVersesByChapter: _stateNotifier.value.maxVersesByChapter,
          bookmarksNotifier: _bookmarksNotifier,
          settingsNotifier: _settingsNotifier,
          recentPassagesNotifier: _recentPassagesNotifier,
          launcherBridge: _launcherBridge,
          onSwitchTranslation: _switchTranslation,
          onOpenImport: () => _openReimport(
            routeContext,
            targetTranslation: _activeTranslation,
          ),
          hasNwtImported: _stateNotifier.value.hasNwtVerses,
          importedTranslations: _stateNotifier.value.importedTranslations,
        ),
      ),
    );
  }

  Future<void> _openReimport(
    BuildContext context, {
    BibleTranslation? targetTranslation,
    bool switchToTargetOnComplete = false,
  }) async {
    final importer = _importer;
    final repository = _repository;
    if (importer == null || repository == null) {
      return;
    }

    var selectedImportTranslation =
        targetTranslation ??
        (_activeTranslation.requiresEpubImport
            ? _activeTranslation
            : defaultImportTranslation());

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    await navigator.push<void>(
      FastPageRoute<void>(
        builder: (routeContext) => ImportEpubScreen(
          importer: importer,
          translation: selectedImportTranslation,
          onTranslationSelected: (t) => selectedImportTranslation = t,
          canCancel: true,
          filePicker: widget.filePicker,
          loadImportedTranslations: repository.getImportedTranslations,
          onImportCompleted: (report) async {
            repository.clearChapterCache();
            if (_settingsNotifier != null &&
                (switchToTargetOnComplete || targetTranslation == null)) {
              await _settingsNotifier!.update(
                _settingsNotifier!.value.copyWith(
                  translation: selectedImportTranslation,
                ),
              );
            }
            final activeTranslation = _activeTranslation;
            final books = await repository.getAllBooks();
            final maxVersesByChapter = await repository.getMaxVersesByChapter(
              translation: activeTranslation,
            );
            final importedTranslations = await _loadImportedTranslations(
              repository,
            );
            await _bookmarksNotifier?.load();
            await _recentPassagesNotifier?.load();
            if (!_disposed) {
              _stateNotifier.value = _AppState(
                isLoading: false,
                books: books,
                hasImportedVerses: true,
                importedTranslations: importedTranslations,
                maxVersesByChapter: maxVersesByChapter,
              );
            }
            if (routeContext.mounted) {
              Navigator.of(routeContext).pop();
            }
            messenger
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(
                  content: Text(
                    'Библия обновлена: ${report.chaptersCount} глав',
                  ),
                ),
              );
          },
        ),
      ),
    );
  }

  Future<void> _openAbout(BuildContext context) async {
    final appVersion = await resolveAboutVersion(_appUpdater);
    if (!context.mounted) {
      return;
    }
    await Navigator.of(context).push<void>(
      FastPageRoute<void>(
        builder: (aboutContext) => AboutScreen(
          appVersion: appVersion,
          onReimportEpub: () {
            Navigator.of(aboutContext).pop();
            _openReimport(context);
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _launcherBridge.setOnExternalPassageOpened(null);
    if (_ownsLauncherBridge) {
      _launcherBridge.dispose();
    }
    _settingsNotifier?.removeListener(_syncThemeSettings);
    _recentPassagesNotifier?.removeListener(_syncWidgetFromRecent);
    _settingsNotifier?.dispose();
    _recentPassagesNotifier?.dispose();
    _bookmarksNotifier?.dispose();
    _verseListNotifier?.dispose();
    _bookUsageNotifier?.dispose();
    _collectingVerseList.dispose();
    _stateNotifier.dispose();
    _openedDatabase?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_AppState>(
      valueListenable: _stateNotifier,
      builder: (context, state, _) {
        if (state.isLoading) {
          return Scaffold(
            body: DelayedLoading(
              builder: (context) => const Center(
                child: CircularProgressIndicator(
                  key: Key('app_loading_indicator'),
                ),
              ),
            ),
          );
        }

        if (state.errorMessage != null) {
          return Scaffold(
            body: SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(state.errorMessage!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _initialize,
                        child: const Text('Повторить'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        if (!state.hasImportedVerses) {
          var initialTranslation = BibleTranslation.nwt;
          return ImportEpubScreen(
            importer: _importer!,
            filePicker: widget.filePicker,
            onTranslationSelected: (t) => initialTranslation = t,
            onUseSynodal: () => _handleUseSynodalFromImport(context),
            onImportCompleted: (report) => _handleInitialImportCompleted(
              context,
              report,
              translation: initialTranslation,
            ),
          );
        }

        return ValueListenableBuilder<AppSettings>(
          valueListenable: _settingsNotifier!,
          builder: (context, settings, _) {
            final localizedBooks = localizeBooksForTranslation(
              state.books,
              settings.translation,
            );
            return ValueListenableBuilder<List<RecentPassage>>(
              valueListenable: _recentPassagesNotifier!,
              builder: (context, recentPassages, _) {
                final verseList = _verseListNotifier!;
                final bookUsage = _bookUsageNotifier!;
                return ListenableBuilder(
                  listenable: Listenable.merge(<Listenable>[
                    verseList,
                    bookUsage,
                    _collectingVerseList,
                  ]),
                  builder: (context, _) {
                    _scheduleStartupUpdateCheck(context);
                    return QuickInputScreen(
                      books: localizedBooks,
                      maxVersesByChapter: state.maxVersesByChapter,
                      recentPassages: recentPassages,
                      homeVerseSource: settings.homeVerseSource,
                      homeVerseToken: _homeVerseToken(settings, recentPassages),
                      loadHomeVerse: () =>
                          _resolveHomeVerse(settings, recentPassages),
                      onOpenHomeVerse: (verse) =>
                          _openHomeVerse(context, state.books, verse),
                      autoOpenVerse: settings.autoOpenVerse,
                      bookNumberInput: settings.bookNumberInput,
                      bookGridInput: settings.bookGridInput,
                      frequentBooksExpanded: settings.frequentBooksExpanded,
                      onToggleFrequentBooks:
                          _settingsNotifier!.toggleFrequentBooksExpanded,
                      leftHandedMode: settings.leftHandedMode,
                      backgroundAssetPath: _backgroundAssetPath,
                      activeTranslation: settings.translation,
                      importedTranslations: state.importedTranslations,
                      onToggleTranslation: () =>
                          _switchTranslation(settings.translation.toggled),
                      onSelectTranslation: _switchTranslation,
                      onPrefetchChapter: (book, chapter) =>
                          _repository?.prefetchChapter(
                            book.id,
                            chapter,
                            translation: settings.translation,
                          ),
                      frequentBookIds: frequentBookIds(bookUsage.value),
                      collectingVerseList: _collectingVerseList.value,
                      verseListCount: verseList.value.length,
                      onOpenVerseList: () =>
                          _openVerseList(context, state.books),
                      onFinishCollecting: () =>
                          _openVerseList(context, state.books),
                      onOpenReference: (reference) => _collectingVerseList.value
                          ? _addToVerseList(context, state.books, reference)
                          : _openReaderForReference(context, reference),
                      onOpenRecent: (passage) =>
                          _openRecent(context, state.books, passage),
                      onOpenSearch: () => _openSearch(context, state.books),
                      onOpenBookmarks: () =>
                          _openBookmarks(context, state.books),
                      onOpenNotebook: () => _openBookmarks(
                        context,
                        state.books,
                        initialTabIndex: 2,
                      ),
                      onOpenMemorization: () =>
                          _openMemorization(context, state.books),
                      onAddBookmark: (reference) async {
                        final canonical = convertVerseReference(
                          VerseRef(
                            bookId: reference.book.id,
                            chapter: reference.chapter,
                            verse: reference.verse ?? 1,
                          ),
                          from: settings.translation,
                          to: BibleTranslation.nwt,
                        );
                        await _bookmarksNotifier?.add(
                          bookId: canonical.bookId,
                          chapter: canonical.chapter,
                          verse: canonical.verse,
                        );
                      },
                      onImportEpub: () => _openReimport(context),
                      onSecretGesture: () => _toggleExtendedMode(context),
                      onOpenSettings: () => showReaderSettingsSheet(
                        context,
                        _settingsNotifier!,
                        onSelectTranslation: _switchTranslation,
                        hasNwtImported: state.hasNwtVerses,
                        importedTranslations: state.importedTranslations,
                      ),
                      onCheckUpdates: () =>
                          checkForAppUpdate(context, _appUpdater),
                      onOpenAbout: () => _openAbout(context),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
