import 'dart:io';

import 'package:bib_go/domain/book_sections.dart';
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
    sqfliteFfiInit();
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

  test(
    'AppSettingsNotifier owns grid/number modes and persists them',
    () async {
      final db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      addTearDown(db.close);
      final notifier = AppSettingsNotifier(BibleRepository(db));
      addTearDown(notifier.dispose);

      await notifier.setBookNumberInput(true);
      expect(notifier.value.bookNumberInput, isTrue);
      expect(notifier.value.bookGridInput, isFalse);

      // Enabling the book list switches the number input off.
      await notifier.setBookGridInput(true);
      expect(notifier.value.bookGridInput, isTrue);
      expect(notifier.value.bookNumberInput, isFalse);

      await notifier.toggleBookGridInput();
      expect(notifier.value.bookGridInput, isFalse);
      await notifier.toggleBookGridInput();
      expect(notifier.value.bookGridInput, isTrue);

      // A fresh notifier loads the saved mode back from SQLite.
      final reloaded = AppSettingsNotifier(BibleRepository(db));
      addTearDown(reloaded.dispose);
      await reloaded.load();
      expect(reloaded.value.bookGridInput, isTrue);
      expect(reloaded.value.bookNumberInput, isFalse);
    },
  );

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
                  builder: (_) =>
                      Scaffold(body: Center(child: Text('verse ${ref.verse}'))),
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
    // Seven columns fit at 412 dp: the first section (books 1–5) is one row
    // of its own block, the whole history section (6–17) packs seven tiles
    // into the first row flush with the grid edge. No section text labels
    // take up tile space any more (H4).
    final first = tester.getRect(find.byKey(const Key('book_grid_tile_1')));
    final sixth = tester.getRect(find.byKey(const Key('book_grid_tile_6')));
    final twelfth = tester.getRect(find.byKey(const Key('book_grid_tile_12')));
    final thirteenth = tester.getRect(
      find.byKey(const Key('book_grid_tile_13')),
    );
    final grid = tester.getRect(find.byKey(const Key('book_grid_keypad')));
    final sectionBlock = tester.getRect(
      find.byKey(const Key('book_grid_section_pentateuch')),
    );
    for (var id = 1; id <= 5; id++) {
      final rect = tester.getRect(find.byKey(Key('book_grid_tile_$id')));
      expect(rect.top, first.top, reason: 'book $id shares the first row');
    }
    expect(sixth.top, greaterThan(first.bottom));
    for (var id = 6; id <= 12; id++) {
      final rect = tester.getRect(find.byKey(Key('book_grid_tile_$id')));
      expect(rect.top, sixth.top, reason: 'book $id shares the history row');
    }
    expect(twelfth.right, closeTo(grid.right, 1));
    expect(thirteenth.top, greaterThan(sixth.bottom));
    expect(sectionBlock.left, closeTo(grid.left, 1));
    for (final section in BookSection.values) {
      final block = find.byKey(Key('book_grid_section_${section.name}'));
      expect(block, findsOneWidget, reason: '${section.name} block');
    }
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
    expect(find.text('Еврейско-арамейские Писания'), findsOneWidget);
    expect(find.text('Христианские Греческие Писания'), findsOneWidget);
    await pump(BibleTranslation.synodal);
    await tester.pump();
    expect(find.text('Ветхий Завет'), findsOneWidget);
    expect(find.text('Новый Завет'), findsOneWidget);
    expect(find.text('Еврейско-арамейские Писания'), findsNothing);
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
  testWidgets(
    'input card toggle and settings switch share one persisted book-list mode',
    (tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final db = (await tester.runAsync(
        () => BibleDatabase.openInMemory(factory: databaseFactoryFfi),
      ))!;
      addTearDown(() => tester.runAsync(db.close));
      final notifier = AppSettingsNotifier(BibleRepository(db));
      addTearDown(notifier.dispose);

      // Same wiring as lib/main.dart: the input card toggle and the settings
      // sheet both write through the one AppSettingsNotifier.
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<AppSettings>(
            valueListenable: notifier,
            builder: (context, settings, _) => QuickInputScreen(
              books: allBooks,
              bookNumberInput: settings.bookNumberInput,
              bookGridInput: settings.bookGridInput,
              onToggleBookGrid: notifier.toggleBookGridInput,
              onOpenSettings: () => showReaderSettingsSheet(context, notifier),
            ),
          ),
        ),
      );

      final toggle = find.byKey(const Key('input_mode_toggle_button'));
      final grid = find.byKey(const Key('book_grid_keypad'));
      final numberPad = find.byKey(const Key('book_number_keypad'));
      bool gridSwitch() => tester
          .widget<SwitchListTile>(
            find.byKey(const Key('settings_book_grid_input_switch')),
          )
          .value;
      bool numberSwitch() => tester
          .widget<SwitchListTile>(
            find.byKey(const Key('settings_book_number_input_switch')),
          )
          .value;

      Future<void> openSettings() async {
        await tester.tap(find.byKey(const Key('app_more_menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('menu_item_settings')));
        await tester.pumpAndSettle();
      }

      Future<void> closeSettings() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      Future<void> tapSwitch(String key) async {
        final sw = find.byKey(Key(key));
        expect(sw, findsOneWidget);
        await tester.ensureVisible(sw);
        await tester.pumpAndSettle();
        await tester.tap(sw);
        await tester.pumpAndSettle();
      }

      expect(grid, findsNothing);
      expect(find.byTooltip('Список книг'), findsOneWidget);

      // Button → setting: the card toggle turns the book list on, and the
      // settings switch shows the very same value.
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(notifier.value.bookGridInput, isTrue);
      expect(grid, findsOneWidget);
      expect(find.byTooltip('Буквенная клавиатура'), findsOneWidget);
      await openSettings();
      expect(gridSwitch(), isTrue);
      // Switch → home: turning it off in Settings returns the letter
      // keyboard as soon as the sheet is closed.
      await tapSwitch('settings_book_grid_input_switch');
      expect(notifier.value.bookGridInput, isFalse);
      await closeSettings();
      expect(grid, findsNothing);
      expect(find.byTooltip('Список книг'), findsOneWidget);

      // The other direction: Settings turns the book list on, the card button
      // flips the same setting back off (no second source of truth).
      await openSettings();
      await tapSwitch('settings_book_grid_input_switch');
      expect(gridSwitch(), isTrue);
      await closeSettings();
      expect(grid, findsOneWidget);
      expect(notifier.value.bookGridInput, isTrue);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(notifier.value.bookGridInput, isFalse);
      expect(grid, findsNothing);

      // Back on; while a book is chosen the same slot holds «очистить».
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(grid, findsOneWidget);
      await tester.tap(find.byKey(const Key('book_grid_tile_1')));
      await tester.pump();
      expect(toggle, findsNothing);
      expect(find.byKey(const Key('clear_input_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('clear_input_button')));
      await tester.pump();
      expect(toggle, findsOneWidget);

      // «Ввод по номеру книги» and the book list exclude each other.
      await openSettings();
      expect(gridSwitch(), isTrue);
      expect(numberSwitch(), isFalse);
      await tapSwitch('settings_book_number_input_switch');
      expect(notifier.value.bookNumberInput, isTrue);
      expect(notifier.value.bookGridInput, isFalse);
      expect(gridSwitch(), isFalse);
      expect(numberSwitch(), isTrue);
      await closeSettings();
      expect(numberPad, findsOneWidget);
      expect(grid, findsNothing);
      // The card toggle leaves the number keypad for the book list.
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(notifier.value.bookGridInput, isTrue);
      expect(notifier.value.bookNumberInput, isFalse);
      expect(grid, findsOneWidget);
      expect(numberPad, findsNothing);
      await openSettings();
      expect(gridSwitch(), isTrue);
      expect(numberSwitch(), isFalse);
      await closeSettings();

      // Persistence: a fresh notifier reloaded from SQLite and a fresh home
      // screen see the mode that was set from the input card.
      await tester.pumpWidget(const SizedBox.shrink());
      final reloaded = AppSettingsNotifier(BibleRepository(db));
      addTearDown(reloaded.dispose);
      await tester.runAsync(reloaded.load);
      expect(reloaded.value.bookGridInput, isTrue);
      expect(reloaded.value.bookNumberInput, isFalse);
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<AppSettings>(
            valueListenable: reloaded,
            builder: (context, settings, _) => QuickInputScreen(
              books: allBooks,
              bookNumberInput: settings.bookNumberInput,
              bookGridInput: settings.bookGridInput,
              onToggleBookGrid: reloaded.toggleBookGridInput,
            ),
          ),
        ),
      );
      expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);
    },
  );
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
  testWidgets('frequent books panel is collapsed until tapped', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    var expanded = false;
    late StateSetter setHarnessState;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            setHarnessState = setState;
            return QuickInputScreen(
              books: allBooks,
              bookGridInput: true,
              // More than fits in one row: the rest is dropped, not wrapped.
              frequentBookIds: const <int>[19, 43, 45, 40, 1, 23, 66, 58, 20],
              frequentBooksExpanded: expanded,
              onToggleFrequentBooks: () =>
                  setHarnessState(() => expanded = !expanded),
            );
          },
        ),
      ),
    );
    // Closed by default (H4): only the header with its chevron is shown.
    expect(find.byKey(const Key('book_grid_heading_frequent')), findsOneWidget);
    final toggle = find.byKey(const Key('book_grid_frequent_toggle'));
    expect(toggle, findsOneWidget);
    expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
    expect(find.byKey(const Key('book_grid_frequent_19')), findsNothing);
    expect(find.byKey(const Key('book_grid_frequent_40')), findsNothing);

    // The first tap opens the panel: one row above the canon.
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final first = find.byKey(const Key('book_grid_frequent_19'));
    expect(first, findsOneWidget);
    final frequentTiles = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          RegExp(r'^book_grid_frequent_\d+$')
              .hasMatch((w.key! as ValueKey<String>).value),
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

    // A second tap closes it again.
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('book_grid_frequent_19')), findsNothing);
    expect(find.byKey(const Key('book_grid_heading_frequent')), findsOneWidget);

    // Opened again, the tiles select a book as usual.
    await tester.tap(toggle);
    await tester.pumpAndSettle();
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
