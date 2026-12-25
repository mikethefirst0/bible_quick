import 'dart:io';

import 'package:bib_go/domain/book_code_search.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<Book> allBooks;

  setUpAll(() {
    final csv = File('assets/books.csv').readAsStringSync();
    allBooks = parseBooksCsv(csv);
  });

  group('BookCodeSearch', () {
    test('empty prefix returns all 66 books and initial next characters', () {
      final result = BookCodeSearch.searchPrefix(allBooks, '');

      expect(result.normalizedPrefix, isEmpty);
      expect(result.matches, hasLength(66));
      expect(result.exactMatch, isNull);
      expect(result.isAmbiguous, isTrue);
      expect(result.isUniqueMatch, isFalse);
      expect(result.hasNoMatches, isFalse);
      expect(result.resolvedBook, isNull);
      expect(
        result.nextCharacters,
        containsAll(<String>['1', '2', '3', 'Б', 'И', 'П']),
      );
    });

    test('unique 1-character prefixes resolve immediately', () {
      const expectedUnique = <String, String>{
        'Б': 'БТ',
        'В': 'ВТ',
        'Г': 'ГЛ',
        'З': 'ЗХ',
        'К': 'КЛ',
        'Т': 'ТТ',
        'Ч': 'ЧС',
        '3': '3ИН',
      };

      for (final entry in expectedUnique.entries) {
        final result = BookCodeSearch.searchPrefix(allBooks, entry.key);
        expect(result.isUniqueMatch, isTrue, reason: 'Prefix ${entry.key}');
        expect(result.isAmbiguous, isFalse, reason: 'Prefix ${entry.key}');
        expect(result.resolvedBook?.code, entry.value);
      }
    });

    test('ambiguous letter prefixes narrow matches and nextCharacters', () {
      final pResult = BookCodeSearch.searchPrefix(allBooks, 'П');
      expect(pResult.matches.map((b) => b.code).toList(), <String>[
        'ПС',
        'ПР',
        'ПП',
        'ПЛ',
      ]);
      expect(pResult.isAmbiguous, isTrue);
      expect(pResult.resolvedBook, isNull);
      expect(pResult.nextCharacters, <String>{'С', 'Р', 'П', 'Л'});

      final iResult = BookCodeSearch.searchPrefix(allBooks, 'И');
      expect(iResult.matches, hasLength(10));
      expect(iResult.isAmbiguous, isTrue);
      expect(iResult.resolvedBook, isNull);
    });

    test('digit prefixes filter numbered books accurately', () {
      final oneResult = BookCodeSearch.searchPrefix(allBooks, '1');
      expect(oneResult.matches.map((b) => b.code).toList(), <String>[
        '1СМ',
        '1ЦР',
        '1ЛТ',
        '1КР',
        '1ФС',
        '1ТМ',
        '1ПТ',
        '1ИН',
      ]);
      expect(oneResult.isAmbiguous, isTrue);
      expect(oneResult.resolvedBook, isNull);

      final twoResult = BookCodeSearch.searchPrefix(allBooks, '2');
      expect(twoResult.matches, hasLength(8));
      expect(twoResult.isAmbiguous, isTrue);

      final threeResult = BookCodeSearch.searchPrefix(allBooks, '3');
      expect(threeResult.matches.map((b) => b.code).toList(), <String>['3ИН']);
      expect(threeResult.isUniqueMatch, isTrue);
      expect(threeResult.resolvedBook?.id, 64);

      final oneSResult = BookCodeSearch.searchPrefix(allBooks, '1С');
      expect(oneSResult.isUniqueMatch, isTrue);
      expect(oneSResult.resolvedBook?.code, '1СМ');
      expect(oneSResult.nextCharacters, <String>{'М'});

      final twoInResult = BookCodeSearch.searchPrefix(allBooks, '2ИН');
      expect(twoInResult.isUniqueMatch, isTrue);
      expect(twoInResult.exactMatch?.code, '2ИН');
      expect(twoInResult.resolvedBook?.id, 63);
      expect(twoInResult.nextCharacters, isEmpty);
    });

    test(
      'exact match produces unique resolvedBook with empty nextCharacters',
      () {
        final result = BookCodeSearch.searchPrefix(allBooks, 'ПС');

        expect(result.exactMatch?.id, 19);
        expect(result.isUniqueMatch, isTrue);
        expect(result.resolvedBook?.id, 19);
        expect(result.nextCharacters, isEmpty);
      },
    );

    test(
      'prefix matching and exact lookup are case-insensitive and trimmed',
      () {
        final lowerPrefix = BookCodeSearch.searchPrefix(allBooks, '  бт ');
        expect(lowerPrefix.isUniqueMatch, isTrue);
        expect(lowerPrefix.resolvedBook?.id, 1);

        final lowerP = BookCodeSearch.searchPrefix(allBooks, 'п');
        expect(lowerP.matches, hasLength(4));

        final exactLower = BookCodeSearch.findExactByCode(allBooks, ' 1см ');
        expect(exactLower?.id, 9);
        expect(BookCodeSearch.findExactByCode(allBooks, '   '), isNull);
      },
    );

    test('non-matching prefixes return empty matches and nextCharacters', () {
      for (final prefix in <String>['Я', 'БЗ', '4', 'БТТ']) {
        final result = BookCodeSearch.searchPrefix(allBooks, prefix);
        expect(result.hasNoMatches, isTrue, reason: 'Prefix $prefix');
        expect(result.matches, isEmpty);
        expect(result.nextCharacters, isEmpty);
        expect(result.resolvedBook, isNull);
      }
    });

    test('ambiguous exact prefix does not auto-resolve', () {
      const syntheticBooks = <Book>[
        Book(id: 1, code: 'ПС', name: 'Synthetic 1', chapters: 10, abbr: 'Пс'),
        Book(id: 2, code: 'ПСМ', name: 'Synthetic 2', chapters: 5, abbr: 'Псм'),
      ];

      final result = BookCodeSearch.searchPrefix(syntheticBooks, 'ПС');
      expect(result.isAmbiguous, isTrue);
      expect(result.isUniqueMatch, isFalse);
      expect(result.exactMatch?.code, 'ПС');
      expect(result.resolvedBook, isNull);
      expect(result.nextCharacters, <String>{'М'});
    });
  });
}
