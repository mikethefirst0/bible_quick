import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/main.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/verse_list_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Features checked through the real app (`lib/main.dart`), so that a
/// feature that exists but is not reachable from the UI fails here.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 120; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (finder.evaluate().isNotEmpty) {
        return;
      }
    }
  }

  Future<Database> openSeededDb(WidgetTester tester) async {
    final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
    return (await tester.runAsync(() async {
      final db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      await BibleRepository(db).seedBooks(books);
      for (final verse in const <Verse>[
        Verse(bookId: 40, chapter: 6, verse: 33, text: 'Текст Матфея 6:33.'),
        Verse(bookId: 40, chapter: 6, verse: 34, text: 'Текст Матфея 6:34.'),
      ]) {
        await db.insert(BibleDatabase.versesTable, verse.toMap());
      }
      return db;
    }))!;
  }

  Future<void> startApp(WidgetTester tester, Database db) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(BibleQuickApp(existingDatabase: db));
    await pumpUntilFound(tester, find.byType(QuickInputScreen));
  }

  Future<void> stopApp(WidgetTester tester, Database db) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.runAsync(db.close);
  }

  Future<void> typeMatthew633(WidgetTester tester) async {
    for (final key in <String>[
      'code_key_М',
      'code_key_Ф',
      'num_key_6',
      'num_colon_key',
      'num_key_3',
      'num_key_3',
      'num_open_key',
    ]) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pump();
    }
  }

  testWidgets('input card button switches to the book list and back', (
    tester,
  ) async {
    final db = await openSeededDb(tester);
    await startApp(tester, db);

    expect(find.byKey(const Key('book_grid_keypad')), findsNothing);
    await tester.tap(find.byKey(const Key('input_mode_toggle_button')));
    await pumpUntilFound(tester, find.byKey(const Key('book_grid_keypad')));
    expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);

    await tester.tap(find.byKey(const Key('input_mode_toggle_button')));
    await pumpUntilFound(tester, find.byKey(const Key('code_key_М')));
    expect(find.byKey(const Key('book_grid_keypad')), findsNothing);

    await stopApp(tester, db);
  });

  testWidgets('verse list: add from the input screen, then play it', (
    tester,
  ) async {
    final db = await openSeededDb(tester);
    await startApp(tester, db);

    await tester.tap(find.byKey(const Key('app_more_menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('menu_item_verse_list')));
    await pumpUntilFound(tester, find.byType(VerseListScreen));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('verse_list_empty')), findsOneWidget);

    await tester.tap(find.byKey(const Key('verse_list_add_button')));
    await pumpUntilFound(tester, find.byKey(const Key('collect_banner')));
    await tester.pumpAndSettle();
    expect(find.text('В список стихов · 0'), findsOneWidget);

    // While collecting, a reference is added instead of opening the reader.
    await typeMatthew633(tester);
    await pumpUntilFound(tester, find.text('В список стихов · 1'));
    expect(find.text('В список стихов · 1'), findsOneWidget);
    expect(find.byType(ReaderScreen), findsNothing);

    await tester.tap(find.byKey(const Key('collect_done_button')));
    await pumpUntilFound(tester, find.byType(VerseListScreen));
    await tester.pumpAndSettle();
    expect(find.text('Матфея 6:33'), findsOneWidget);

    await tester.tap(find.byKey(const Key('verse_list_start_button')));
    await pumpUntilFound(tester, find.byKey(const Key('verse_tile_33')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Текст Матфея 6:33.'), findsOneWidget);
    expect(find.text('1 из 1'), findsOneWidget);

    // «Готово» on the last entry returns to the list; collecting is over.
    await tester.tap(find.byKey(const Key('verse_list_next_button')));
    await tester.pumpAndSettle();
    expect(find.byType(VerseListScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('collect_banner')), findsNothing);

    await stopApp(tester, db);
  });
  testWidgets('a book opened twice appears in the frequent row', (
    tester,
  ) async {
    final db = await openSeededDb(tester);
    await startApp(tester, db);

    for (var i = 0; i < 2; i++) {
      await typeMatthew633(tester);
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      if (find.byKey(const Key('clear_input_button')).evaluate().isNotEmpty) {
        await tester.tap(find.byKey(const Key('clear_input_button')));
        await tester.pump();
      }
    }

    await tester.tap(find.byKey(const Key('input_mode_toggle_button')));
    await pumpUntilFound(tester, find.byKey(const Key('book_grid_keypad')));
    expect(find.byKey(const Key('book_grid_frequent_40')), findsOneWidget);

    await stopApp(tester, db);
  });
}
