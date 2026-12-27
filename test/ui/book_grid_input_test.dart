import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/settings_sheet.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<Book> allBooks;
  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  test('bookGridInput persists and defaults to off', () {
    expect(const AppSettings().bookGridInput, isFalse);
    final s = const AppSettings().copyWith(bookGridInput: true);
    expect(
      AppSettings.fromKeyValueMap(s.toKeyValueMap()).bookGridInput,
      isTrue,
    );
  });

  testWidgets('grid shows all 66 books; tap book then chapter:verse opens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    ScriptureReference? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(
          books: allBooks,
          bookGridInput: true,
          onOpenReference: (ref) => opened = ref,
        ),
      ),
    );
    expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);
    expect(find.byKey(const Key('book_grid_tile_1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('book_grid_tile_1')));
    await tester.pump();
    expect(find.byKey(const Key('chapter_grid_keypad')), findsOneWidget);
    await tester.tap(find.byKey(const Key('chapter_grid_tile_3')));
    await tester.pump();
    expect(find.byKey(const Key('num_open_key')), findsOneWidget);
    for (final k in ['num_key_5']) {
      final f = find.byKey(Key(k));
      if (f.evaluate().isEmpty) fail('missing $k');
      await tester.tap(f);
      await tester.pump();
    }
    await tester.tap(find.byKey(const Key('num_open_key')));
    await tester.pumpAndSettle();
    expect(opened?.book.id, 1);
    expect(opened?.chapter, 3);
    expect(opened?.verse, 5);
  });

  testWidgets('verse grid: opening a verse resets the input for the next', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final opened = <ScriptureReference>[];
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(
          books: allBooks,
          bookGridInput: true,
          maxVersesByChapter: const <({int bookId, int chapter}), int>{
            (bookId: 1, chapter: 3): 24,
          },
          onOpenReference: opened.add,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('book_grid_tile_1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('chapter_grid_tile_3')));
    await tester.pump();
    expect(find.byKey(const Key('verse_grid_keypad')), findsOneWidget);
    expect(find.byKey(const Key('verse_grid_tile_24')), findsOneWidget);
    expect(find.byKey(const Key('verse_grid_tile_25')), findsNothing);

    await tester.tap(find.byKey(const Key('verse_grid_tile_5')));
    await tester.pump();
    expect(opened.single.book.id, 1);
    expect(opened.single.chapter, 3);
    expect(opened.single.verse, 5);
    // Returning from the reader lands on an empty book list.
    expect(find.byKey(const Key('verse_grid_keypad')), findsNothing);
    expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
      'Книга',
    );

    Future<void> reachVerseGrid() async {
      await tester.tap(find.byKey(const Key('book_grid_tile_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('chapter_grid_tile_3')));
      await tester.pump();
    }

    await reachVerseGrid();
    await tester.tap(find.byKey(const Key('verse_grid_whole_chapter')));
    await tester.pump();
    expect(opened.last.chapter, 3);
    expect(opened.last.verse, isNull);
    expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
      'Книга',
    );

    // Digits are still available for ranges.
    await reachVerseGrid();
    await tester.tap(find.byKey(const Key('verse_grid_digits')));
    await tester.pump();
    expect(find.byKey(const Key('num_open_key')), findsOneWidget);
  });

  testWidgets('system back from the reader shows an empty verse input', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => QuickInputScreen(
            books: allBooks,
            bookGridInput: true,
            maxVersesByChapter: const <({int bookId, int chapter}), int>{
              (bookId: 1, chapter: 3): 24,
            },
            onOpenReference: (ref) {
              Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => Scaffold(
                    body: Center(child: Text('verse ${ref.verse}')),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('book_grid_tile_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chapter_grid_tile_3')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('verse_grid_tile_5')));
    await tester.pumpAndSettle();
    expect(find.text('verse 5'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('verse 5'), findsNothing);
    expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);
    expect(find.byKey(const Key('verse_grid_keypad')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
      'Книга',
    );
  });

  testWidgets('verse grid back arrow returns to the chapter grid', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(
          books: allBooks,
          bookGridInput: true,
          maxVersesByChapter: const <({int bookId, int chapter}), int>{
            (bookId: 1, chapter: 3): 24,
          },
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('book_grid_tile_1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('chapter_grid_tile_3')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('verse_grid_back')));
    await tester.pump();
    expect(find.byKey(const Key('chapter_grid_keypad')), findsOneWidget);
    await tester.tap(find.byKey(const Key('chapter_grid_back')));
    await tester.pump();
    expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);
  });

  testWidgets('long press on a chapter tile opens the whole chapter', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    ScriptureReference? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(
          books: allBooks,
          bookGridInput: true,
          maxVersesByChapter: const <({int bookId, int chapter}), int>{
            (bookId: 19, chapter: 23): 6,
          },
          onOpenReference: (ref) => opened = ref,
        ),
      ),
    );
    await tester.ensureVisible(find.byKey(const Key('book_grid_tile_19')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('book_grid_tile_19')));
    await tester.pump();
    await tester.longPress(find.byKey(const Key('chapter_grid_tile_23')));
    await tester.pump();
    expect(opened?.book.id, 19);
    expect(opened?.chapter, 23);
    expect(opened?.verse, isNull);
  });

  testWidgets('recently opened books and chapters get a dot', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(
          books: allBooks,
          bookGridInput: true,
          recentPassages: const <RecentPassage>[
            RecentPassage(bookId: 1, chapter: 3, verse: 15, openedAt: 1),
          ],
        ),
      ),
    );
    expect(find.byKey(const Key('book_grid_mark_1')), findsOneWidget);
    expect(find.byKey(const Key('book_grid_mark_2')), findsNothing);
    await tester.tap(find.byKey(const Key('book_grid_tile_1')));
    await tester.pump();
    expect(find.byKey(const Key('chapter_grid_mark_3')), findsOneWidget);
    expect(find.byKey(const Key('chapter_grid_mark_4')), findsNothing);
  });

  testWidgets('all 66 books fit on a 412x915 screen without scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(
          books: allBooks,
          bookGridInput: true,
          recentPassages: const <RecentPassage>[
            RecentPassage(bookId: 1, chapter: 3, verse: 15, openedAt: 1),
          ],
        ),
      ),
    );
    for (final id in const <int>[1, 39, 40, 66]) {
      final rect = tester.getRect(find.byKey(Key('book_grid_tile_$id')));
      expect(rect.top, greaterThanOrEqualTo(0), reason: 'book $id');
      expect(rect.bottom, lessThanOrEqualTo(915), reason: 'book $id');
    }
    // Rows end flush: the last tile of a full row touches the right padding.
    final first = tester.getRect(find.byKey(const Key('book_grid_tile_1')));
    final sixth = tester.getRect(find.byKey(const Key('book_grid_tile_6')));
    expect(sixth.top, first.top);
    expect(412 - sixth.right, closeTo(first.left, 6));
  });

  testWidgets('part headings follow the translation', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    Future<void> pump(BibleTranslation translation) => tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(
          key: ValueKey<String>(translation.id),
          books: allBooks,
          bookGridInput: true,
          activeTranslation: translation,
        ),
      ),
    );
    await pump(BibleTranslation.nwt);
    expect(find.text('ЕВРЕЙСКО-АРАМЕЙСКИЕ ПИСАНИЯ'), findsOneWidget);
    expect(find.text('ХРИСТИАНСКИЕ ГРЕЧЕСКИЕ ПИСАНИЯ'), findsOneWidget);
    await pump(BibleTranslation.synodal);
    await tester.pump();
    expect(find.text('ВЕТХИЙ ЗАВЕТ'), findsOneWidget);
    expect(find.text('НОВЫЙ ЗАВЕТ'), findsOneWidget);
    expect(find.text('ЕВРЕЙСКО-АРАМЕЙСКИЕ ПИСАНИЯ'), findsNothing);
  });
  testWidgets(
    'settings switch turns the book list on and off; book, chapter, verse open',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final db = (await tester.runAsync(
        () => BibleDatabase.openInMemory(factory: databaseFactoryFfi),
      ))!;
      addTearDown(() => tester.runAsync(db.close));
      final notifier = AppSettingsNotifier(BibleRepository(db));
      final opened = <ScriptureReference>[];

      // Same wiring as lib/main.dart: the screen reads the mode from settings.
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<AppSettings>(
            valueListenable: notifier,
            builder: (context, settings, _) => QuickInputScreen(
              books: allBooks,
              bookNumberInput: settings.bookNumberInput,
              bookGridInput: settings.bookGridInput,
              maxVersesByChapter: const <({int bookId, int chapter}), int>{
                (bookId: 1, chapter: 3): 24,
              },
              onOpenReference: opened.add,
              onOpenSettings: () => showReaderSettingsSheet(context, notifier),
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('book_grid_keypad')), findsNothing);

      Future<void> toggle(String key) async {
        await tester.tap(find.byKey(const Key('app_more_menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('menu_item_settings')));
        await tester.pumpAndSettle();
        final sw = find.byKey(Key(key));
        expect(sw, findsOneWidget);
        await tester.ensureVisible(sw);
        await tester.pumpAndSettle();
        await tester.tap(sw);
        await tester.pumpAndSettle();
        // Close the sheet the way a user does: system back.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      await toggle('settings_book_grid_input_switch');
      expect(notifier.value.bookGridInput, isTrue);
      expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);

      await tester.tap(find.byKey(const Key('book_grid_tile_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('chapter_grid_tile_3')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('verse_grid_tile_5')));
      await tester.pump();
      expect(opened.single.book.id, 1);
      expect(opened.single.chapter, 3);
      expect(opened.single.verse, 5);

      // The two advanced input modes exclude each other.
      await toggle('settings_book_number_input_switch');
      expect(notifier.value.bookNumberInput, isTrue);
      expect(notifier.value.bookGridInput, isFalse);
      await toggle('settings_book_grid_input_switch');
      expect(notifier.value.bookGridInput, isTrue);
      expect(notifier.value.bookNumberInput, isFalse);

      await toggle('settings_book_grid_input_switch');
      expect(notifier.value.bookGridInput, isFalse);
      expect(find.byKey(const Key('book_grid_keypad')), findsNothing);
    },
  );

  testWidgets('system back walks verse, chapter, book steps', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(
          books: allBooks,
          bookGridInput: true,
          maxVersesByChapter: const <({int bookId, int chapter}), int>{
            (bookId: 1, chapter: 3): 24,
          },
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('book_grid_tile_1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('chapter_grid_tile_3')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('verse_grid_digits')));
    await tester.pump();
    expect(find.byKey(const Key('num_open_key')), findsOneWidget);

    Future<void> back() async {
      await tester.binding.handlePopRoute();
      await tester.pump();
    }

    await back();
    expect(find.byKey(const Key('verse_grid_keypad')), findsOneWidget);
    await back();
    expect(find.byKey(const Key('chapter_grid_keypad')), findsOneWidget);
    await back();
    expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);
  });
  testWidgets('toggle button on the input card switches letters and list', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final grid = ValueNotifier<bool>(false);
    addTearDown(grid.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<bool>(
          valueListenable: grid,
          builder: (context, on, _) => QuickInputScreen(
            books: allBooks,
            bookGridInput: on,
            onToggleBookGrid: () => grid.value = !grid.value,
          ),
        ),
      ),
    );
    final toggle = find.byKey(const Key('input_mode_toggle_button'));
    expect(find.byKey(const Key('book_grid_keypad')), findsNothing);
    expect(find.byTooltip('Список книг'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pump();
    expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);
    expect(find.byTooltip('Буквенная клавиатура'), findsOneWidget);

    // While a book is chosen the same place holds the «очистить» button.
    await tester.tap(find.byKey(const Key('book_grid_tile_1')));
    await tester.pump();
    expect(toggle, findsNothing);
    expect(find.byKey(const Key('clear_input_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('clear_input_button')));
    await tester.pump();

    await tester.tap(toggle);
    await tester.pump();
    expect(find.byKey(const Key('book_grid_keypad')), findsNothing);
  });
  testWidgets('verse tiles: hold the first verse, tap the last, range opens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final opened = <ScriptureReference>[];
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(
          books: allBooks,
          bookGridInput: true,
          maxVersesByChapter: const <({int bookId, int chapter}), int>{
            (bookId: 1, chapter: 3): 24,
          },
          onOpenReference: opened.add,
        ),
      ),
    );
    Future<void> reachVerseGrid() async {
      await tester.tap(find.byKey(const Key('book_grid_tile_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('chapter_grid_tile_3')));
      await tester.pump();
    }

    await reachVerseGrid();
    await tester.longPress(find.byKey(const Key('verse_grid_tile_8')));
    await tester.pump();
    expect(find.text('От стиха 8 — нажмите последний стих'), findsOneWidget);
    expect(opened, isEmpty);

    // The last verse may be before the first one.
    await tester.tap(find.byKey(const Key('verse_grid_tile_5')));
    await tester.pump();
    expect(opened.single.chapter, 3);
    expect(opened.single.verse, 5);
    expect(opened.single.endVerse, 8);
    // Opening the range resets the input for the next reference.
    expect(find.byKey(const Key('verse_grid_keypad')), findsNothing);
    expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);

    // System back first drops a half-picked range, then leaves the step.
    await reachVerseGrid();
    expect(
      find.text('Удерживайте стих, чтобы выбрать диапазон'),
      findsOneWidget,
    );
    await tester.longPress(find.byKey(const Key('verse_grid_tile_2')));
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const Key('verse_grid_keypad')), findsOneWidget);
    await tester.tap(find.byKey(const Key('verse_grid_tile_2')));
    await tester.pump();
    expect(opened.last.verse, 2);
    expect(opened.last.endVerse, isNull);
    expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);
  });
  testWidgets('frequent books get one row above the canon', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(
          books: allBooks,
          bookGridInput: true,
          // More than fits in one row: the rest is dropped, not wrapped.
          frequentBookIds: const <int>[19, 43, 45, 40, 1, 23, 66, 58, 20],
        ),
      ),
    );
    expect(find.byKey(const Key('book_grid_heading_frequent')), findsOneWidget);
    final first = find.byKey(const Key('book_grid_frequent_19'));
    expect(first, findsOneWidget);
    final frequentTiles = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('book_grid_frequent_'),
    );
    final rowTops = <double>{
      for (final e in frequentTiles.evaluate())
        tester.getTopLeft(find.byKey(e.widget.key!)).dy,
    };
    expect(rowTops, hasLength(1), reason: 'exactly one row');
    expect(frequentTiles.evaluate().length, lessThan(9));
    // The row sits above the first book of the canon.
    expect(
      tester.getTopLeft(first).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('book_grid_tile_1'))).dy),
    );

    await tester.tap(first);
    await tester.pump();
    expect(find.byKey(const Key('chapter_grid_keypad')), findsOneWidget);
  });

  testWidgets('no frequent row until some book was opened repeatedly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: QuickInputScreen(books: allBooks, bookGridInput: true)),
    );
    expect(find.byKey(const Key('book_grid_heading_frequent')), findsNothing);
  });
}
