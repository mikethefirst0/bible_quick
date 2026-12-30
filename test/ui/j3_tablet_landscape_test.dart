import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/widgets/letter_keypad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<Book> books;

  const Book matthew = Book(
    id: 40,
    code: 'МФ',
    name: 'Матфея',
    chapters: 28,
    abbr: 'Мф',
  );
  const List<Verse> matthewVerses = <Verse>[
    Verse(bookId: 40, chapter: 6, verse: 31, text: 'Синтетический стих 31.'),
    Verse(bookId: 40, chapter: 6, verse: 32, text: 'Синтетический стих 32.'),
    Verse(bookId: 40, chapter: 6, verse: 33, text: 'Синтетический стих 33.'),
    Verse(bookId: 40, chapter: 6, verse: 34, text: 'Синтетический стих 34.'),
    Verse(bookId: 40, chapter: 6, verse: 35, text: 'Синтетический стих 35.'),
    Verse(bookId: 40, chapter: 6, verse: 36, text: 'Синтетический стих 36.'),
  ];

  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  Future<void> pumpHome(
    WidgetTester tester, {
    required Size size,
    bool bookGridInput = false,
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.goldLightTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            textScaler: TextScaler.linear(textScale),
          ),
          child: QuickInputScreen(
            books: books,
            bookGridInput: bookGridInput,
          ),
        ),
      ),
    );
    await tester.pump();
    // Let the staggered entrance settle so geometry is measured at rest.
    await tester.pump(const Duration(seconds: 1));
  }

  Rect paneRect(WidgetTester tester, String key) =>
      tester.getRect(find.byKey(Key(key)));

  Rect inputCardRect(WidgetTester tester) => tester.getRect(
    find
        .ancestor(
          of: find.byKey(const Key('input_display_text')),
          matching: find.byType(Card),
        )
        .first,
  );

  group('J3 home: tablet and landscape two-pane layout', () {
    testWidgets('tablet portrait 800x1280 splits input and keypad into panes', (
      tester,
    ) async {
      await pumpHome(tester, size: const Size(800, 1280));
      expect(tester.takeException(), isNull);

      expect(find.byKey(const Key('home_tablet_layout')), findsOneWidget);
      expect(find.byKey(const Key('desktop_navigation_rail')), findsNothing);

      final header = paneRect(tester, 'home_tablet_header_pane');
      final keypad = paneRect(tester, 'home_tablet_keypad_pane');
      expect(header.right, lessThanOrEqualTo(keypad.left));
      expect(header.width, greaterThan(240));
      // The keypad no longer stretches across the whole tablet width.
      expect(keypad.width, lessThan(460));

      final card = inputCardRect(tester);
      expect(header.contains(card.center), isTrue);
      expect(keypad.contains(card.center), isFalse);

      final key = tester.getRect(find.byKey(const Key('code_key_А')));
      expect(keypad.contains(key.center), isTrue);
      expect(key.width, greaterThanOrEqualTo(48));
      expect(key.width, lessThanOrEqualTo(80));

      // Both panes are vertically centred on a tall portrait tablet.
      final pad = tester.getRect(find.byType(LetterKeypad));
      expect(pad.width, lessThanOrEqualTo(keypad.width + 0.5));
      expect(pad.center.dy, closeTo(keypad.center.dy, 2.0));
      final headerScroll = tester.getRect(
        find.byKey(const Key('home_tablet_header_scroll')),
      );
      expect(headerScroll.center.dy, closeTo(header.center.dy, 2.0));
    });

    testWidgets('landscape phone 800x360 keeps the whole keypad on screen', (
      tester,
    ) async {
      await pumpHome(tester, size: const Size(800, 360));
      expect(tester.takeException(), isNull);

      expect(find.byKey(const Key('home_tablet_layout')), findsOneWidget);
      final header = paneRect(tester, 'home_tablet_header_pane');
      final keypad = paneRect(tester, 'home_tablet_keypad_pane');
      expect(header.right, lessThanOrEqualTo(keypad.left));

      final appBar = tester.getRect(find.byType(AppBar));
      final pad = tester.getRect(find.byType(LetterKeypad));
      expect(pad.top, greaterThanOrEqualTo(appBar.bottom));
      expect(pad.bottom, lessThanOrEqualTo(360 - 8 + 0.5));
      expect(pad.height, closeTo(248, 1.0));

      for (final String key in <String>[
        'code_key_А',
        'code_key_Ч',
        'code_backspace_key',
      ]) {
        final rect = tester.getRect(find.byKey(Key(key)));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(800));
        expect(rect.top, greaterThanOrEqualTo(appBar.bottom));
        expect(rect.bottom, lessThanOrEqualTo(360));
        expect(rect.width, greaterThanOrEqualTo(48));
      }

      final card = inputCardRect(tester);
      expect(header.contains(card.center), isTrue);
      expect(card.top, greaterThanOrEqualTo(appBar.bottom));
      expect(card.bottom, lessThanOrEqualTo(360));
      final headerScroll = tester.getRect(
        find.byKey(const Key('home_tablet_header_scroll')),
      );
      expect(headerScroll.center.dy, closeTo(header.center.dy, 2.0));
    });

    testWidgets('700x360 smallest two-pane width still has 48 dp keys', (
      tester,
    ) async {
      await pumpHome(tester, size: const Size(700, 360));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('home_tablet_layout')), findsOneWidget);

      final key = tester.getRect(find.byKey(const Key('code_key_А')));
      expect(key.width, greaterThanOrEqualTo(48));
      expect(
        tester.getRect(find.byType(LetterKeypad)).right,
        lessThanOrEqualTo(700),
      );
    });

    testWidgets('book grid on tablet sits in the right pane and fits width', (
      tester,
    ) async {
      await pumpHome(tester, size: const Size(800, 1280), bookGridInput: true);
      expect(tester.takeException(), isNull);

      final header = paneRect(tester, 'home_tablet_header_pane');
      final keypad = paneRect(tester, 'home_tablet_keypad_pane');
      final grid = tester.getRect(find.byKey(const Key('book_grid_keypad')));
      expect(keypad.contains(grid.center), isTrue);
      expect(grid.left, greaterThanOrEqualTo(keypad.left - 0.5));
      expect(grid.right, lessThanOrEqualTo(keypad.right + 0.5));
      expect(header.contains(inputCardRect(tester).center), isTrue);
      expect(grid.overlaps(header), isFalse);

      final tile1 = tester.getRect(find.byKey(const Key('book_grid_tile_1')));
      final tile2 = tester.getRect(find.byKey(const Key('book_grid_tile_2')));
      expect(tile1.width, greaterThanOrEqualTo(48));
      expect((tile1.top - tile2.top).abs(), lessThan(0.01));
      expect(tile2.left, greaterThan(tile1.right));

      // Tapping a book keeps the chapter grid in the same right pane.
      await tester.tap(find.byKey(const Key('book_grid_tile_1')));
      await tester.pump();
      expect(tester.takeException(), isNull);
      final chapterGrid = tester.getRect(
        find.byKey(const Key('chapter_grid_keypad')),
      );
      expect(keypad.contains(chapterGrid.center), isTrue);
    });

    testWidgets('book grid on landscape phone scrolls inside its pane', (
      tester,
    ) async {
      await pumpHome(tester, size: const Size(800, 360), bookGridInput: true);
      expect(tester.takeException(), isNull);

      final keypad = paneRect(tester, 'home_tablet_keypad_pane');
      final grid = tester.getRect(find.byKey(const Key('book_grid_keypad')));
      expect(grid.left, greaterThanOrEqualTo(keypad.left - 0.5));
      expect(grid.right, lessThanOrEqualTo(keypad.right + 0.5));
      expect(grid.bottom, lessThanOrEqualTo(360 - 8 + 0.5));
      expect(
        find.descendant(
          of: find.byKey(const Key('book_grid_keypad')),
          matching: find.byType(Scrollable),
        ),
        findsWidgets,
      );
      final tile1 = tester.getRect(find.byKey(const Key('book_grid_tile_1')));
      expect(tile1.width, greaterThanOrEqualTo(48));

      // The grid scrolls: the last book is reachable by scrolling the pane.
      await tester.scrollUntilVisible(
        find.byKey(const Key('book_grid_tile_66')),
        120,
        scrollable: find.descendant(
          of: find.byKey(const Key('book_grid_keypad')),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('book_grid_tile_66')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('narrow phone stays single-column and desktop keeps its rail', (
      tester,
    ) async {
      await pumpHome(tester, size: const Size(412, 915));
      expect(find.byKey(const Key('home_tablet_layout')), findsNothing);
      expect(
        tester.getRect(find.byKey(const Key('code_backspace_key'))).bottom,
        closeTo(915 - 8, 1.0),
      );

      await pumpHome(tester, size: const Size(1280, 800));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('desktop_navigation_rail')), findsOneWidget);
      expect(find.byKey(const Key('home_tablet_layout')), findsNothing);
    });

    testWidgets('200% text scale overflows neither tablet nor landscape', (
      tester,
    ) async {
      await pumpHome(tester, size: const Size(800, 1280), textScale: 2.0);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('home_tablet_layout')), findsOneWidget);

      await pumpHome(tester, size: const Size(800, 360), textScale: 2.0);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('home_tablet_layout')), findsOneWidget);
    });
  });

  group('J3 reader: column width in landscape and tablet', () {
    Future<void> pumpReader(WidgetTester tester, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: const ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: matthewVerses,
            settings: AppSettings(),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('column stays at the 612 dp measure and centred at 800 dp', (
      tester,
    ) async {
      for (final Size size in <Size>[
        const Size(800, 360),
        const Size(800, 1280),
      ]) {
        await pumpReader(tester, size);
        expect(tester.takeException(), isNull, reason: '$size');
        final tile = find.byKey(const Key('verse_tile_31'));
        expect(tester.getSize(tile).width, closeTo(612, 1.0), reason: '$size');
        expect(
          tester.getCenter(tile).dx,
          closeTo(size.width / 2, 1.5),
          reason: '$size',
        );
        // Other verse tiles share the same capped, centred column.
        final tile33 = find.byKey(const Key('verse_tile_33'));
        expect(tester.getSize(tile33).width, closeTo(612, 1.0));
        expect(tester.getCenter(tile33).dx, closeTo(size.width / 2, 1.5));
      }
    });

    testWidgets('narrow landscape phone caps the column to the viewport', (
      tester,
    ) async {
      await pumpReader(tester, const Size(640, 360));
      expect(tester.takeException(), isNull);
      final width = tester.getSize(find.byKey(const Key('verse_tile_31'))).width;
      expect(width, lessThanOrEqualTo(612 + 0.5));
      expect(width, greaterThan(0));
      expect(width, lessThanOrEqualTo(640));
    });
  });
}
