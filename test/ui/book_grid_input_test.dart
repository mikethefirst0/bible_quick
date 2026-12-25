import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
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
}
