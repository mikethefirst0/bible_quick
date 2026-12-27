import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/search_query.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The desktop SQLite used by tests has no FTS4, so without a stand-in every
/// search test silently exercises only the LIKE fallback. An FTS5 table with
/// the same column names lets the indexed SQL run here.
Future<void> _installFts5StandIn(Database db) async {
  const fts = BibleDatabase.versesFtsTable;
  await db.execute('DROP TRIGGER IF EXISTS verses_ai');
  await db.execute('DROP TRIGGER IF EXISTS verses_ad');
  await db.execute('DROP TRIGGER IF EXISTS verses_au');
  await db.execute('DROP TABLE IF EXISTS $fts');
  await db.execute(
    'CREATE VIRTUAL TABLE $fts USING fts5(docid UNINDEXED, text_norm)',
  );
  await db.execute(
    'INSERT INTO $fts(docid, text_norm) '
    'SELECT rowid, text_norm FROM ${BibleDatabase.versesTable}',
  );
}

void main() {
  sqfliteFfiInit();

  late Database db;
  late BibleRepository repository;

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
    await repository.seedBooks(
      parseBooksCsv(File('assets/books.csv').readAsStringSync()),
    );
    const verses = <Verse>[
      Verse(bookId: 1, chapter: 1, verse: 1, text: 'Синтетическое сло́во.'),
      Verse(bookId: 40, chapter: 1, verse: 1, text: 'Слова примера.'),
      Verse(bookId: 40, chapter: 1, verse: 2, text: 'Другая строка.'),
    ];
    for (final translation in <BibleTranslation>[
      BibleTranslation.nwt,
      BibleTranslation.synodal,
    ]) {
      await repository.replaceTranslationVerses(translation, verses);
    }
    await _installFts5StandIn(db);
  });

  tearDown(() => db.close());

  test('indexed join keeps the FTS table as the outer loop', () async {
    // INNER JOIN lets SQLite re-run MATCH per verse on Android's FTS4.
    expect(BibleRepository.ftsVersesJoin, contains('CROSS JOIN'));

    final plan = await db.rawQuery(
      'EXPLAIN QUERY PLAN SELECT v.text FROM ${BibleRepository.ftsVersesJoin} '
      'WHERE ${BibleDatabase.versesFtsTable}.text_norm MATCH ? '
      'AND v.translation = ? AND v.book_id BETWEEN ? AND ?',
      <Object>['слов*', 'synodal', 1, 66],
    );
    final steps = plan.map((row) => '${row['detail']}').toList();
    expect(steps.first, contains(BibleDatabase.versesFtsTable));
    expect(steps.last, contains('INTEGER PRIMARY KEY'));
  });

  test('ranked search reads the index, translation and scope', () async {
    // Emptying the text_norm column makes the LIKE fallback return nothing,
    // so any hit below must come from the index.
    await db.execute("UPDATE ${BibleDatabase.versesTable} SET text_norm = ''");

    final query = CompiledSearchQuery.compile('слово')!;
    final all = await repository.searchVersesRanked(
      query,
      translation: BibleTranslation.synodal,
    );
    expect(all, hasLength(2));

    final greek = await repository.searchVersesRanked(
      query,
      translation: BibleTranslation.synodal,
      scope: SearchScope.newTestament,
    );
    expect(greek.single.verse.bookId, 40);
  });

  test('plain prefix search reads the index', () async {
    await db.execute("UPDATE ${BibleDatabase.versesTable} SET text_norm = ''");

    final hits = await repository.searchVerses(
      'слов',
      translation: BibleTranslation.synodal,
    );
    expect(hits, hasLength(2));
  });
}
