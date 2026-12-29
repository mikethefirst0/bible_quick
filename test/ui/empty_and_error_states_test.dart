import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/data/epub_importer.dart';
import 'package:bib_go/domain/memorization/memory_progress.dart';
import 'package:bib_go/domain/models/bible_record.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/search_hit.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/search_query.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/epub_import_notifier.dart';
import 'package:bib_go/ui/import_epub_screen.dart';
import 'package:bib_go/ui/memorization/memorization_hub_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/search_screen.dart';
import 'package:bib_go/ui/verse_list_notifier.dart';
import 'package:bib_go/ui/verse_list_screen.dart';
import 'package:bib_go/ui/widgets/add_verses_to_record_sheet.dart';
import 'package:bib_go/ui/widgets/empty_state_view.dart';
import 'package:bib_go/ui/widgets/swipe_action.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Repository with one-shot failures used to exercise retry paths.
class _FlakyRepository extends BibleRepository {
  _FlakyRepository(super.db);

  int recordListFailures = 0;
  bool failRecordSearch = false;
  int searchFailures = 0;
  int memoryLoadFailures = 0;
  int memoryLoadCalls = 0;

  @override
  Future<List<BibleRecord>> listBibleRecords() async {
    if (recordListFailures > 0) {
      recordListFailures--;
      throw StateError('database unavailable');
    }
    return super.listBibleRecords();
  }

  @override
  Future<List<BibleRecord>> searchBibleRecords(
    String query, {
    bool forceLikeFallback = false,
  }) async {
    if (failRecordSearch) {
      throw StateError('search unavailable');
    }
    return super.searchBibleRecords(
      query,
      forceLikeFallback: forceLikeFallback,
    );
  }

  @override
  Future<List<SearchHit>> searchVersesRanked(
    CompiledSearchQuery query, {
    BibleTranslation translation = BibleTranslation.nwt,
    SearchScope scope = SearchScope.all,
    bool forceLikeFallback = false,
    int maxCandidates = 40000,
  }) async {
    if (searchFailures > 0) {
      searchFailures--;
      throw StateError('search unavailable');
    }
    return super.searchVersesRanked(
      query,
      translation: translation,
      scope: scope,
      forceLikeFallback: forceLikeFallback,
      maxCandidates: maxCandidates,
    );
  }

  @override
  Future<Map<String, MemoryProgress>> loadMemoryProgress() async {
    memoryLoadCalls++;
    if (memoryLoadFailures > 0) {
      memoryLoadFailures--;
      throw StateError('progress unavailable');
    }
    return super.loadMemoryProgress();
  }
}

/// Importer that fails the first attempt and succeeds on retry.
class _FlakyEpubImporter extends EpubImporter {
  _FlakyEpubImporter(super.db);

  int attempts = 0;

