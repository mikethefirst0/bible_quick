import 'dart:io';

import 'package:bib_go/domain/book_catalog_translation.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/memorization/memory_models.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/query_parser.dart';
import 'package:bib_go/domain/synodal_tsv_parser.dart';
import 'package:bib_go/domain/versification_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('convertVerseReference (NWT <-> Synodal)', () {
    test(
      'maps Psalm chapter shifts, splits/merges, and superscription offsets',
      () {
        const ps = 19;

        // Exact identity in non-superscript Psalms 1, 2, 149, 150
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 1, verse: 1),
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          const VerseRef(bookId: ps, chapter: 1, verse: 1),
        );
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 150, verse: 6),
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          const VerseRef(bookId: ps, chapter: 150, verse: 6),
        );

        // Ps 9 & 10 merged into Synodal 9
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 9, verse: 1),
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          const VerseRef(bookId: ps, chapter: 9, verse: 2),
        );
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 10, verse: 1),
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          const VerseRef(bookId: ps, chapter: 9, verse: 22),
        );
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 9, verse: 22),
            from: BibleTranslation.synodal,
            to: BibleTranslation.nwt,
          ),
          const VerseRef(bookId: ps, chapter: 10, verse: 1),
        );

        // Famous verse Ps 83:18 (NWT) <-> Synodal 82:19
        const nwt83 = VerseRef(bookId: ps, chapter: 83, verse: 18);
        const syn82 = VerseRef(bookId: ps, chapter: 82, verse: 19);
        expect(
          convertVerseReference(
            nwt83,
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          syn82,
        );
        expect(
          convertVerseReference(
            syn82,
            from: BibleTranslation.synodal,
            to: BibleTranslation.nwt,
          ),
          nwt83,
        );

        // EN and CV NWT keep NWT versification 1:1 and convert <-> Synodal accurately
        expect(
          convertVerseReference(
            nwt83,
            from: BibleTranslation.nwt,
            to: BibleTranslation.nwtEn,
          ),
          nwt83,
        );
        expect(
          convertVerseReference(
            nwt83,
            from: BibleTranslation.nwtEn,
            to: BibleTranslation.nwtCv,
          ),
          nwt83,
        );
        expect(
          convertVerseReference(
            nwt83,
            from: BibleTranslation.nwtEn,
            to: BibleTranslation.synodal,
          ),
          syn82,
        );
        expect(
          convertVerseReference(
            syn82,
            from: BibleTranslation.synodal,
            to: BibleTranslation.nwtCv,
          ),
          nwt83,
        );

        // Ps 51:1 (NWT) <-> Synodal 50:3 (2-verse superscription!)
        const nwt51 = VerseRef(bookId: ps, chapter: 51, verse: 1);
        const syn50 = VerseRef(bookId: ps, chapter: 50, verse: 3);
        expect(
          convertVerseReference(
            nwt51,
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          syn50,
        );
        expect(
          convertVerseReference(
            syn50,
            from: BibleTranslation.synodal,
            to: BibleTranslation.nwt,
          ),
          nwt51,
        );

        // Ps 37:29 (NWT) <-> Synodal 36:29 (no superscription)
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 37, verse: 29),
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          const VerseRef(bookId: ps, chapter: 36, verse: 29),
        );

        // Ps 114 & 115 merged into Synodal 113; Ps 116 split into 114 + 115
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 115, verse: 1),
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          const VerseRef(bookId: ps, chapter: 113, verse: 9),
        );
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 116, verse: 10),
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          const VerseRef(bookId: ps, chapter: 115, verse: 1),
        );
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 115, verse: 1),
            from: BibleTranslation.synodal,
            to: BibleTranslation.nwt,
          ),
          const VerseRef(bookId: ps, chapter: 116, verse: 10),
        );

        // Ps 147 split into 146 + 147
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 147, verse: 12),
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          const VerseRef(bookId: ps, chapter: 147, verse: 1),
        );
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 147, verse: 1),
            from: BibleTranslation.synodal,
            to: BibleTranslation.nwt,
          ),
          const VerseRef(bookId: ps, chapter: 147, verse: 12),
        );

        // Special Syn 12 (NWT 13) & Syn 86 (NWT 87)
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 13, verse: 5),
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          const VerseRef(bookId: ps, chapter: 12, verse: 6),
        );
        expect(
          convertVerseReference(
            const VerseRef(bookId: ps, chapter: 87, verse: 3),
            from: BibleTranslation.nwt,
            to: BibleTranslation.synodal,
          ),
          const VerseRef(bookId: ps, chapter: 86, verse: 3),
        );
      },
    );

    test(
      'maps all non-Psalm chapter and verse differences bidirectionally',
      () {
        const pairs = <(VerseRef, VerseRef)>[
          (
            VerseRef(bookId: 4, chapter: 29, verse: 40),
            VerseRef(bookId: 4, chapter: 30, verse: 1),
          ),
          (
            VerseRef(bookId: 4, chapter: 30, verse: 2),
            VerseRef(bookId: 4, chapter: 30, verse: 3),
          ),
          (
            VerseRef(bookId: 9, chapter: 23, verse: 29),
            VerseRef(bookId: 9, chapter: 24, verse: 1),
          ),
          (
            VerseRef(bookId: 9, chapter: 24, verse: 1),
            VerseRef(bookId: 9, chapter: 24, verse: 2),
          ),
          (
            VerseRef(bookId: 18, chapter: 40, verse: 1),
            VerseRef(bookId: 18, chapter: 39, verse: 31),
          ),
          (
            VerseRef(bookId: 18, chapter: 40, verse: 6),
            VerseRef(bookId: 18, chapter: 40, verse: 1),
          ),
          (
            VerseRef(bookId: 18, chapter: 41, verse: 1),
            VerseRef(bookId: 18, chapter: 40, verse: 20),
          ),
          (
            VerseRef(bookId: 18, chapter: 41, verse: 9),
            VerseRef(bookId: 18, chapter: 41, verse: 1),
          ),
          (
            VerseRef(bookId: 22, chapter: 6, verse: 13),
            VerseRef(bookId: 22, chapter: 7, verse: 1),
          ),
          (
            VerseRef(bookId: 27, chapter: 4, verse: 1),
            VerseRef(bookId: 27, chapter: 3, verse: 31),
          ),
          (
            VerseRef(bookId: 27, chapter: 4, verse: 4),
            VerseRef(bookId: 27, chapter: 4, verse: 1),
          ),
          (
            VerseRef(bookId: 32, chapter: 1, verse: 17),
            VerseRef(bookId: 32, chapter: 2, verse: 1),
          ),
          (
            VerseRef(bookId: 32, chapter: 2, verse: 1),
            VerseRef(bookId: 32, chapter: 2, verse: 2),
          ),
          (
            VerseRef(bookId: 45, chapter: 16, verse: 25),
            VerseRef(bookId: 45, chapter: 14, verse: 24),
          ),
          (
            VerseRef(bookId: 47, chapter: 13, verse: 14),
            VerseRef(bookId: 47, chapter: 13, verse: 13),
          ),
        ];

        for (final (nwtRef, synRef) in pairs) {
          expect(
            convertVerseReference(
              nwtRef,
              from: BibleTranslation.nwt,
              to: BibleTranslation.synodal,
            ),
            synRef,
            reason: '$nwtRef -> Synodal',
          );
          expect(
            convertVerseReference(
              synRef,
              from: BibleTranslation.synodal,
              to: BibleTranslation.nwt,
            ),
            nwtRef,
            reason: '$synRef -> NWT',
          );
        }
      },
    );
  });

  group('Synodal localization, QueryParser, and TSV parser', () {
    test('localizes books & parses Synodal references like 4 Цар 2:11', () {
      final nwtBooks = parseBooksCsv(
        File('assets/books.csv').readAsStringSync(),
      );
      final synBooks = localizeBooksForTranslation(
        nwtBooks,
        BibleTranslation.synodal,
      );

      final kings4 = synBooks.firstWhere((b) => b.id == 12);
      expect(kings4.name, '4 Царств');
      expect(kings4.abbr, '4 Цар');
      expect(kings4.code, '2ЦР');

      final psalms = synBooks.firstWhere((b) => b.id == 19);
      expect(psalms.name, 'Псалтирь');

      final parser = QueryParser(synBooks);
      final q1 = parser.parse('4 Цар 2:11');
      expect(q1, isA<ReferenceQuery>());
      expect((q1 as ReferenceQuery).book.id, 12);
      expect(q1.chapter, 2);
      expect(q1.verse, 11);

      final q2 = parser.parse('Псалтирь 82:19');
      expect(q2, isA<ReferenceQuery>());
      expect((q2 as ReferenceQuery).book.id, 19);
      expect(q2.chapter, 82);
      expect(q2.verse, 19);
    });

    test(
      'localizeMemoryCardForTranslation maps multi-verse card coordinates',
      () {
        const card = MemoryCard(
          id: '19_83_18',
          bookId: 19,
          chapter: 83,
          verses: <int>[18],
          topicIds: <MemoryTopicId>[MemoryTopicId.god],
          truthNumbers: <int>[10],
          truthSummaries: <String>['У Бога есть имя'],
        );

        final mapped = localizeMemoryCardForTranslation(
          card,
          BibleTranslation.synodal,
        );
        expect(mapped.id, '19_83_18');
        expect(mapped.chapter, 82);
        expect(mapped.verses, <int>[19]);
      },
    );

    test('parseSynodalTsv parses TSV rows and normalizes search text', () {
      final verses = parseSynodalTsv(
        '1\t1\t1\tВ начале сотворил Бог небо и землю.\n'
        '19\t82\t19\tи да познают, что Ты, Которому одному имя Господь.\r\n',
      );
      expect(verses, hasLength(2));
      expect(verses[0].bookId, 1);
      expect(verses[0].textNorm, 'в начале сотворил бог небо и землю');
      expect(verses[1].chapter, 82);
      expect(verses[1].verse, 19);
    });
  });
}
