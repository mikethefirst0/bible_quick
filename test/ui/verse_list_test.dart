import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/verse_list.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/verse_list_notifier.dart';
import 'package:bib_go/ui/verse_list_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late List<Book> allBooks;
  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  const john316 = VerseListItem(bookId: 43, chapter: 3, verse: 16);
  const rom5 = VerseListItem(bookId: 45, chapter: 5, verse: 8, span: 2);
  const ps23 = VerseListItem(bookId: 19, chapter: 23);

  VerseListTarget? resolve(VerseListItem item) => resolveVerseListItem(
    item,
    books: allBooks,
    translation: BibleTranslation.nwt,
  );

  Future<VerseListNotifier> openNotifier(WidgetTester tester) async {
    final db = (await tester.runAsync(
      () => BibleDatabase.openInMemory(factory: databaseFactoryFfi),
    ))!;
    addTearDown(() => tester.runAsync(db.close));
    return VerseListNotifier(BibleRepository(db));
  }

  testWidgets('the list is saved and read back in the same order', (
    tester,
  ) async {
    final notifier = await openNotifier(tester);
    await tester.runAsync(() async {
      expect(await notifier.add(john316), isTrue);
      expect(await notifier.add(john316), isFalse);
      await notifier.add(rom5);
      await notifier.add(ps23);
      await notifier.move(2, 0);
      await notifier.removeAt(1);
      final reloaded = VerseListNotifier(notifier.repository);
      await reloaded.load();
      expect(reloaded.value, <VerseListItem>[ps23, rom5]);
      await notifier.clear();
      await reloaded.load();
      expect(reloaded.value, isEmpty);
    });
  });

  testWidgets('list screen: play through with «Дальше», remove, add more', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(386, 835);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final notifier = await openNotifier(tester);
    await tester.runAsync(() async {
      await notifier.add(john316);
      await notifier.add(rom5);
      await notifier.add(ps23);
    });
    bool? popped;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              key: const Key('open'),
              onPressed: () async {
                popped = await Navigator.of(context).push<bool>(
                  MaterialPageRoute<bool>(
                    builder: (_) => VerseListScreen(
                      notifier: notifier,
                      resolve: resolve,
                      readerBuilder: (context, target, key) => Center(
                        key: key,
                        child: Text('reader ${verseListLabel(target)}'),
                      ),
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open')));
    await tester.pumpAndSettle();

    final john = resolve(john316)!;
    final rom = resolve(rom5)!;
    final ps = resolve(ps23)!;
    expect(find.text(verseListLabel(john, fullName: true)), findsOneWidget);
    expect(find.text(verseListLabel(rom, fullName: true)), findsOneWidget);

    await tester.tap(find.byKey(const Key('verse_list_start_button')));
    await tester.pumpAndSettle();
    expect(find.text('reader ${verseListLabel(john)}'), findsOneWidget);
    expect(find.text('1 из 3'), findsOneWidget);
    expect(find.text('Дальше: ${verseListLabel(rom)}'), findsOneWidget);
    // The bar is a thin strip at the bottom; the reader keeps the screen.
    final bar = tester.getRect(
      find
          .ancestor(
            of: find.byKey(const Key('verse_list_next_button')),
            matching: find.byType(SafeArea),
          )
          .first,
    );
    expect(bar.height, lessThan(80));
    expect(bar.bottom, 835);
    final reader = tester.getRect(find.text('reader ${verseListLabel(john)}'));
    expect(reader.bottom, lessThan(bar.top));

    await tester.tap(find.byKey(const Key('verse_list_next_button')));
    await tester.pumpAndSettle();
    expect(find.text('reader ${verseListLabel(rom)}'), findsOneWidget);
    expect(find.text('2 из 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('verse_list_prev_button')));
    await tester.pumpAndSettle();
    expect(find.text('1 из 3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('verse_list_next_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('verse_list_next_button')));
    await tester.pumpAndSettle();
    expect(find.text('reader ${verseListLabel(ps)}'), findsOneWidget);
    expect(find.text('Готово'), findsOneWidget);
    await tester.tap(find.byKey(const Key('verse_list_next_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('verse_list_items')), findsOneWidget);

    // Tapping an entry starts from it.
    await tester.tap(find.byKey(const Key('verse_list_item_1')));
    await tester.pumpAndSettle();
    expect(find.text('2 из 3'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('verse_list_remove_0')));
    await tester.pumpAndSettle();
    expect(notifier.value, <VerseListItem>[rom5, ps23]);
    // The save is queued behind this read, so it is finished afterwards.
    final stored = await tester.runAsync(
      () => notifier.repository.loadSettingValue(VerseListNotifier.storageKey),
    );
    expect(decodeVerseList(stored), <VerseListItem>[rom5, ps23]);

    await tester.tap(find.byKey(const Key('verse_list_add_button')));
    await tester.pumpAndSettle();
    expect(popped, isTrue);
  });

  testWidgets('empty list explains itself; clear asks first', (tester) async {
    final notifier = await openNotifier(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: VerseListScreen(
          notifier: notifier,
          resolve: resolve,
          readerBuilder: (context, target, key) => SizedBox(key: key),
        ),
      ),
    );
    expect(find.byKey(const Key('verse_list_empty')), findsOneWidget);
    expect(find.byKey(const Key('verse_list_start_button')), findsNothing);

    await tester.runAsync(() => notifier.add(john316));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('verse_list_clear_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(notifier.value, hasLength(1));
    await tester.tap(find.byKey(const Key('verse_list_clear_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('verse_list_clear_confirm')));
    await tester.pumpAndSettle();
    expect(notifier.value, isEmpty);
  });

  testWidgets('collecting: references go to the list, input starts over', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final collected = ValueNotifier<List<ScriptureReference>>(
      const <ScriptureReference>[],
    );
    addTearDown(collected.dispose);
    var opened = 0;
    var finished = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<List<ScriptureReference>>(
          valueListenable: collected,
          builder: (context, refs, _) => QuickInputScreen(
            books: allBooks,
            bookGridInput: true,
            collectingVerseList: true,
            verseListCount: refs.length,
            maxVersesByChapter: const <({int bookId, int chapter}), int>{
              (bookId: 1, chapter: 3): 24,
            },
            onOpenVerseList: () => opened++,
            onFinishCollecting: () => finished++,
            onOpenReference: (ref) =>
                collected.value = <ScriptureReference>[...refs, ref],
          ),
        ),
      ),
    );
    expect(find.text('В список стихов · 0'), findsOneWidget);

    await tester.tap(find.byKey(const Key('book_grid_tile_1')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('chapter_grid_tile_3')));
    await tester.pump();
    // Verse tiles stay, so several verses of a chapter are quick to add.
    await tester.tap(find.byKey(const Key('verse_grid_tile_5')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('verse_grid_tile_9')));
    await tester.pump();
    expect(find.text('В список стихов · 2'), findsOneWidget);
    expect(find.byKey(const Key('verse_grid_keypad')), findsOneWidget);

    // «Вся глава» adds the chapter and returns to the book list.
    await tester.tap(find.byKey(const Key('verse_grid_whole_chapter')));
    await tester.pump();
    expect(collected.value.last.verse, isNull);
    expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);

    await tester.tap(find.byKey(const Key('collect_done_button')));
    await tester.pump();
    expect(finished, 1);

    await tester.tap(find.byKey(const Key('app_more_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu_item_verse_list')));
    await tester.pumpAndSettle();
    expect(opened, 1);
  });
}
