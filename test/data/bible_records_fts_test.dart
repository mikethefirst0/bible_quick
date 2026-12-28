import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The desktop SQLite used by tests has no FTS4, so without a stand-in every
/// record search silently exercises only the LIKE fallback. An FTS5 table
/// with the same column names lets the indexed SQL and the synchronization
/// triggers run here.
Future<void> _installRecordsFts5StandIn(Database db) async {
  const fts = BibleDatabase.bibleRecordsFtsTable;
  await db.execute('DROP TRIGGER IF EXISTS bible_records_ai');
  await db.execute('DROP TRIGGER IF EXISTS bible_records_ad');
  await db.execute('DROP TRIGGER IF EXISTS bible_records_au');
  await db.execute('DROP TABLE IF EXISTS $fts');
  await db.execute(
    'CREATE VIRTUAL TABLE $fts USING fts5(docid UNINDEXED, text_norm)',
  );
  await db.execute(
    'INSERT INTO $fts(docid, text_norm) '
    'SELECT rowid, text_norm FROM ${BibleDatabase.bibleRecordsTable}',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Database db;
  late BibleRepository repository;

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('records FTS join keeps the index as the outer loop', () async {
    // INNER JOIN or an aliased FTS table breaks the indexed path on Android.
    expect(BibleRepository.recordsFtsJoin, contains('CROSS JOIN'));
    expect(
      BibleRepository.recordsFtsJoin,
      isNot(contains('${BibleDatabase.bibleRecordsFtsTable} f')),
    );

    await _installRecordsFts5StandIn(db);
    final plan = await db.rawQuery(
      'EXPLAIN QUERY PLAN SELECT r.* FROM ${BibleRepository.recordsFtsJoin} '
      'WHERE ${BibleDatabase.bibleRecordsFtsTable}.text_norm MATCH ?',
      <Object>['надежд*'],
    );
    final steps = plan.map((row) => '${row['detail']}').toList();
    expect(steps.first, contains(BibleDatabase.bibleRecordsFtsTable));
  });

  test('record search reads the FTS index and keeps pinned first', () async {
    final older = await repository.addBibleRecord(
      text: 'Утренняя молитва о надежде',
      title: 'Надежда утром',
      createdAt: 1000,
      updatedAt: 1000,
    );
    final newer = await repository.addBibleRecord(
      text: 'Вечернее чтение про надежду',
      createdAt: 2000,
      updatedAt: 2000,
    );
    await repository.addBibleRecord(
      text: 'Запись о другом',
      createdAt: 3000,
      updatedAt: 3000,
    );

    await _installRecordsFts5StandIn(db);
    // Empty the indexed column so the LIKE fallback returns nothing: any hit
    // below must come from the FTS index.
    await db.execute(
      "UPDATE ${BibleDatabase.bibleRecordsTable} SET text_norm = ''",
    );
    expect(await repository.isRecordsFts4Available(), isTrue);

    var found = await repository.searchBibleRecords('надежд');
    expect(found.map((r) => r.id), <int?>[newer.id, older.id]);

    await repository.setBibleRecordPinned(id: older.id!, pinned: true);
    found = await repository.searchBibleRecords('надежд');
    expect(found.map((r) => r.id), <int?>[older.id, newer.id]);

    expect(await repository.searchBibleRecords('псалом'), isEmpty);
  });

  test('record FTS triggers stay in sync on insert, update and delete',
      () async {
    await _installRecordsFts5StandIn(db);
    expect(await BibleDatabase.ensureRecordsFts4Schema(db), isTrue);
    expect(await repository.isRecordsFts4Available(), isTrue);

    final saved = await repository.addBibleRecord(
      text: 'Размышление о вере',
      title: 'Утро',
      folder: 'Личное',
      tags: <String>['вера'],
      createdAt: 1000,
      updatedAt: 1000,
    );

    var found = await repository.searchBibleRecords('утро');
    expect(found.map((r) => r.id), <int?>[saved.id]);
    found = await repository.searchBibleRecords('вер');
    expect(found.map((r) => r.id), <int?>[saved.id]);

    await repository.updateBibleRecord(
      id: saved.id!,
      text: 'Размышление о вере',
      title: 'Рассвет',
      updatedAt: 2000,
    );
    expect(await repository.searchBibleRecords('утро'), isEmpty);
    found = await repository.searchBibleRecords('рассвет');
    expect(found.map((r) => r.id), <int?>[saved.id]);

    // Pinning must not touch the index.
    await repository.setBibleRecordPinned(id: saved.id!, pinned: true);
    found = await repository.searchBibleRecords('вере');
    expect(found.map((r) => r.id), <int?>[saved.id]);

    expect(await repository.deleteBibleRecord(saved.id!), isTrue);
    expect(await repository.searchBibleRecords('вера'), isEmpty);
    expect(await repository.searchBibleRecords('рассвет'), isEmpty);
  });
}
