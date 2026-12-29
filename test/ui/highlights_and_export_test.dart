import 'dart:convert';

import 'package:bib_go/data/android_launcher_bridge.dart';
import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/models/verse_highlight.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/typography.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

bool _hasTabularFigures(TextStyle? style) =>
    style?.fontFeatures?.any((feature) => feature.feature == 'tnum') ?? false;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const launcherChannel = MethodChannel(AndroidLauncherBridge.channelName);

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
          text: 'Первый второй третий четвёртый стих.',
        ).toMap(),
      );
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(launcherChannel, null);
    await db.close();
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  // Several short real-time waits: a single fixed 50 ms wait was flaky when
  // the machine is loaded and FFI SQLite writes take longer.
  Future<void> flushFfiAndSettle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> pumpUntilFound(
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

  testWidgets(
    'BibleReaderPage creates, renders, and deletes in-verse highlights',
    (WidgetTester tester) async {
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

      // Long-press verse 33 -> choose Выделить текст
      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('verse_menu_highlight')), findsOneWidget);

      await tester.tap(find.byKey(const Key('verse_menu_highlight')));
      await tester.pumpAndSettle();

      // Select words 0..1 ("Первый второй"), pick green, apply
      await tester.tap(find.byKey(const Key('highlight_word_0')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('highlight_word_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('highlight_color_green')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('highlight_apply_button')));
      await flushFfiAndSettle(tester);

      final saved = await tester.runAsync(
        () => repository.getChapterHighlights(40, 6),
      );
      expect(saved, hasLength(1));
      final highlight = saved!.single;
      expect(highlight.color, HighlightColor.green);
      expect(highlight.startOffset, 0);
      expect(highlight.endOffset, 13);

      // Dismiss sheet and verify ReaderScreen renders the highlighted TextSpan
      Navigator.of(
        tester.element(find.byKey(const Key('highlight_apply_button'))),
      ).pop();
      await tester.pumpAndSettle();

      final richText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('verse_tile_33')),
          matching: find.byWidgetPredicate(
            (w) => w is Text && w.textSpan != null,
          ),
        ),
      );
      final rootSpan = richText.textSpan! as TextSpan;
      final highlightedSpan = rootSpan.children!
          .whereType<TextSpan>()
          .firstWhere((s) => s.text == 'Первый второй');
      expect(highlightedSpan.style?.backgroundColor, isNotNull);

      // Delete highlight via sheet
      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('verse_menu_highlight')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(Key('highlight_delete_${highlight.id}')));
      await flushFfiAndSettle(tester);

      final remaining = await tester.runAsync(
        () => repository.getChapterHighlights(40, 6),
      );
      expect(remaining, isEmpty);
    },
  );

  testWidgets('BookmarksScreen shows Notes and Highlights tabs cleanly', (
    WidgetTester tester,
  ) async {
    setPhoneViewport(tester);

    late VerseHighlight seededHighlight;
    await tester.runAsync(() async {
      await repository.addBookmark(
        bookId: 40,
        chapter: 6,
        verse: 33,
        note: 'Личная заметка к стиху 33',
        createdAt: 1000,
      );
      seededHighlight = await repository.addVerseHighlight(
        bookId: 40,
        chapter: 6,
        verse: 33,
        startOffset: 0,
        endOffset: 6,
        color: HighlightColor.yellow,
        createdAt: 2000,
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: BookmarksScreen(repository: repository, books: allBooks),
      ),
    );
    await pumpUntilFound(
      tester,
      find.byKey(const Key('bookmark_tile_40_6_33')),
    );
    await tester.pumpAndSettle();

    final bookmarkTitle = find.descendant(
      of: find.byKey(const Key('bookmark_tile_40_6_33')),
      matching: find.textContaining(':'),
    );
    expect(bookmarkTitle, findsOneWidget);
    expect(
      _hasTabularFigures(tester.widget<Text>(bookmarkTitle).style),
      isTrue,
    );

    // Switch to Заметки tab
    await tester.tap(find.byKey(const Key('tab_notes')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('note_tile_40_6_33')), findsOneWidget);
    expect(find.text('Личная заметка к стиху 33'), findsOneWidget);
    final noteTitle = find.descendant(
      of: find.byKey(const Key('note_tile_40_6_33')),
      matching: find.textContaining(' · '),
    );
    expect(noteTitle, findsOneWidget);
    expect(_hasTabularFigures(tester.widget<Text>(noteTitle).style), isTrue);

    // Switch to Выделения tab
    await tester.ensureVisible(find.byKey(const Key('tab_highlights')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab_highlights')));
    await tester.pumpAndSettle();
    final highlightTile = find.byKey(
      Key('highlight_list_tile_${seededHighlight.id}'),
    );
    expect(highlightTile, findsOneWidget);
    final highlightTitle = find.descendant(
      of: highlightTile,
      matching: find.textContaining('Жёлтый'),
    );
    expect(highlightTitle, findsOneWidget);
    expect(
      _hasTabularFigures(tester.widget<Text>(highlightTitle).style),
      isTrue,
    );
    // The quoted snippet is read from SQLite after the tile appears.
    await pumpUntilFound(tester, find.text('«Первый»'));
    expect(find.text('«Первый»'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('«Первый»')).style?.fontFamily,
      AppTypography.serifFamily,
    );

    // Delete highlight from tab
    await tester.tap(
      find.byKey(Key('highlight_list_delete_${seededHighlight.id}')),
    );
    await flushFfiAndSettle(tester);
    expect(find.byKey(const Key('highlights_empty_text')), findsOneWidget);
    expect(
      await tester.runAsync(() => repository.listAllHighlights()),
      isEmpty,
    );
  });

  testWidgets(
    'Export sheet copies Markdown & JSON and invokes Android share/save channels',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      await tester.runAsync(() async {
        await repository.addBookmark(
          bookId: 40,
          chapter: 6,
          verse: 33,
          note: 'Заметка для экспорта',
          createdAt: 1000,
        );
        await repository.addVerseHighlight(
          bookId: 40,
          chapter: 6,
          verse: 33,
          startOffset: 7,
          endOffset: 13,
          color: HighlightColor.blue,
          createdAt: 2000,
        );
      });

      final channelCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(launcherChannel, (call) async {
            channelCalls.add(call);
            if (call.method == 'shareText' ||
                call.method == 'saveTextDocument') {
              return true;
            }
            return null;
          });

      String? copiedText;
      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(
            repository: repository,
            books: allBooks,
            copyToClipboard: (text) async => copiedText = text,
          ),
        ),
      );
      await pumpUntilFound(
        tester,
        find.byKey(const Key('bookmark_tile_40_6_33')),
      );
      await tester.pumpAndSettle();

      // 1) Copy Markdown
      await tester.tap(find.byKey(const Key('export_study_data_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_copy_button')));
      await flushFfiAndSettle(tester);

      expect(copiedText, contains('# Личные заметки и выделения'));
      expect(copiedText, contains('Мф 6:33'));
      expect(copiedText, contains('Заметка для экспорта'));
      expect(copiedText, contains('«второй»'));
      expect(find.text('Экспорт скопирован в буфер'), findsOneWidget);

      // 2) Copy JSON
      await tester.tap(find.byKey(const Key('export_study_data_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_format_json')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_copy_button')));
      await flushFfiAndSettle(tester);

      final parsedJson = jsonDecode(copiedText!) as Map<String, Object?>;
      expect(parsedJson['version'], 1);
      expect(parsedJson['notes']! as List<Object?>, hasLength(1));
      expect(parsedJson['highlights']! as List<Object?>, hasLength(1));

      // 3) Android shareText
      await tester.tap(find.byKey(const Key('export_study_data_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_share_button')));
      await flushFfiAndSettle(tester);

      expect(channelCalls.where((c) => c.method == 'shareText'), hasLength(1));

      // 4) Android saveTextDocument
      await tester.tap(find.byKey(const Key('export_study_data_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_save_file_button')));
      await flushFfiAndSettle(tester);

      final saveCalls = channelCalls
          .where((c) => c.method == 'saveTextDocument')
          .toList();
      expect(saveCalls, hasLength(1));
      final saveArgs = saveCalls.single.arguments! as Map<Object?, Object?>;
      expect(saveArgs['mimeType'], 'text/markdown');
      expect((saveArgs['fileName']! as String).endsWith('.md'), isTrue);
      expect(find.text('Файл сохранён'), findsOneWidget);
    },
  );
  testWidgets(
    'Restore from a JSON export brings back notes, bookmarks and highlights',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      await tester.runAsync(() async {
        await repository.addBookmark(
          bookId: 40,
          chapter: 6,
          verse: 33,
          note: 'Заметка для восстановления',
          createdAt: 1000,
        );
        await repository.addBookmark(
          bookId: 40,
          chapter: 6,
          verse: 34,
          createdAt: 1500,
        );
        await repository.addVerseHighlight(
          bookId: 40,
          chapter: 6,
          verse: 33,
          startOffset: 7,
          endOffset: 13,
          color: HighlightColor.blue,
          createdAt: 2000,
        );
      });

      String? copiedText;
      String? fileText;
      Future<void> pumpScreen(Key key) async {
        await tester.pumpWidget(
          MaterialApp(
            home: BookmarksScreen(
              key: key,
              repository: repository,
              books: allBooks,
              copyToClipboard: (text) async => copiedText = text,
              pickBackupText: () async => fileText,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> restore() async {
        await tester.tap(find.byKey(const Key('export_study_data_button')));
        await tester.pumpAndSettle();
        final button = find.byKey(const Key('restore_study_button'));
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await flushFfiAndSettle(tester);
      }

      // 1) Make the backup the way a user does: export as JSON.
      await pumpScreen(const Key('before'));
      await pumpUntilFound(
        tester,
        find.byKey(const Key('bookmark_tile_40_6_33')),
      );
      await tester.tap(find.byKey(const Key('export_study_data_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_format_json')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('export_copy_button')));
      await flushFfiAndSettle(tester);
      fileText = copiedText;
      expect(
        (jsonDecode(fileText!) as Map<String, Object?>)['translation'],
        'nwt',
      );

      // 2) Lose everything, as after reinstalling the app.
      await tester.runAsync(() async {
        await repository.removeBookmark(bookId: 40, chapter: 6, verse: 33);
        await repository.removeBookmark(bookId: 40, chapter: 6, verse: 34);
        await repository.clearVerseHighlights(
          bookId: 40,
          chapter: 6,
          verse: 33,
        );
      });
      await pumpScreen(const Key('after'));
      await flushFfiAndSettle(tester);
      expect(find.byKey(const Key('bookmark_tile_40_6_33')), findsNothing);

      // 3) Restore from the file.
      await restore();
      expect(
        find.text('Восстановлено: закладок и заметок 2, выделений 1'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('bookmark_tile_40_6_33')), findsOneWidget);
      final bookmarks = (await tester.runAsync(repository.listBookmarks))!;
      expect(bookmarks, hasLength(2));
      final withNote = bookmarks.firstWhere((b) => b.verse == 33);
      expect(withNote.note, 'Заметка для восстановления');
      expect(withNote.createdAt, 1000);
      final highlights = (await tester.runAsync(
        () => repository.listAllHighlights(),
      ))!;
      expect(highlights.single.startOffset, 7);
      expect(highlights.single.color, HighlightColor.blue);

      // 4) Restoring the same file again changes nothing.
      await restore();
      expect(find.text('Всё из файла уже есть: 3'), findsOneWidget);
      expect(
        (await tester.runAsync(() => repository.listAllHighlights()))!,
        hasLength(1),
      );

      // 5) A wrong file is refused with a message.
      fileText = 'это не экспорт';
      await restore();
      expect(find.text('Это не файл экспорта в формате JSON'), findsOneWidget);
      expect((await tester.runAsync(repository.listBookmarks))!, hasLength(2));
    },
  );
}
