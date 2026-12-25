import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/search_query.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  for (final forceLike in <bool>[false, true]) {
    test('ranked search returns every match of a frequent word '
        '(forceLikeFallback: $forceLike)', () async {
      final db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      addTearDown(db.close);
      final repository = BibleRepository(db);
      await repository.seedBooks(
        parseBooksCsv(File('assets/books.csv').readAsStringSync()),
      );
      // 6000 matches: more than the former 5000-candidate cap.
      final verses = <Verse>[
        for (var chapter = 1; chapter <= 50; chapter++)
          for (var verse = 1; verse <= 120; verse++)
            Verse(
              bookId: 19,
              chapter: chapter,
              verse: verse,
              text: 'Слово Господа $chapter:$verse.',
            ),
      ];
      await repository.replaceTranslationVerses(
        BibleTranslation.synodal,
        verses,
      );

      final hits = await repository.searchVersesRanked(
        CompiledSearchQuery.compile('слово')!,
        translation: BibleTranslation.synodal,
        forceLikeFallback: forceLike,
      );

      expect(hits, hasLength(6000));
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
