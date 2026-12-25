import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/query_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<Book> allBooks;
  late QueryParser parser;

  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
    parser = QueryParser(allBooks);
  });

  group('QueryParser', () {
    test('parses standard reference "Мф 6:33"', () {
      final result = parser.parse('Мф 6:33');
      expect(result, isA<ReferenceQuery>());
      final ref = result as ReferenceQuery;
      expect(ref.book.id, 40);
      expect(ref.book.abbr, 'Мф');
      expect(ref.chapter, 6);
      expect(ref.verse, 33);
      expect(ref.endVerse, isNull);
    });

    test('parses reference without space and lowercase "мф6:33"', () {
      final result = parser.parse('мф6:33');
      expect(result, isA<ReferenceQuery>());
      final ref = result as ReferenceQuery;
      expect(ref.book.id, 40);
      expect(ref.chapter, 6);
      expect(ref.verse, 33);
    });

    test('parses numbered book chapter-only reference "1кор 13"', () {
      final result = parser.parse('1кор 13');
      expect(result, isA<ReferenceQuery>());
      final ref = result as ReferenceQuery;
      expect(ref.book.id, 46);
      expect(ref.book.abbr, '1 Кор');
      expect(ref.chapter, 13);
      expect(ref.verse, isNull);
      expect(ref.endVerse, isNull);
    });

    test('parses verse range "Ин 3:16-18"', () {
      final result = parser.parse('Ин 3:16-18');
      expect(result, isA<ReferenceQuery>());
      final ref = result as ReferenceQuery;
      expect(ref.book.id, 43);
      expect(ref.book.abbr, 'Ин');
      expect(ref.chapter, 3);
      expect(ref.verse, 16);
      expect(ref.endVerse, 18);
    });

    test('parses references by book code from books.csv', () {
      final byCode = parser.parse('1КР 13:4');
      expect(byCode, isA<ReferenceQuery>());
      expect((byCode as ReferenceQuery).book.id, 46);

      final markByCode = parser.parse('мр 1:1');
      expect(markByCode, isA<ReferenceQuery>());
      expect((markByCode as ReferenceQuery).book.id, 41);
    });

    test('treats plain word "царство" as TextQuery', () {
      final result = parser.parse('царство');
      expect(
        result,
        const TextQuery(
          raw: 'царство',
          normalized: 'царство',
          tokens: <String>['царство'],
        ),
      );
    });

    test('returns EmptyQuery for empty or whitespace inputs', () {
      expect(parser.parse(''), const EmptyQuery());
      expect(parser.parse('   \t '), const EmptyQuery());
    });

    test('handles garbage and out-of-range references safely', () {
      expect(parser.parse('!!!'), const EmptyQuery());
      expect(parser.parse('--- : ***'), const EmptyQuery());

      // Chapter 999 exceeds Matthew's 28 chapters -> not a valid reference
      expect(parser.parse('Мф 999:1'), isA<TextQuery>());
      expect(
        parser.parse('Мф 999:1', mode: SearchMode.reference),
        const InvalidReferenceQuery(raw: 'Мф 999:1'),
      );

      // Inverted verse range 18-16 -> not a valid reference
      expect(
        parser.parse('Ин 3:18-16', mode: SearchMode.reference),
        const InvalidReferenceQuery(raw: 'Ин 3:18-16'),
      );

      // Unknown book name
      expect(parser.parse('абракадабра 12:3'), isA<TextQuery>());
    });

    test('respects explicit SearchMode.text and SearchMode.reference', () {
      expect(
        parser.parse('Мф 6:33', mode: SearchMode.text),
        const TextQuery(
          raw: 'Мф 6:33',
          normalized: 'мф 6 33',
          tokens: <String>['мф', '6', '33'],
        ),
      );
      expect(
        parser.parse('царство', mode: SearchMode.reference),
        const InvalidReferenceQuery(raw: 'царство'),
      );
    });

    test('enforces per-chapter maxVersesByChapter bounds when provided', () {
      final boundedParser = QueryParser(
        allBooks,
        maxVersesByChapter: const <({int bookId, int chapter}), int>{
          (bookId: 49, chapter: 5): 33,
        },
      );

      final valid = boundedParser.parse('Эф 5:33');
      expect(valid, isA<ReferenceQuery>());
      expect((valid as ReferenceQuery).verse, 33);

      expect(
        boundedParser.parse('Эф 5:35', mode: SearchMode.reference),
        const InvalidReferenceQuery(raw: 'Эф 5:35'),
      );
      expect(
        boundedParser.parse('Эф 5:30-35', mode: SearchMode.reference),
        const InvalidReferenceQuery(raw: 'Эф 5:30-35'),
      );
      expect(boundedParser.parse('Эф 5:35'), isA<TextQuery>());
    });
  });
}
