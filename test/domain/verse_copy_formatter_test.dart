import 'package:bib_go/domain/book_abbreviations.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/verse_copy_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatVerseForCopy', () {
    test('formats a single verse with guillemets', () {
      const verses = <Verse>[
        Verse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Синтетический текст стиха.',
        ),
      ];

      final formatted = formatVerseForCopy(
        bookAbbr: 'Мф',
        chapter: 6,
        verses: verses,
      );

      expect(formatted, 'Мф 6:33 «Синтетический текст стиха.»');
    });

    test('formats a contiguous two-verse range joined by a space', () {
      const verses = <Verse>[
        Verse(bookId: 40, chapter: 6, verse: 33, text: 'Первый стих.'),
        Verse(bookId: 40, chapter: 6, verse: 34, text: 'Второй стих.'),
      ];

      final formatted = formatVerseForCopy(
        bookAbbr: 'Мф',
        chapter: 6,
        verses: verses,
      );

      expect(formatted, 'Мф 6:33-34 «Первый стих. Второй стих.»');
    });

    test('formats a multi-verse contiguous range', () {
      const verses = <Verse>[
        Verse(bookId: 40, chapter: 6, verse: 33, text: 'Один.'),
        Verse(bookId: 40, chapter: 6, verse: 34, text: 'Два.'),
        Verse(bookId: 40, chapter: 6, verse: 35, text: 'Три.'),
      ];

      final formatted = formatVerseForCopy(
        bookAbbr: 'Мф',
        chapter: 6,
        verses: verses,
      );

      expect(formatted, 'Мф 6:33-35 «Один. Два. Три.»');
    });

    test('formats numbered books cleanly', () {
      const single = <Verse>[
        Verse(bookId: 46, chapter: 13, verse: 4, text: 'Синтетический текст.'),
      ];
      const range = <Verse>[
        Verse(bookId: 46, chapter: 13, verse: 4, text: 'Четвёртый.'),
        Verse(bookId: 46, chapter: 13, verse: 5, text: 'Пятый.'),
      ];
      const kings = <Verse>[
        Verse(bookId: 12, chapter: 5, verse: 10, text: 'Текст.'),
      ];

      expect(
        formatVerseForCopy(bookAbbr: '1 Кор', chapter: 13, verses: single),
        '1 Кор 13:4 «Синтетический текст.»',
      );
      expect(
        formatVerseForCopy(bookAbbr: '1 Кор', chapter: 13, verses: range),
        '1 Кор 13:4-5 «Четвёртый. Пятый.»',
      );
      expect(
        formatVerseForCopy(bookAbbr: '2 Цар', chapter: 5, verses: kings),
        '2 Цар 5:10 «Текст.»',
      );
    });

    test('sorts unsorted verses before formatting range', () {
      const verses = <Verse>[
        Verse(bookId: 40, chapter: 6, verse: 34, text: 'Второй стих.'),
        Verse(bookId: 40, chapter: 6, verse: 33, text: 'Первый стих.'),
      ];

      final formatted = formatVerseForCopy(
        bookAbbr: 'Мф',
        chapter: 6,
        verses: verses,
      );

      expect(formatted, 'Мф 6:33-34 «Первый стих. Второй стих.»');
    });

    test('formats non-contiguous verses with comma-separated segments', () {
      const verses = <Verse>[
        Verse(bookId: 40, chapter: 6, verse: 33, text: 'Тридцать три.'),
        Verse(bookId: 40, chapter: 6, verse: 35, text: 'Тридцать пять.'),
        Verse(bookId: 40, chapter: 6, verse: 36, text: 'Тридцать шесть.'),
      ];

      final formatted = formatVerseForCopy(
        bookAbbr: 'Мф',
        chapter: 6,
        verses: verses,
      );

      expect(
        formatted,
        'Мф 6:33, 35-36 «Тридцать три. Тридцать пять. Тридцать шесть.»',
      );
    });

    test('trims book abbreviation and individual verse texts', () {
      const verses = <Verse>[
        Verse(bookId: 40, chapter: 6, verse: 33, text: '  Первый.  '),
        Verse(bookId: 40, chapter: 6, verse: 34, text: '  Второй. '),
      ];

      final formatted = formatVerseForCopy(
        bookAbbr: ' Мф ',
        chapter: 6,
        verses: verses,
      );

      expect(formatted, 'Мф 6:33-34 «Первый. Второй.»');
    });

    test('throws on invalid arguments', () {
      expect(
        () => formatVerseForCopy(
          bookAbbr: 'Мф',
          chapter: 6,
          verses: const <Verse>[],
        ),
        throwsArgumentError,
      );
      expect(
        () => formatVerseForCopy(
          bookAbbr: '   ',
          chapter: 6,
          verses: const <Verse>[
            Verse(bookId: 40, chapter: 6, verse: 1, text: 'Текст.'),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => formatVerseForCopy(
          bookAbbr: 'Мф',
          chapter: 0,
          verses: const <Verse>[
            Verse(bookId: 40, chapter: 0, verse: 1, text: 'Текст.'),
          ],
        ),
        throwsRangeError,
      );
      expect(
        () => formatVerseForCopy(
          bookAbbr: 'Мф',
          chapter: 6,
          verses: const <Verse>[
            Verse(bookId: 40, chapter: 7, verse: 1, text: 'Текст.'),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => formatVerseForCopy(
          bookAbbr: 'Мф',
          chapter: 6,
          verses: const <Verse>[
            Verse(bookId: 40, chapter: 6, verse: 1, text: 'Один.'),
            Verse(bookId: 41, chapter: 6, verse: 2, text: 'Два.'),
          ],
        ),
        throwsArgumentError,
      );
      expect(
        () => formatVerseForCopy(
          bookAbbr: 'Мф',
          chapter: 6,
          verses: const <Verse>[
            Verse(bookId: 40, chapter: 6, verse: 1, text: 'Один.'),
            Verse(bookId: 40, chapter: 6, verse: 1, text: 'Дубль.'),
          ],
        ),
        throwsArgumentError,
      );
    });
  });

  group('defaultBookAbbreviations', () {
    test('covers all 66 canonical book IDs with non-empty strings', () {
      expect(defaultBookAbbreviations.length, 66);
      for (var id = 1; id <= 66; id++) {
        final abbr = defaultBookAbbreviations[id];
        expect(abbr, isNotNull, reason: 'Missing abbreviation for book $id');
        expect(abbr!.trim(), isNotEmpty);
      }
    });

    test(
      'resolves standard and numbered abbreviations and honors override',
      () {
        const matthew = Book(
          id: 40,
          code: 'МФ',
          name: 'Матфея',
          chapters: 28,
          abbr: 'Мф',
        );
        const cor1 = Book(
          id: 46,
          code: '1КР',
          name: '1 Коринфянам',
          chapters: 16,
          abbr: '1 Кор',
        );
        const customAbbr = Book(
          id: 40,
          code: 'МФ',
          name: 'Матфея',
          chapters: 28,
          abbr: 'Мат',
        );

        expect(bookAbbreviationFor(matthew), 'Мф');
        expect(bookAbbreviationFor(cor1), '1 Кор');
        expect(bookAbbreviationFor(customAbbr), 'Мат');
        expect(bookAbbreviationFor(matthew, overrideAbbr: ' Матф '), 'Матф');
        expect(bookAbbreviationFor(matthew, overrideAbbr: '   '), 'Мф');
      },
    );
  });
}
