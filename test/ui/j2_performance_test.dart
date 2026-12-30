import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/scripture_text_parser.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const psalm = Book(
    id: 19,
    code: 'ПС',
    name: 'Псалтирь',
    chapters: 150,
    abbr: 'Пс',
  );

  List<Verse> psalm119Verses() => <Verse>[
    for (var v = 1; v <= 176; v++)
      Verse(
        bookId: 19,
        chapter: 119,
        verse: v,
        text:
            'Синтетический стих номер $v длинного раздела для проверки '
            'ленивой отрисовки главы.',
      ),
  ];

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 48);
    tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
    addTearDown(tester.view.reset);
  }

  int builtVerseTileCount(WidgetTester tester) {
    return find
        .byWidgetPredicate((Widget widget) {
          final key = widget.key;
          return key is ValueKey<String> && key.value.startsWith('verse_tile_');
        })
        .evaluate()
        .length;
  }

  testWidgets('long chapter lazily builds only a window of verse tiles', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: ReaderScreen(book: psalm, chapter: 119, verses: psalm119Verses()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    final initialBuilt = builtVerseTileCount(tester);
    expect(initialBuilt, greaterThan(0));
    expect(initialBuilt, lessThan(60));
    expect(find.byKey(const Key('verse_tile_1')), findsOneWidget);
    expect(find.byKey(const Key('verse_tile_176')), findsNothing);

    final scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const Key('reader_scroll_view')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    for (var attempt = 0; attempt < 12; attempt++) {
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pump();
      final atEnd =
          (scrollable.position.pixels - scrollable.position.maxScrollExtent)
              .abs() <
          0.5;
      if (atEnd &&
          find.byKey(const Key('verse_tile_176')).evaluate().isNotEmpty) {
        break;
      }
    }

    expect(find.byKey(const Key('verse_tile_176')), findsOneWidget);
    expect(find.byKey(const Key('verse_tile_1')), findsNothing);
    expect(builtVerseTileCount(tester), lessThan(60));
  });

  testWidgets('highlighted far verse is scrolled into view in a lazy chapter', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: ReaderScreen(
          book: psalm,
          chapter: 119,
          verses: psalm119Verses(),
          highlightedVerse: 90,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final target = find.byKey(const Key('verse_tile_90'));
    expect(target, findsOneWidget);
    final targetRect = tester.getRect(target);
    final viewportRect = tester.getRect(
      find.byKey(const Key('reader_scroll_view')),
    );
    expect(targetRect.bottom, greaterThan(viewportRect.top));
    expect(targetRect.top, lessThan(viewportRect.bottom));
    expect(builtVerseTileCount(tester), lessThan(60));
  });

  test('parseScriptureText memoizes results per catalogue instance', () {
    const books = <Book>[
      Book(id: 40, code: 'МФ', name: 'Матфея', chapters: 28, abbr: 'Мф'),
      Book(
        id: 46,
        code: '1КР',
        name: '1 Коринфянам',
        chapters: 16,
        abbr: '1 Кор',
      ),
    ];
    const text = 'Сравни Матфея 5:3 и 1 Кор 13:4.';

    final first = parseScriptureText(text, books);
    final second = parseScriptureText(text, books);
    expect(identical(first, second), isTrue);
    expect(first.normalizedText, 'Сравни Матфея 5:3 и 1 Коринфянам 13:4.');
    expect(
      first.tokens.where((token) => token.reference != null),
      hasLength(2),
    );

    // A fresh catalogue instance is a separate cache namespace and parses the
    // same text to an equivalent result.
    final freshBooks = List<Book>.of(books);
    final other = parseScriptureText(text, freshBooks);
    expect(identical(first, other), isFalse);
    expect(other.normalizedText, first.normalizedText);
    expect(other.tokens.length, first.tokens.length);
  });
}
