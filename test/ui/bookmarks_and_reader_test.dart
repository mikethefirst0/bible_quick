import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
          verse: 32,
          text: 'Синтетический стих 32.',
        ).toMap(),
      );
      await txn.insert(
        BibleDatabase.versesTable,
        const Verse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Синтетический стих 33.',
        ).toMap(),
      );
      await txn.insert(
        BibleDatabase.versesTable,
        const Verse(
          bookId: 46,
          chapter: 13,
          verse: 4,
          text: 'Синтетический стих 4.',
        ).toMap(),
      );
    });
  });

  tearDown(() async {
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

  /// Lets background sqflite FFI isolate calls settle, then settles UI frames.
  Future<void> flushFfiAndSettle(WidgetTester tester) async {
    // Several short real-time waits: one fixed 50 ms wait is flaky under load.
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets(
    'BookmarksScreen sorts newest-first, opens reader on tap, and supports swipe Undo',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      await tester.runAsync(() async {
        await repository.addBookmark(
          bookId: 40,
          chapter: 6,
          verse: 33,
          createdAt: 1000,
        );
        await repository.addBookmark(
          bookId: 46,
          chapter: 13,
          verse: 4,
          createdAt: 2000,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(repository: repository, books: allBooks),
        ),
      );
      await flushFfiAndSettle(tester);

      final corTile = find.byKey(const Key('bookmark_tile_46_13_4'));
      final matTile = find.byKey(const Key('bookmark_tile_40_6_33'));
      expect(corTile, findsOneWidget);
      expect(matTile, findsOneWidget);
      expect(find.text('1 Кор 13:4'), findsOneWidget);
      expect(find.text('Мф 6:33'), findsOneWidget);

      // Newer bookmark (1 Кор 13:4) renders above older (Мф 6:33)
      expect(
        tester.getTopLeft(corTile).dy,
        lessThan(tester.getTopLeft(matTile).dy),
      );

      // Tap Мф 6:33 -> opens BibleReaderPage / ReaderScreen
      await tester.tap(matTile);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await flushFfiAndSettle(tester);

      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.text('Матфея 6'), findsOneWidget);
      expect(find.byKey(const Key('verse_tile_33')), findsOneWidget);
      expect(find.textContaining('Синтетический стих 33.'), findsOneWidget);

      // Pop back to BookmarksScreen
      await tester.pageBack();
      await flushFfiAndSettle(tester);

      // Swipe 1 Кор 13:4 to delete
      await tester.drag(
        find.byKey(const Key('bookmark_dismiss_46_13_4')),
        const Offset(-500, 0),
      );
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);

      expect(corTile, findsNothing);
      final afterDelete = await tester.runAsync(
        () => repository.isBookmarked(bookId: 46, chapter: 13, verse: 4),
      );
      expect(afterDelete, isFalse);
      expect(find.text('Закладка удалена'), findsOneWidget);
      expect(find.text('Отменить'), findsOneWidget);

      // Tap Undo -> restores deleted bookmark
      await tester.tap(find.text('Отменить'));
      await flushFfiAndSettle(tester);

      expect(corTile, findsOneWidget);
      final afterUndo = await tester.runAsync(
        () => repository.isBookmarked(bookId: 46, chapter: 13, verse: 4),
      );
      expect(afterUndo, isTrue);
    },
  );

  testWidgets(
    'BibleReaderPage long-press menu toggles bookmark and shows copy action',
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

      expect(find.byKey(const Key('verse_bookmarked_icon_33')), findsNothing);

      // Long-press verse 33 -> shows Закладка + Копировать
      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('verse_menu_bookmark')), findsOneWidget);
      expect(find.text('Закладка'), findsOneWidget);
      expect(find.byKey(const Key('verse_menu_copy')), findsOneWidget);
      expect(find.text('Копировать'), findsOneWidget);

      await tester.tap(find.byKey(const Key('verse_menu_bookmark')));
      await flushFfiAndSettle(tester);

      final afterAdd = await tester.runAsync(
        () => repository.isBookmarked(bookId: 40, chapter: 6, verse: 33),
      );
      expect(afterAdd, isTrue);
      expect(find.byKey(const Key('verse_bookmarked_icon_33')), findsOneWidget);

      // Long-press verse 33 again -> shows Удалить закладку
      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();

      expect(find.text('Удалить закладку'), findsOneWidget);
      await tester.tap(find.byKey(const Key('verse_menu_bookmark')));
      await flushFfiAndSettle(tester);

      final afterRemove = await tester.runAsync(
        () => repository.isBookmarked(bookId: 40, chapter: 6, verse: 33),
      );
      expect(afterRemove, isFalse);
      expect(find.byKey(const Key('verse_bookmarked_icon_33')), findsNothing);
    },
  );

  testWidgets(
    'QuickInputScreen bookmark icon adds bookmark for current input without opening reader',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      ScriptureReference? openedRef;
      ScriptureReference? bookmarkedRef;
      var openedBookmarksScreen = false;

      await tester.pumpWidget(
        MaterialApp(
          home: QuickInputScreen(
            books: allBooks,
            onOpenReference: (ref) => openedRef = ref,
            onOpenBookmarks: () => openedBookmarksScreen = true,
            onAddBookmark: (ref) async {
              bookmarkedRef = ref;
              await repository.addBookmark(
                bookId: ref.book.id,
                chapter: ref.chapter,
                verse: ref.verse ?? 1,
              );
            },
          ),
        ),
      );

      // D4: the overflow menu button is a >= 48x48dp target in the app bar.
      final menuButton = tester.getSize(find.byKey(const Key('app_more_menu')));
      expect(menuButton.width, greaterThanOrEqualTo(48.0));
      expect(menuButton.height, greaterThanOrEqualTo(48.0));

      // Before entering a chapter the "add bookmark" entry is absent from the
      // overflow menu (never a disabled item); bookmarks still opens.
      await tester.tap(find.byKey(const Key('app_more_menu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('menu_item_add_bookmark')), findsNothing);
      expect(find.byKey(const Key('menu_item_bookmarks')), findsOneWidget);
      await tester.tapAt(const Offset(20, 600));
      await tester.pumpAndSettle();

      // Enter М Ф 6 : 3 3
      await tester.tap(find.byKey(const Key('code_key_М')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('code_key_Ф')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_6')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_colon_key')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_3')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_3')));
      await tester.pump();

      // Now the menu offers adding a bookmark for the typed reference.
      await tester.tap(find.byKey(const Key('app_more_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu_item_add_bookmark')));
      await flushFfiAndSettle(tester);

      expect(openedRef, isNull);
      expect(bookmarkedRef?.book.id, 40);
      expect(bookmarkedRef?.chapter, 6);
      expect(bookmarkedRef?.verse, 33);
      final saved = await tester.runAsync(
        () => repository.isBookmarked(bookId: 40, chapter: 6, verse: 33),
      );
      expect(saved, isTrue);
      expect(find.text('Закладка добавлена: Мф 6:33'), findsOneWidget);

      await tester.tap(find.byKey(const Key('app_more_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu_item_bookmarks')));
      await tester.pump();
      expect(openedBookmarksScreen, isTrue);
    },
  );
}
