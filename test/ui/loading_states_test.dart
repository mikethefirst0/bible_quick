import 'dart:async';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/data/epub_importer.dart';
import 'package:bib_go/domain/models/bible_record.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/versification_mapper.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/epub_import_notifier.dart';
import 'package:bib_go/ui/import_epub_screen.dart';
import 'package:bib_go/ui/memorization/memorization_hub_screen.dart';
import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/search_screen.dart';
import 'package:bib_go/ui/widgets/add_verses_to_record_sheet.dart';
import 'package:bib_go/ui/widgets/bible_record_editor.dart';
import 'package:bib_go/ui/widgets/loading_state.dart';
import 'package:bib_go/ui/widgets/parallel_passages_sheet.dart';
import 'package:bib_go/ui/widgets/reader_chrome.dart';
import 'package:bib_go/ui/widgets/responsive_container.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _ControlledImporter extends EpubImporter {
  _ControlledImporter(super.db);

  final Completer<EpubImportReport> completer = Completer<EpubImportReport>();

  @override
  Future<EpubImportReport> importBytes(
    Uint8List epubBytes, {
    BibleTranslation translation = BibleTranslation.nwt,
    List<Book>? expectedBooks,
    AssetBundle? bundle,
    void Function(EpubImportProgress)? onProgress,
  }) {
    onProgress?.call(
      const EpubImportProgress(
        stage: EpubImportStage.parsingChapters,
        current: 1,
        total: 4,
        message: '',
      ),
    );
    return completer.future;
  }
}

