import 'dart:io';

import 'package:bib_go/data/android_launcher_bridge.dart';
import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late List<Book> allBooks;

  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  void setDesktopViewport(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  // FFI SQLite reads finish in real time, which pumpAndSettle does not wait
  // for; poll for the widget instead of sleeping a fixed 50 ms (flaky when
  // the machine is busy, e.g. during a Gradle build).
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

  group('Universal responsive web & desktop support', () {
    testWidgets(
      'QuickInputScreen adapts to desktop workspace with NavigationRail and hardware keyboard',
      (WidgetTester tester) async {
        setDesktopViewport(tester);

        ScriptureReference? opened;
        var searchOpened = false;

        await tester.pumpWidget(
          MaterialApp(
            home: QuickInputScreen(
              books: allBooks,
              onOpenReference: (ref) => opened = ref,
              onOpenSearch: () => searchOpened = true,
              onOpenBookmarks: () {},
              onOpenMemorization: () {},
              onOpenSettings: () {},
              onImportEpub: () {},
              onOpenAbout: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('desktop_navigation_rail')),
          findsOneWidget,
        );
        // G6: no idle scheme card on desktop either; the codes entry is the
        // «Сокращения» button inside the input card (the rail keeps its own).
        expect(
          find.byKey(const Key('abbreviation_scheme_card')),
          findsNothing,
        );
        expect(find.byKey(const Key('input_codes_button')), findsOneWidget);
        expect(find.byKey(const Key('desktop_keyboard_hints')), findsOneWidget);
        expect(find.byKey(const Key('open_codes_help_button')), findsNothing);

        // Open abbreviations list via desktop NavigationRail.
        await tester.tap(find.byKey(const Key('rail_dest_codes')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('book_codes_list')), findsOneWidget);

        await tester.tap(find.byKey(const Key('close_codes_sheet_button')));
        await tester.pumpAndSettle();

        // Hardware keyboard: v ('М'), a ('Ф'), 6, ';', 3, 5, Backspace, 3, Enter -> Мф 6:33
        await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.digit6);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.semicolon);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.digit5);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
        await tester.pump();

        expect(
          tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
          'Матфея 6:33',
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();

        expect(opened?.book.id, 40);
        expect(opened?.chapter, 6);
        expect(opened?.verse, 33);

        // Escape clears entered reference cleanly.
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(
          tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
          'Код книги',
        );

        // Navigation rail opens search destination.
        await tester.tap(find.byKey(const Key('rail_dest_search')));
        await tester.pump();
        expect(searchOpened, isTrue);
      },
    );

    testWidgets(
      'ReaderScreen renders wide centered reading pane and supports ArrowLeft/Right/Escape',
      (WidgetTester tester) async {
        setDesktopViewport(tester);

        var prevCount = 0;
        var nextCount = 0;
        final john = allBooks.firstWhere((b) => b.id == 43);

        await tester.pumpWidget(
          MaterialApp(
            home: ReaderScreen(
              book: john,
              chapter: 3,
              verses: const <Verse>[
                Verse(
                  bookId: 43,
                  chapter: 3,
                  verse: 16,
                  text: 'Ибо так возлюбил Бог мир.',
                ),
              ],
              onPreviousChapter: () => prevCount++,
              onNextChapter: () => nextCount++,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pump();

        expect(nextCount, 1);
        expect(prevCount, 1);

        // Selecting a verse and pressing Escape clears selection.
        await tester.tap(find.byKey(const Key('verse_tile_16')));
        await tester.pump();
        expect(find.text('Выбрано: 1'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(find.text('Иоанна 3'), findsOneWidget);
      },
    );

    testWidgets(
      'Windows platform uses desktop file saver and hides Android chapter shortcut icon',
      (WidgetTester tester) async {
        sqfliteFfiInit();
        setDesktopViewport(tester);
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        String? savedFileName;
        String? savedContent;
        final bridge = AndroidLauncherBridge(
          desktopFileSaver:
              ({
                required String fileName,
                required String mimeType,
                required String content,
              }) async {
                savedFileName = fileName;
                savedContent = content;
                return true;
              },
        );

        final saved = await bridge.saveTextDocument(
          fileName: 'bible_notes.md',
          mimeType: 'text/markdown',
          content: '# Заметки',
        );
        expect(saved, isTrue);
        expect(savedFileName, 'bible_notes.md');
        expect(savedContent, '# Заметки');

        final db = (await tester.runAsync(() async {
          final opened = await BibleDatabase.openInMemory(
            factory: databaseFactoryFfi,
          );
          final repository = BibleRepository(opened);
          await repository.seedBooks(allBooks);
          await opened.insert(
            BibleDatabase.versesTable,
            const Verse(
              bookId: 43,
              chapter: 3,
              verse: 16,
              text: 'Ибо так возлюбил Бог мир.',
            ).toMap(),
          );
          return opened;
        }))!;

        try {
          final john = allBooks.firstWhere((b) => b.id == 43);
          await tester.pumpWidget(
            MaterialApp(
              home: BibleReaderPage(
                repository: BibleRepository(db),
                book: john,
                initialChapter: 3,
                launcherBridge: bridge,
              ),
            ),
          );
          await pumpUntilFound(tester, find.byKey(const Key('verse_tile_16')));
          await tester.pumpAndSettle();

          expect(
            find.byKey(const Key('pin_chapter_shortcut_button')),
            findsNothing,
          );
          expect(find.text('Иоанна 3'), findsOneWidget);

          await tester.longPress(find.byKey(const Key('verse_tile_16')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const Key('verse_menu_pin_shortcut')),
            findsNothing,
          );
          await tester.tapAt(const Offset(10, 10));
          await tester.pumpAndSettle();

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.runAsync(() => db.close());
        }
      },
    );
  });
}