  @override
  Future<EpubImportReport> importBytes(
    Uint8List epubBytes, {
    BibleTranslation translation = BibleTranslation.nwt,
    List<Book>? expectedBooks,
    AssetBundle? bundle,
    void Function(EpubImportProgress)? onProgress,
  }) async {
    attempts++;
    if (attempts == 1) {
      throw StateError('archive unreadable');
    }
    onProgress?.call(
      const EpubImportProgress(
        stage: EpubImportStage.completed,
        current: 1,
        total: 1,
        message: 'done',
      ),
    );
    return const EpubImportReport(
      booksCount: 1,
      chaptersCount: 1,
      versesCount: 1,
      missingVerses: <MissingVerseEntry>[],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Database db;
  late BibleRepository repository;
  late List<Book> allBooks;

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
    await repository.loadBooksFromAssets();
    allBooks = await repository.getAllBooks();
    await db.transaction((txn) async {
      await txn.insert(
        BibleDatabase.versesTable,
        const Verse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Синтетическое Царство и всё доброе.',
        ).toMap(),
      );
    });
  });

  tearDown(() async {
    await db.close();
  });

  void setPhoneViewport(
    WidgetTester tester, {
    Size size = const Size(412, 915),
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<void> flushFfiAndSettle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  void expectNoExclamation(WidgetTester tester) {
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      final copy = text.data ?? text.textSpan?.toPlainText() ?? '';
      expect(
        copy.contains('!'),
        isFalse,
        reason: 'State copy must stay calm: "$copy"',
      );
    }
  }

  Future<void> pushRoute(WidgetTester tester, Widget screen) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const Key('host_open_route'),
                onPressed: () => Navigator.of(
                  context,
                ).push<void>(MaterialPageRoute<void>(builder: (_) => screen)),
                child: const Text('Открыть'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('host_open_route')));
    await tester.pumpAndSettle();
  }

  Future<void> expectEmptyTabPopsBack(
    WidgetTester tester, {
    required int initialTabIndex,
    required String titleKey,
    required String actionKey,
  }) async {
    setPhoneViewport(tester);
    await pushRoute(
      tester,
      BookmarksScreen(
        repository: repository,
        books: allBooks,
        initialTabIndex: initialTabIndex,
      ),
    );
    await flushFfiAndSettle(tester);

    expect(find.byKey(Key(titleKey)), findsOneWidget);
    final action = find.byKey(Key(actionKey));
    expect(action, findsOneWidget);
    expect(
      find.descendant(of: find.byType(EmptyStateView), matching: action),
      findsOneWidget,
    );
    expectNoExclamation(tester);

    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('host_open_route')), findsOneWidget);
  }

  group('EmptyStateView action', () {
    testWidgets(
      'shows one primary action, keeps quiet chrome and 48dp target',
      (tester) async {
        setPhoneViewport(tester);
        var tapped = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: EmptyStateView(
                icon: Icons.search,
                title: 'Найдите стих',
                message: 'Введите ссылку вроде «Мф 6:33» или слова из текста.',
                actionLabel: 'Ввести запрос',
                actionKey: const Key('empty_action_demo'),
                onAction: () => tapped++,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final action = find.byKey(const Key('empty_action_demo'));
        expect(action, findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(EmptyStateView),
            matching: find.byType(FilledButton),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(EmptyStateView),
            matching: find.byType(Icon),
          ),
          findsOneWidget,
        );
        final size = tester.getSize(action);
        expect(size.height, greaterThanOrEqualTo(48));
        expect(size.width, greaterThanOrEqualTo(48));
        expectNoExclamation(tester);

        await tester.tap(action);
        await tester.pump();
        expect(tapped, 1);
      },
    );

    testWidgets('fits 360 dp at text scale 2.0 without overflow', (
      tester,
    ) async {
      setPhoneViewport(tester, size: const Size(360, 640));
      var tapped = 0;

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
          home: Scaffold(
            body: EmptyStateView(
              icon: Icons.menu_book_outlined,
              title: 'Стихи не найдены',
              message: 'В выбранном переводе эта глава пока отсутствует.',
              actionLabel: 'Переключить перевод',
              actionKey: const Key('large_text_action'),
              onAction: () => tapped++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final action = find.byKey(const Key('large_text_action'));
      expect(action, findsOneWidget);
      expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pump();
      expect(tapped, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('Bookmarks empty tabs', () {
    testWidgets('empty bookmarks offer a warm action back to verses', (
      tester,
    ) async {
      await expectEmptyTabPopsBack(
        tester,
        initialTabIndex: 0,
        titleKey: 'bookmarks_empty_text',
        actionKey: 'bookmarks_empty_action',
      );
    });

    testWidgets('empty notes offer a warm action back to verses', (
      tester,
    ) async {
      await expectEmptyTabPopsBack(
        tester,
        initialTabIndex: 1,
        titleKey: 'notes_empty_text',
        actionKey: 'notes_empty_action',
      );
    });

    testWidgets('empty highlights offer a warm action back to verses', (
      tester,
    ) async {
      await expectEmptyTabPopsBack(
        tester,
        initialTabIndex: 3,
        titleKey: 'highlights_empty_text',
        actionKey: 'highlights_empty_action',
      );
    });

    testWidgets('empty records keep the existing visible create button', (
      tester,
    ) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(
            repository: repository,
            books: allBooks,
            initialTabIndex: 2,
          ),
        ),
      );
      await flushFfiAndSettle(tester);

      expect(find.byKey(const Key('bible_records_empty_text')), findsOneWidget);
      expect(find.byKey(const Key('add_bible_record_button')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(EmptyStateView),
          matching: find.byType(FilledButton),
        ),
        findsNothing,
      );
      expectNoExclamation(tester);
    });
  });

  group('Records states', () {
    testWidgets('records load error retries and recovers', (tester) async {
      setPhoneViewport(tester);
      final flaky = _FlakyRepository(db)..recordListFailures = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(
            repository: flaky,
            books: allBooks,
            initialTabIndex: 2,
          ),
        ),
      );
      await flushFfiAndSettle(tester);

      expect(find.text('Не удалось загрузить записи'), findsOneWidget);
      final retry = find.byKey(const Key('bible_records_retry_button'));
      expect(retry, findsOneWidget);
      expect(
        find.descendant(of: find.byType(EmptyStateView), matching: retry),
        findsOneWidget,
      );
      expectNoExclamation(tester);

      await tester.tap(retry);
      await flushFfiAndSettle(tester);
      expect(retry, findsNothing);
      expect(find.byKey(const Key('bible_records_empty_text')), findsOneWidget);
    });

    testWidgets('records search empty action clears the search', (
      tester,
    ) async {
      setPhoneViewport(tester);
      await tester.runAsync(
        () => repository.addBibleRecord(
          title: 'Яблоко',
          text: 'Короткая запись',
          createdAt: 1000,
          updatedAt: 1000,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(
            repository: repository,
            books: allBooks,
            initialTabIndex: 2,
          ),
        ),
      );
      await flushFfiAndSettle(tester);

      await tester.enterText(
        find.byKey(const Key('record_search_input')),
        'неттакого',
      );
      await tester.pump();
      await flushFfiAndSettle(tester);
      expect(
        find.byKey(const Key('records_search_empty_text')),
        findsOneWidget,
      );
      final clear = find.byKey(const Key('records_search_empty_action'));
      expect(clear, findsOneWidget);
      expectNoExclamation(tester);

      await tester.tap(clear);
      await flushFfiAndSettle(tester);
      expect(find.byKey(const Key('records_search_empty_text')), findsNothing);
      expect(find.byKey(const Key('record_card_1')), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(const Key('record_search_input')),
      );
      expect(field.controller!.text, isEmpty);
    });

    testWidgets('records search error retries the same query', (tester) async {
      setPhoneViewport(tester);
      final flaky = _FlakyRepository(db)..failRecordSearch = true;
      await tester.runAsync(
        () => flaky.addBibleRecord(
          title: 'Яблоко',
          text: 'Короткая запись',
          createdAt: 1000,
          updatedAt: 1000,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(
            repository: flaky,
            books: allBooks,
            initialTabIndex: 2,
          ),
        ),
      );
      await flushFfiAndSettle(tester);

      await tester.enterText(
        find.byKey(const Key('record_search_input')),
        'Яблоко',
      );
      await tester.pump();
      await flushFfiAndSettle(tester);
      final retry = find.byKey(const Key('records_search_retry_button'));
      expect(retry, findsOneWidget);
      expectNoExclamation(tester);

      flaky.failRecordSearch = false;
      await tester.tap(retry);
      await flushFfiAndSettle(tester);
      expect(retry, findsNothing);
      expect(find.byKey(const Key('record_card_1')), findsOneWidget);
    });

    testWidgets('records filter empty resets from inside EmptyStateView', (
      tester,
    ) async {
      setPhoneViewport(tester);
      await tester.runAsync(
        () => repository.addBibleRecord(
          title: 'Яблоко',
          text: 'Короткая запись',
          folder: 'Учёба',
          tags: const <String>['план'],
          createdAt: 1000,
          updatedAt: 1000,
        ),
      );
      await tester.runAsync(
        () => repository.addBibleRecord(
          title: 'Груша',
          text: 'Запись без тега',
          createdAt: 2000,
          updatedAt: 2000,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(
            repository: repository,
            books: allBooks,
            initialTabIndex: 2,
          ),
        ),
      );
      await flushFfiAndSettle(tester);

      final chip = find.byKey(const Key('record_filter_tag_план'));
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();

      final swipe = tester.widget<AppSwipeAction>(
        find.byKey(const Key('record_dismiss_1')),
      );
      swipe.onDismissed();
      await tester.pump();
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);

      expect(
        find.byKey(const Key('records_filter_empty_text')),
        findsOneWidget,
      );
      final reset = find.byKey(const Key('records_reset_filter_button'));
      expect(reset, findsOneWidget);
      expect(
        find.descendant(of: find.byType(EmptyStateView), matching: reset),
        findsOneWidget,
      );
      expectNoExclamation(tester);

      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('records_filter_empty_text')), findsNothing);
      expect(find.byKey(const Key('record_card_2')), findsOneWidget);
    });
  });

  group('Search states', () {
    Future<void> pumpSearch(WidgetTester tester, BibleRepository repo) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SearchScreen(
            repository: repo,
            books: allBooks,
            debounceDuration: Duration.zero,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('empty query prompt focuses the search field', (tester) async {
      setPhoneViewport(tester);
      await pumpSearch(tester, repository);

      expect(find.byKey(const Key('search_prompt_text')), findsOneWidget);
      final action = find.byKey(const Key('search_prompt_action'));
      expect(action, findsOneWidget);
      expectNoExclamation(tester);
      final fieldFinder = find.byKey(const Key('search_input_field'));
      expect(
        tester.widget<TextField>(fieldFinder).focusNode!.hasFocus,
        isFalse,
      );

      await tester.tap(action);
      await tester.pump();
      expect(tester.widget<TextField>(fieldFinder).focusNode!.hasFocus, isTrue);
    });

    testWidgets('invalid reference action selects the query for editing', (
      tester,
    ) async {
      setPhoneViewport(tester);
      await pumpSearch(tester, repository);

      await tester.tap(find.byKey(const Key('search_mode_reference')));
      await tester.pump();
      final fieldFinder = find.byKey(const Key('search_input_field'));
      await tester.enterText(fieldFinder, 'царство');
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('search_invalid_reference_text')),
        findsOneWidget,
      );
      final action = find.byKey(const Key('search_invalid_reference_action'));
      expect(action, findsOneWidget);
      expectNoExclamation(tester);

      await tester.tap(action);
      await tester.pump();
      final field = tester.widget<TextField>(fieldFinder);
      expect(field.focusNode!.hasFocus, isTrue);
      expect(field.controller!.selection.baseOffset, 0);
      expect(field.controller!.selection.extentOffset, 'царство'.length);
    });

    testWidgets('empty results action focuses and selects the query', (
      tester,
    ) async {
      setPhoneViewport(tester);
      await pumpSearch(tester, repository);

      final fieldFinder = find.byKey(const Key('search_input_field'));
      await tester.enterText(fieldFinder, 'длинноеслово');
      await tester.pump();
      await flushFfiAndSettle(tester);

      expect(find.byKey(const Key('search_empty_results')), findsOneWidget);
      final action = find.byKey(const Key('search_empty_action'));
      expect(action, findsOneWidget);
      expectNoExclamation(tester);

      await tester.tap(action);
      await tester.pump();
      final field = tester.widget<TextField>(fieldFinder);
      expect(field.focusNode!.hasFocus, isTrue);
      expect(field.controller!.selection.baseOffset, 0);
      expect(field.controller!.selection.extentOffset, 'длинноеслово'.length);
    });

    testWidgets('search error is calm, hides raw details and retries', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final flaky = _FlakyRepository(db)..searchFailures = 1;
      await pumpSearch(tester, flaky);

      await tester.enterText(
        find.byKey(const Key('search_input_field')),
        'царств',
      );
      await tester.pump();
      await flushFfiAndSettle(tester);

      expect(find.byKey(const Key('search_retry_button')), findsOneWidget);
      expect(find.text('Поиск не удался'), findsOneWidget);
      expect(
        find.text('Проверьте запрос и попробуйте ещё раз.'),
        findsOneWidget,
      );
      expect(find.textContaining('Bad state'), findsNothing);
      expectNoExclamation(tester);

      await tester.tap(find.byKey(const Key('search_retry_button')));
      await flushFfiAndSettle(tester);
      expect(find.byKey(const Key('search_retry_button')), findsNothing);
      expect(find.byKey(const Key('search_hit_40_6_33')), findsOneWidget);
    });
  });

  group('Verse list and add-to-record sheet', () {
    testWidgets('empty verse list promotes the add action and pops true', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final notifier = VerseListNotifier(repository);
      addTearDown(notifier.dispose);
      bool? popped;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                key: const Key('open_verse_list'),
                onPressed: () async {
                  popped = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => VerseListScreen(
                        notifier: notifier,
                        resolve: (_) => null,
                        readerBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  );
                },
                child: const Text('Открыть'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_verse_list')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('verse_list_empty')), findsOneWidget);
      final add = find.byKey(const Key('verse_list_add_button'));
      expect(add, findsOneWidget);
      expect(tester.widget<FilledButton>(add), isA<FilledButton>());
      expect(
        find.descendant(
          of: find.byType(EmptyStateView),
          matching: find.byType(FilledButton),
        ),
        findsNothing,
      );
      expectNoExclamation(tester);

      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(popped, isTrue);
      expect(find.byKey(const Key('open_verse_list')), findsOneWidget);
    });

    testWidgets('add-to-record sheet error retries into calm empty state', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final flaky = _FlakyRepository(db)..recordListFailures = 1;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  key: const Key('open_add_sheet'),
                  onPressed: () => showAddVersesToRecordSheet(
                    context,
                    repository: flaky,
                    books: allBooks,
                    versesText: 'Мф 6:33 «Синтетическое Царство и всё доброе.»',
                  ),
                  child: const Text('Добавить'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_add_sheet')));
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);

      expect(find.text('Записи не открылись'), findsOneWidget);
      expect(find.text('Попробуйте загрузить список ещё раз.'), findsOneWidget);
      final retry = find.byKey(const Key('add_to_record_retry_button'));
      expect(retry, findsOneWidget);
      expectNoExclamation(tester);

      await tester.tap(retry);
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);
      expect(find.byKey(const Key('add_to_record_retry_button')), findsNothing);
      expect(find.byKey(const Key('add_to_record_empty_text')), findsOneWidget);
      expect(find.byKey(const Key('add_to_record_new_button')), findsOneWidget);
      expectNoExclamation(tester);
    });
  });

  group('Reader empty chapter', () {
    testWidgets('keeps exact title and translation switch action', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final genesis = allBooks.firstWhere((book) => book.id == 1);
      var switched = false;

      await tester.pumpWidget(
        MaterialApp(
          home: ReaderScreen(
            book: genesis,
            chapter: 1,
            verses: const <Verse>[],
            onToggleTranslation: () => switched = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Стихи не найдены'), findsOneWidget);
      final switchButton = find.byKey(
        const Key('empty_chapter_switch_translation_button'),
      );
      expect(switchButton, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(EmptyStateView),
          matching: switchButton,
        ),
        findsOneWidget,
      );
      expectNoExclamation(tester);

      await tester.tap(switchButton);
      await tester.pump();
      expect(switched, isTrue);
    });

    testWidgets('falls back to back action when no translation callback', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final genesis = allBooks.firstWhere((book) => book.id == 1);
      await pushRoute(
        tester,
        ReaderScreen(book: genesis, chapter: 1, verses: const <Verse>[]),
      );
      await tester.pumpAndSettle();

      final back = find.byKey(const Key('empty_chapter_back_button'));
      expect(back, findsOneWidget);
      await tester.ensureVisible(back);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.byType(ReaderScreen), findsNothing);
      expect(find.byKey(const Key('host_open_route')), findsOneWidget);
    });
  });

  group('Memorization states', () {
    testWidgets('hub error retries with a calm message', (tester) async {
      setPhoneViewport(tester);
      final flaky = _FlakyRepository(db)..memoryLoadFailures = 1;
      await tester.pumpWidget(
        MaterialApp(
          home: MemorizationHubScreen(repository: flaky, books: allBooks),
        ),
      );
      await flushFfiAndSettle(tester);

      expect(find.text('Тренажёр не загрузился'), findsOneWidget);
      expect(
        find.text(
          'Не удалось прочитать сохранённый прогресс. Попробуйте ещё раз.',
        ),
        findsOneWidget,
      );
      final retry = find.byKey(const Key('memory_retry_button'));
      expect(retry, findsOneWidget);
      expectNoExclamation(tester);

      await tester.tap(retry);
      await flushFfiAndSettle(tester);
      expect(retry, findsNothing);
      expect(find.byKey(const Key('memory_summary_card')), findsOneWidget);
      expect(flaky.memoryLoadCalls, greaterThanOrEqualTo(2));
    });

    testWidgets('no-verse banner opens import and reloads data', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final flaky = _FlakyRepository(db);
      var importCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: MemorizationHubScreen(
            repository: flaky,
            books: allBooks,
            onOpenImport: () async => importCalls++,
          ),
        ),
      );
      await flushFfiAndSettle(tester);

      final banner = find.byKey(const Key('memory_no_verses_banner'));
      expect(banner, findsOneWidget);
      expect(find.text('В списке пока нет стихов'), findsOneWidget);
      expect(
        find.byKey(const Key('memory_no_verses_retry_button')),
        findsNothing,
      );
      final importButton = find.byKey(const Key('memory_import_button'));
      expect(importButton, findsOneWidget);
      expectNoExclamation(tester);
      final callsBefore = flaky.memoryLoadCalls;

      await tester.ensureVisible(importButton);
      await tester.tap(importButton);
      await flushFfiAndSettle(tester);
      expect(importCalls, 1);
      expect(flaky.memoryLoadCalls, greaterThan(callsBefore));
    });

    testWidgets('no-verse banner retries loading without import callback', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final flaky = _FlakyRepository(db);
      await tester.pumpWidget(
        MaterialApp(
          home: MemorizationHubScreen(repository: flaky, books: allBooks),
        ),
      );
      await flushFfiAndSettle(tester);

      expect(find.byKey(const Key('memory_no_verses_banner')), findsOneWidget);
      expect(find.byKey(const Key('memory_import_button')), findsNothing);
      final retry = find.byKey(const Key('memory_no_verses_retry_button'));
      expect(retry, findsOneWidget);
      expectNoExclamation(tester);
      final callsBefore = flaky.memoryLoadCalls;

      await tester.ensureVisible(retry);
      await tester.tap(retry);
      await flushFfiAndSettle(tester);
      expect(flaky.memoryLoadCalls, greaterThan(callsBefore));
      expect(find.byKey(const Key('memory_no_verses_banner')), findsOneWidget);
    });
  });

  testWidgets('import EPUB error shows retry and succeeds on retry', (
    tester,
  ) async {
    setPhoneViewport(tester);
    final importer = _FlakyEpubImporter(db);
    var completed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ImportEpubScreen(
          importer: importer,
          onImportCompleted: (_) => completed++,
          filePicker: () async => PickedEpubFile(
            name: 'bible.epub',
            bytes: Uint8List.fromList(<int>[1, 2, 3]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final pick = find.byKey(const Key('pick_epub_button'));
    await tester.ensureVisible(pick);
    await tester.tap(pick);
    await tester.pump();
    await flushFfiAndSettle(tester);

    expect(find.byKey(const Key('import_error_text')), findsOneWidget);
    final retry = find.byKey(const Key('import_retry_button'));
    expect(retry, findsOneWidget);
    expect(importer.attempts, 1);
    expect(completed, 0);
    expectNoExclamation(tester);

    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pump();
    await flushFfiAndSettle(tester);
    expect(importer.attempts, 2);
    expect(completed, 1);
    expect(find.byKey(const Key('import_error_text')), findsNothing);
  });
}
