import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/data/epub_importer.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/bible_record.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/epub_import_notifier.dart';
import 'package:bib_go/ui/haptics.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/widgets/add_verses_to_record_sheet.dart';
import 'package:bib_go/ui/widgets/bible_record_editor.dart';
import 'package:bib_go/ui/widgets/book_codes_sheet.dart';
import 'package:bib_go/ui/widgets/book_grid_keypad.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late List<String> platformHaptics;
  late List<Object?> rawHaptics;
  late List<String> fired;
  late List<Book> allBooks;
  late Database db;
  late BibleRepository repository;

  void mockPlatform({String? clipboardText}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            final args = call.arguments;
            if (args is String) {
              platformHaptics.add(args);
            } else {
              rawHaptics.add(args);
            }
          }
          if (call.method == 'Clipboard.getData' && clipboardText != null) {
            return <String, dynamic>{'text': clipboardText};
          }
          return null;
        });
  }

  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  setUp(() async {
    platformHaptics = <String>[];
    rawHaptics = <Object?>[];
    fired = <String>[];
    var tick = DateTime(2026, 1, 1, 12);
    AppHaptics.enabled = true;
    AppHaptics.reset();
    // Every clock read is one second later, so nothing is rate-limited.
    AppHaptics.clock = () => tick = tick.add(const Duration(seconds: 1));
    AppHaptics.onFired = fired.add;
    mockPlatform();

    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
    await repository.loadBooksFromAssets();
    await db.transaction((txn) async {
      for (final verse in const <Verse>[
        Verse(
          bookId: 40,
          chapter: 6,
          verse: 32,
          text: 'Синтетический стих 32.',
        ),
        Verse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Синтетический стих 33.',
        ),
        Verse(bookId: 46, chapter: 13, verse: 4, text: 'Синтетический стих 4.'),
      ]) {
        await txn.insert(BibleDatabase.versesTable, verse.toMap());
      }
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    AppHaptics.enabled = true;
    AppHaptics.reset();
    AppHaptics.clock = DateTime.now;
    AppHaptics.onFired = null;
    await db.close();
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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

  group('press feedback', () {
    testWidgets(
      'fires on pointer-down before the gesture is released and once per tap',
      (tester) async {
        setPhoneViewport(tester);
        final selected = <Book>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BookGridKeypad(
                books: allBooks,
                onBookSelected: selected.add,
              ),
            ),
          ),
        );

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('book_grid_tile_1'))),
        );
        await tester.pump();
        expect(fired, <String>['selection']);
        expect(selected, isEmpty, reason: 'the tap has not committed yet');

        await gesture.up();
        await tester.pumpAndSettle();
        expect(selected.map((b) => b.id), <int>[1]);
        expect(fired, <String>['selection']);
        expect(rawHaptics, isEmpty);
      },
    );

    testWidgets(
      'sheet filter chips fire selection on pointer-down and a row taps once',
      (tester) async {
        setPhoneViewport(tester);
        Book? picked;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: TextButton(
                    key: const Key('open_codes_sheet'),
                    onPressed: () => showBookCodesSheet(
                      context,
                      books: allBooks,
                      onSelectBook: (book) => picked = book,
                    ),
                    child: const Text('Открыть'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('open_codes_sheet')));
        await tester.pumpAndSettle();
        fired.clear();
        platformHaptics.clear();

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('codes_filter_ot'))),
        );
        await tester.pump();
        expect(fired, <String>['selection']);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(fired, <String>['selection']);

        fired.clear();
        platformHaptics.clear();
        await tester.tap(find.byKey(const Key('book_code_row_1')));
        await tester.pumpAndSettle();
        expect(picked?.id, 1);
        expect(fired, <String>['tap']);
        expect(rawHaptics, isEmpty);
      },
    );
  });

  group('QuickInput', () {
    testWidgets(
      'keypad keys click on press and opening a verse taps exactly once',
      (tester) async {
        setPhoneViewport(tester);
        final opened = <ScriptureReference>[];
        await tester.pumpWidget(
          MaterialApp(
            home: QuickInputScreen(
              books: allBooks,
              maxVersesByChapter: const <({int bookId, int chapter}), int>{
                (bookId: 40, chapter: 28): 20,
              },
              onOpenReference: opened.add,
            ),
          ),
        );

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('code_key_М'))),
        );
        await tester.pump();
        expect(fired, <String>['selection']);
        await gesture.up();
        await tester.pump();
        expect(fired, <String>['selection']);

        for (final key in const <String>[
          'code_key_Ф',
          'num_key_2',
          'num_key_8',
          'num_key_1',
          'num_key_9',
        ]) {
          await tester.tap(find.byKey(Key(key)));
          await tester.pump();
        }
        expect(opened, isEmpty);

        fired.clear();
        platformHaptics.clear();
        rawHaptics.clear();
        await tester.tap(find.byKey(const Key('num_open_key')));
        await tester.pumpAndSettle();
        expect(opened, hasLength(1));
        expect(opened.single.book.id, 40);
        expect(opened.single.chapter, 28);
        expect(opened.single.verse, 19);
        expect(fired, <String>['tap'], reason: 'exactly one tap haptic');
        expect(rawHaptics, isEmpty);
      },
    );

    testWidgets('clipboard without a reference rejects', (tester) async {
      setPhoneViewport(tester);
      mockPlatform(clipboardText: 'Купить хлеб в 18:30');
      final opened = <ScriptureReference>[];
      await tester.pumpWidget(
        MaterialApp(
          home: QuickInputScreen(books: allBooks, onOpenReference: opened.add),
        ),
      );
      await tester.tap(find.byKey(const Key('paste_reference_button')));
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      expect(fired, contains('reject'));
      expect(fired, isNot(contains('tap')));
    });

    testWidgets('clipboard with a reference taps once', (tester) async {
      setPhoneViewport(tester);
      mockPlatform(
        clipboardText: 'Посмотри 1 Коринфянам 13:4-7, очень к месту',
      );
      final opened = <ScriptureReference>[];
      await tester.pumpWidget(
        MaterialApp(
          home: QuickInputScreen(books: allBooks, onOpenReference: opened.add),
        ),
      );
      await tester.tap(find.byKey(const Key('paste_reference_button')));
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      expect(opened.single.book.id, 46);
      expect(opened.single.chapter, 13);
      expect(opened.single.verse, 4);
      expect(opened.single.endVerse, 7);
      expect(fired.where((e) => e == 'tap'), hasLength(1));
      expect(rawHaptics, isEmpty);
    });
  });

  group('reader', () {
    testWidgets(
      'long press, bookmark toggle and verse tap fire their own haptics',
      (tester) async {
        setPhoneViewport(tester);
        final matthew = allBooks.firstWhere((b) => b.id == 40);
        await tester.pumpWidget(
          MaterialApp(
            home: BibleReaderPage(
              repository: repository,
              book: matthew,
              initialChapter: 6,
              highlightedVerse: 33,
            ),
          ),
        );
        await flushFfiAndSettle(tester);
        expect(find.byKey(const Key('verse_tile_33')), findsOneWidget);

        fired.clear();
        platformHaptics.clear();
        rawHaptics.clear();
        await tester.longPress(find.byKey(const Key('verse_tile_33')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('verse_menu_bookmark')), findsOneWidget);
        expect(fired, <String>['longPress']);
        expect(rawHaptics, isEmpty);

        fired.clear();
        platformHaptics.clear();
        await tester.tap(find.byKey(const Key('verse_menu_bookmark')));
        await flushFfiAndSettle(tester);
        expect(fired.where((e) => e == 'tap'), hasLength(1));
        expect(fired, isNot(contains('reject')));

        fired.clear();
        platformHaptics.clear();
        rawHaptics.clear();
        await tester.tap(find.byKey(const Key('verse_tile_33')));
        await tester.pumpAndSettle();
        expect(fired, <String>['selection']);
        expect(rawHaptics, isEmpty);
      },
    );
  });

  group('records', () {
    testWidgets('manual save fires confirm once', (tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BibleRecordEditor(
              books: allBooks,
              onSave: (draft, id) async => BibleRecord(
                id: id ?? 1,
                title: draft.title,
                text: draft.text,
                folder: draft.folder,
                tags: draft.tags,
                updatedAt: 1000,
              ),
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
      await tester.pumpAndSettle();
      expect(fired.where((e) => e == 'confirm'), hasLength(1));
      expect(fired, isNot(contains('reject')));
      expect(find.text('Запись сохранена'), findsOneWidget);
    });

    testWidgets('failed save fires reject and closing is safe', (tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BibleRecordEditor(
              books: allBooks,
              onSave: (draft, id) async => throw StateError('disk full'),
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
      await tester.pumpAndSettle();
      expect(fired, contains('reject'));
      expect(fired, isNot(contains('confirm')));
      final field = tester.widget<TextField>(
        find.byKey(const Key('bible_record_input')),
      );
      expect(field.controller!.text, 'Заметка');
    });

    testWidgets('unresolved reference fires reject', (tester) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BibleRecordEditor(
              books: allBooks,
              loadPassageText: (_) async => null,
              onSave: (draft, id) async => BibleRecord(
                id: id ?? 1,
                title: draft.title,
                text: draft.text,
                folder: draft.folder,
                tags: draft.tags,
                updatedAt: 1000,
              ),
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const Key('bible_record_input')),
        'MF 6 33',
      );
      await tester.pump();
      // Expansion triggers when the trailing space is typed.
      await tester.enterText(
        find.byKey(const Key('bible_record_input')),
        'MF 6 33 ',
      );
      await tester.pumpAndSettle();
      expect(fired, contains('reject'));
      expect(fired, isNot(contains('confirm')));
      // Flush the debounced autosave so no timer outlives the test.
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
    });

    testWidgets('adding verses to an existing record fires confirm', (
      tester,
    ) async {
      setPhoneViewport(tester);
      await tester.runAsync(
        () => repository.addBibleRecord(
          text: 'Существующая запись',
          title: 'Утро',
          createdAt: 1000,
          updatedAt: 1000,
        ),
      );
      String? sheetResult;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  key: const Key('open_add_verses_sheet'),
                  onPressed: () async {
                    sheetResult = await showAddVersesToRecordSheet(
                      context,
                      repository: repository,
                      books: allBooks,
                      versesText: 'Мф 6:33 «Синтетический стих 33.»',
                    );
                  },
                  child: const Text('В запись'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_add_verses_sheet')));
      await flushFfiAndSettle(tester);
      expect(find.byKey(const Key('add_to_record_pick_1')), findsOneWidget);

      fired.clear();
      platformHaptics.clear();
      await tester.tap(find.byKey(const Key('add_to_record_pick_1')));
      await flushFfiAndSettle(tester);
      expect(sheetResult, 'Стихи добавлены в запись');
      expect(fired.where((e) => e == 'confirm'), hasLength(1));
      expect(fired, isNot(contains('reject')));
    });
  });

  group('EPUB import haptics', () {
    test('successful import fires confirm', () async {
      final importDb = await BibleDatabase.openInMemory(
        factory: databaseFactoryFfi,
      );
      addTearDown(importDb.close);
      final notifier = EpubImportNotifier(importer: EpubImporter(importDb));
      addTearDown(notifier.dispose);

      final report = await notifier.pickAndImport(
        picker: () async => const PickedEpubFile(
          name: 'synthetic_mini_bible.epub',
          path: 'test/fixtures/synthetic_mini_bible.epub',
        ),
      );

      expect(report, isNotNull);
      expect(fired, <String>['confirm']);
      expect(platformHaptics, <String>['HapticFeedbackType.mediumImpact']);
    });

    test('invalid EPUB fires reject', () async {
      final importDb = await BibleDatabase.openInMemory(
        factory: databaseFactoryFfi,
      );
      addTearDown(importDb.close);
      final notifier = EpubImportNotifier(importer: EpubImporter(importDb));
      addTearDown(notifier.dispose);

      final report = await notifier.pickAndImport(
        picker: () async => PickedEpubFile(
          name: 'broken.epub',
          bytes: Uint8List.fromList(<int>[1, 2, 3]),
        ),
      );

      expect(report, isNull);
      expect(fired, <String>['reject']);
      expect(platformHaptics, <String>['HapticFeedbackType.heavyImpact']);
    });

    test('canceled picker is silent', () async {
      final notifier = EpubImportNotifier(importer: EpubImporter(db));
      addTearDown(notifier.dispose);

      final report = await notifier.pickAndImport(picker: () async => null);

      expect(report, isNull);
      expect(fired, isEmpty);
      expect(platformHaptics, isEmpty);
    });

    test('batch of unrecognized files is silent', () async {
      final notifier = EpubImportNotifier(importer: EpubImporter(db));
      addTearDown(notifier.dispose);

      final results = await notifier.pickAndImportBatch(
        alreadyImported: const <BibleTranslation>{},
        picker: () async => <PickedEpubFile>[
          PickedEpubFile(
            name: 'junk.epub',
            bytes: Uint8List.fromList(<int>[1, 2, 3]),
          ),
        ],
      );

      expect(results, hasLength(1));
      expect(results.single.status, EpubBatchItemStatus.unrecognized);
      expect(fired, isEmpty);
    });
  });
}