void _setViewport(WidgetTester tester, {Size size = const Size(412, 915)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _flushFfiAndSettle(WidgetTester tester, {int attempts = 8}) async {
  for (var i = 0; i < attempts; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  int maxAttempts = 120,
}) async {
  for (var i = 0; i < maxAttempts; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
    if (finder.evaluate().isNotEmpty) {
      return;
    }
  }
}

Widget _mediaQueryApp({
  required Widget home,
  TextScaler textScaler = TextScaler.noScaling,
}) {
  return MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: textScaler),
        child: home,
      ),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  group('loading primitives', () {
    test('loading delay token is 400 ms', () {
      expect(AppMotion.loadingDelay, const Duration(milliseconds: 400));
    });

    testWidgets('DelayedLoading hides fast work and fades in after 400 ms', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DelayedLoading(
            semanticLabel: 'Загрузка записей',
            builder: (_) => const Text('Индикатор'),
          ),
        ),
      );

      expect(find.text('Индикатор'), findsNothing);
      await tester.pump(const Duration(milliseconds: 399));
      expect(find.text('Индикатор'), findsNothing);

      await tester.pump(const Duration(milliseconds: 1));
      expect(find.text('Индикатор'), findsOneWidget);
      final opacityFinder = find.ancestor(
        of: find.text('Индикатор'),
        matching: find.byType(Opacity),
      );
      expect(opacityFinder, findsOneWidget);
      expect(tester.widget<Opacity>(opacityFinder).opacity, 0);

      final semantics = tester
          .widgetList<Semantics>(find.byType(Semantics))
          .where((widget) => widget.properties.label == 'Загрузка записей');
      expect(semantics, hasLength(1));
      expect(semantics.single.properties.liveRegion, isTrue);

      await tester.pumpAndSettle();
      expect(tester.widget<Opacity>(opacityFinder).opacity, 1);
    });

    testWidgets(
      'DelayedLoading cancels its pending timer on fast replacement',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: DelayedLoading(builder: (_) => const Text('Индикатор')),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('Индикатор'), findsNothing);

        await tester.pumpWidget(const MaterialApp(home: Text('Готово')));
        expect(find.text('Готово'), findsOneWidget);
        // No extra pump here: a leaked Timer would fail the test teardown.
      },
    );

    testWidgets('DelayedLoading respects reduced motion without fade', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: DelayedLoading(builder: (_) => const Text('Индикатор')),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Индикатор'), findsOneWidget);
      expect(
        find.ancestor(
          of: find.text('Индикатор'),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
    });

    testWidgets('SkeletonBox uses the quiet surface token and stays static', (
      WidgetTester tester,
    ) async {
      final theme = ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Center(
              child: SkeletonShimmer(
                child: SkeletonBox(key: Key('box'), width: 40, height: 12),
              ),
            ),
          ),
        ),
      );

      final box = find.byKey(const Key('box'));
      expect(tester.getSize(box), const Size(40, 12));
      final container = tester.widget<Container>(
        find.descendant(of: box, matching: find.byType(Container)),
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color, theme.colorScheme.surfaceContainerHighest);
      expect(decoration.borderRadius, BorderRadius.circular(8));
      expect(find.byType(ShaderMask), findsNothing);
    });

    testWidgets('ReaderSkeleton mirrors reading geometry without overflow', (
      WidgetTester tester,
    ) async {
      _setViewport(tester, size: const Size(360, 800));
      await tester.pumpWidget(
        _mediaQueryApp(
          textScaler: const TextScaler.linear(2.0),
          home: const Scaffold(
            body: ReaderSkeleton(maxWidth: 640, fontSize: 20, lineHeight: 1.6),
          ),
        ),
      );

      expect(find.byKey(const Key('reader_skeleton')), findsNothing);
      await tester.pump(const Duration(milliseconds: 399));
      expect(find.byKey(const Key('reader_skeleton')), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reader_skeleton')), findsOneWidget);
      expect(tester.takeException(), isNull);
      final scroll = tester.widget<SingleChildScrollView>(
        find.byKey(const Key('reader_skeleton')),
      );
      expect(scroll.padding, const EdgeInsets.fromLTRB(16, 8, 16, 8));
      final column = tester.widget<ResponsiveContainer>(
        find.descendant(
          of: find.byKey(const Key('reader_skeleton')),
          matching: find.byType(ResponsiveContainer),
        ),
      );
      expect(column.maxWidth, 640);
      expect(
        find.descendant(
          of: find.byKey(const Key('reader_skeleton')),
          matching: find.byType(SkeletonBox),
        ),
        findsWidgets,
      );
    });
  });

  group('screen loading states', () {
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

    testWidgets('search shows a delayed skeleton then real hits', (
      WidgetTester tester,
    ) async {
      _setViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: SearchScreen(
            repository: repository,
            books: allBooks,
            debounceDuration: Duration.zero,
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('search_input_field')),
        'царств',
      );
      await tester.pump();
      expect(find.byKey(const Key('search_results_skeleton')), findsNothing);
      await tester.pump(const Duration(milliseconds: 399));
      expect(find.byKey(const Key('search_results_skeleton')), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(find.byKey(const Key('search_results_skeleton')), findsOneWidget);
      expect(find.byType(ListTile), findsNWidgets(6));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search_results_skeleton')), findsOneWidget);

      await _flushFfiAndSettle(tester);
      expect(find.byKey(const Key('search_results_skeleton')), findsNothing);
      expect(find.byKey(const Key('search_hit_40_6_33')), findsOneWidget);
    });

    testWidgets(
      'records skeleton matches card geometry and record search is delayed',
      (WidgetTester tester) async {
        _setViewport(tester);
        final saved = await tester.runAsync(
          () => repository.addBibleRecord(
            title: 'Утро',
            text: 'Короткая запись',
            createdAt: 1000,
            updatedAt: 1000,
          ),
        );
        final recordId = saved!.id!;

        await tester.pumpWidget(
          MaterialApp(
            home: BookmarksScreen(
              repository: repository,
              books: allBooks,
              initialTabIndex: 2,
            ),
          ),
        );
        expect(find.byKey(const Key('bible_records_loading')), findsNothing);
        await tester.pump(const Duration(milliseconds: 399));
        expect(find.byKey(const Key('bible_records_loading')), findsNothing);
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pumpAndSettle();
        final skeleton = find.byKey(const Key('bible_records_loading'));
        expect(skeleton, findsOneWidget);
        final skeletonCards = find.descendant(
          of: skeleton,
          matching: find.byType(Card),
        );
        expect(skeletonCards, findsNWidgets(4));
        final skeletonSize = tester.getSize(skeletonCards.first);
        final skeletonList = tester.widget<ListView>(
          find.descendant(of: skeleton, matching: find.byType(ListView)),
        );
        expect(skeletonList.padding, const EdgeInsets.only(top: 4, bottom: 24));

        await _pumpUntilFound(tester, find.byKey(Key('record_card_$recordId')));
        await tester.pumpAndSettle();
        expect(skeleton, findsNothing);
        final realCard = find.byKey(Key('record_card_$recordId'));
        expect(tester.getSize(realCard), skeletonSize);
        final realList = tester.widget<SliverPadding>(
          find.ancestor(of: realCard, matching: find.byType(SliverPadding)).first,
        );
        expect(realList.padding, skeletonList.padding);

        await tester.enterText(
          find.byKey(const Key('record_search_input')),
          'Короткая',
        );
        await tester.pump();
        expect(find.byKey(const Key('records_search_loading')), findsNothing);
        await tester.pump(const Duration(milliseconds: 399));
        expect(find.byKey(const Key('records_search_loading')), findsNothing);
        await tester.pump(const Duration(milliseconds: 1));
        await tester.pump();
        expect(find.byKey(const Key('records_search_loading')), findsOneWidget);
        await _flushFfiAndSettle(tester);
        expect(find.byKey(const Key('records_search_loading')), findsNothing);
        expect(realCard, findsOneWidget);
      },
    );

    testWidgets('memorization hub shows a delayed skeleton then content', (
      WidgetTester tester,
    ) async {
      _setViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: MemorizationHubScreen(repository: repository, books: allBooks),
        ),
      );

      expect(find.byKey(const Key('memory_hub_skeleton')), findsNothing);
      await tester.pump(const Duration(milliseconds: 399));
      expect(find.byKey(const Key('memory_hub_skeleton')), findsNothing);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('memory_hub_skeleton')), findsOneWidget);

      await _pumpUntilFound(
        tester,
        find.byKey(const Key('memory_summary_card')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('memory_hub_skeleton')), findsNothing);
      expect(find.byKey(const Key('memory_summary_card')), findsOneWidget);
    });

    testWidgets('parallel translations use a delayed skeleton', (
      WidgetTester tester,
    ) async {
      _setViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  key: const Key('open_parallels'),
                  onPressed: () {
                    unawaited(
                      showParallelPassagesSheet(
                        context,
                        repository: repository,
                        sourceRef: const VerseRef(
                          bookId: 40,
                          chapter: 6,
                          verse: 33,
                        ),
                        sourceTitle: 'Мф 6:33',
                        parallels: const <VerseRef>[],
                        translation: BibleTranslation.nwt,
                      ),
                    );
                  },
                  child: const Text('Открыть'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_parallels')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('parallel_translations_skeleton')),
        findsOneWidget,
      );
      expect(find.byType(ListTile), findsNWidgets(3));

      await _pumpUntilFound(
        tester,
        find.byKey(const Key('parallel_translations_empty')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('parallel_translations_skeleton')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('parallel_translations_empty')),
        findsOneWidget,
      );
    });

    testWidgets('add-to-record sheet skeleton then inline row progress', (
      WidgetTester tester,
    ) async {
      _setViewport(tester);
      final saved = await tester.runAsync(
        () => repository.addBibleRecord(
          title: 'Утро',
          text: 'Существующая запись',
          createdAt: 1000,
          updatedAt: 1000,
        ),
      );
      final recordId = saved!.id!;
      String? sheetResult;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  key: const Key('open_add_sheet'),
                  onPressed: () async {
                    sheetResult = await showAddVersesToRecordSheet(
                      context,
                      repository: repository,
                      books: allBooks,
                      versesText: '6:33 «Текст»',
                    );
                  },
                  child: const Text('Открыть'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_add_sheet')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add_to_record_loading')), findsOneWidget);

      await _pumpUntilFound(
        tester,
        find.byKey(Key('add_to_record_pick_$recordId')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('add_to_record_loading')), findsNothing);

      await tester.tap(find.byKey(Key('add_to_record_pick_$recordId')));
      await tester.pump();
      expect(
        find.byKey(Key('add_to_record_progress_$recordId')),
        findsOneWidget,
      );
      final newButton = tester.widget<FilledButton>(
        find.byKey(const Key('add_to_record_new_button')),
      );
      expect(newButton.onPressed, isNull);

      await _flushFfiAndSettle(tester);
      expect(find.text('Добавить стихи в запись'), findsNothing);
      expect(sheetResult, 'Стихи добавлены в запись');
      expect(find.byKey(Key('add_to_record_progress_$recordId')), findsNothing);
    });

    testWidgets('add-to-record new record shows inline button progress', (
      WidgetTester tester,
    ) async {
      _setViewport(tester);
      String? sheetResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  key: const Key('open_add_sheet'),
                  onPressed: () async {
                    sheetResult = await showAddVersesToRecordSheet(
                      context,
                      repository: repository,
                      books: allBooks,
                      versesText: '6:33 «Текст»',
                    );
                  },
                  child: const Text('Открыть'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_add_sheet')));
      await tester.pumpAndSettle();
      await _flushFfiAndSettle(tester);
      expect(find.byKey(const Key('add_to_record_empty_text')), findsOneWidget);

      await tester.tap(find.byKey(const Key('add_to_record_new_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bible_record_save_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.byKey(const Key('add_to_record_new_progress')),
        findsOneWidget,
      );

      await _flushFfiAndSettle(tester);
      expect(find.byKey(const Key('add_to_record_new_progress')), findsNothing);
      expect(find.text('Добавить стихи в запись'), findsNothing);
      expect(sheetResult, 'Запись создана');
    });

    testWidgets('manual record save shows inline progress in disabled button', (
      WidgetTester tester,
    ) async {
      _setViewport(tester);
      final completer = Completer<BibleRecord>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BibleRecordEditor(
              books: allBooks,
              onSave: (draft, id) => completer.future,
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const Key('bible_record_input')),
        'Заметка',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('bible_record_save_button')));
      await tester.pump();

      expect(
        find.byKey(const Key('bible_record_save_progress')),
        findsOneWidget,
      );
      final button = tester.widget<FilledButton>(
        find.byKey(const Key('bible_record_save_button')),
      );
      expect(button.onPressed, isNull);
      expect(find.text('Сохранить'), findsOneWidget);

      completer.complete(
        const BibleRecord(
          id: 1,
          title: 'Заметка',
          text: 'Заметка',
          updatedAt: 1000,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bible_record_save_progress')), findsNothing);
      expect(find.text('Сохранено'), findsOneWidget);
      expect(find.text('Запись сохранена'), findsOneWidget);
    });

    testWidgets(
      'import screen shows percents and inline progress at 200% text',
      (WidgetTester tester) async {
        _setViewport(tester, size: const Size(360, 640));
        final importer = _ControlledImporter(db);
        EpubImportReport? completed;
        await tester.pumpWidget(
          _mediaQueryApp(
            textScaler: const TextScaler.linear(2.0),
            home: ImportEpubScreen(
              importer: importer,
              filePicker: () async => PickedEpubFile(
                name: 'bible.epub',
                bytes: Uint8List.fromList(<int>[1]),
              ),
              onImportCompleted: (report) => completed = report,
            ),
          ),
        );

        final pickButton = find.byKey(const Key('pick_epub_button'));
        await tester.ensureVisible(pickButton);
        await tester.tap(pickButton);
        await tester.pump();
        await tester.pump();

        expect(find.byKey(const Key('import_button_progress')), findsOneWidget);
        expect(find.byKey(const Key('import_progress_bar')), findsOneWidget);
        expect(find.text('Разбор глав (1/4) · 25%'), findsOneWidget);
        expect(find.text('Импорт: 25%'), findsOneWidget);
        expect(tester.takeException(), isNull);
        final bar = tester.widget<LinearProgressIndicator>(
          find.byKey(const Key('import_progress_bar')),
        );
        expect(bar.value, 0.25);
        final button = tester.widget<FilledButton>(pickButton);
        expect(button.onPressed, isNull);

        importer.completer.complete(
          const EpubImportReport(
            booksCount: 1,
            chaptersCount: 1,
            versesCount: 1,
            missingVerses: <MissingVerseEntry>[],
          ),
        );
        await tester.pumpAndSettle();
        expect(completed, isNotNull);
        expect(find.byKey(const Key('import_button_progress')), findsNothing);
        expect(find.byKey(const Key('import_progress_bar')), findsNothing);
      },
    );

    testWidgets('synodal button shows inline spinner while loading', (
      WidgetTester tester,
    ) async {
      _setViewport(tester);
      final completer = Completer<void>();
      await tester.pumpWidget(
        MaterialApp(
          home: ImportEpubScreen(
            importer: _ControlledImporter(db),
            onImportCompleted: (_) {},
            onUseSynodal: () => completer.future,
          ),
        ),
      );

      final button = find.byKey(const Key('use_synodal_button'));
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(find.byKey(const Key('synodal_button_progress')), findsOneWidget);
      expect(tester.widget<OutlinedButton>(button).onPressed, isNull);

      completer.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('synodal_button_progress')), findsNothing);
    });
  });
}
