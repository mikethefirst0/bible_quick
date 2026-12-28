import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

  test('adds, orders, updates and deletes personal Bible records', () async {
    final first = await repository.addBibleRecord(
      text: 'Первая запись',
      createdAt: 1000,
      updatedAt: 1000,
    );
    final second = await repository.addBibleRecord(
      text: 'Вторая запись',
      createdAt: 2000,
      updatedAt: 2000,
    );

    expect(first.id, isNotNull);
    expect(second.id, isNotNull);
    expect(first.createdAt, 1000);
    expect(first.updatedAt, 1000);

    var records = await repository.listBibleRecords();
    expect(records.map((record) => record.id), <int?>[second.id, first.id]);

    final updated = await repository.updateBibleRecord(
      id: first.id!,
      text: 'Первая запись обновлена',
      updatedAt: 3000,
    );
    expect(updated, isNotNull);
    expect(updated!.text, 'Первая запись обновлена');
    expect(updated.createdAt, 1000);
    expect(updated.updatedAt, 3000);

    records = await repository.listBibleRecords();
    expect(records.map((record) => record.id), <int?>[first.id, second.id]);
    expect(records.first.text, 'Первая запись обновлена');

    expect(
      await repository.updateBibleRecord(id: 9999, text: 'Нет такой записи'),
      isNull,
    );
    expect(await repository.deleteBibleRecord(first.id!), isTrue);
    expect(await repository.deleteBibleRecord(first.id!), isFalse);
    expect(await repository.listBibleRecords(), <Object?>[second]);
  });

  test('stores notebook metadata, pinning and searches by prefix', () async {
    final first = await repository.addBibleRecord(
      text: 'Утренняя молитва о мире',
      title: 'Утро',
      folder: 'Личное',
      tags: <String>['молитва', 'мир'],
      createdAt: 1000,
      updatedAt: 1000,
    );
    final second = await repository.addBibleRecord(
      text: 'Вечернее чтение',
      title: 'Вечер',
      folder: 'Учёба',
      tags: <String>['план'],
      createdAt: 2000,
      updatedAt: 2000,
    );

    expect(first.title, 'Утро');
    expect(first.folder, 'Личное');
    expect(first.tags, <String>['молитва', 'мир']);
    expect(first.pinned, isFalse);

    var found = await repository.searchBibleRecords(
      'утр',
      forceLikeFallback: true,
    );
    expect(found.map((r) => r.id), <int?>[first.id]);

    found = await repository.searchBibleRecords(
      'учеба',
      forceLikeFallback: true,
    );
    expect(found.map((r) => r.id), <int?>[second.id]);

    found = await repository.searchBibleRecords(
      'молитва',
      forceLikeFallback: true,
    );
    expect(found.map((r) => r.id), <int?>[first.id]);

    found = await repository.searchBibleRecords(
      'вечер план',
      forceLikeFallback: true,
    );
    expect(found.map((r) => r.id), <int?>[second.id]);

    final updated = await repository.updateBibleRecord(
      id: first.id!,
      text: 'Утренняя молитва обновлена',
      title: 'Рассвет',
      folder: '',
      tags: const <String>[],
      updatedAt: 3000,
    );
    expect(updated, isNotNull);
    expect(updated!.title, 'Рассвет');
    expect(updated.folder, '');
    expect(updated.tags, isEmpty);
    expect(updated.pinned, isFalse);

    final preserved = await repository.updateBibleRecord(
      id: second.id!,
      text: 'Вечернее чтение главы',
      updatedAt: 4000,
    );
    expect(preserved!.title, 'Вечер');
    expect(preserved.folder, 'Учёба');
    expect(preserved.tags, <String>['план']);

    final pinned = await repository.setBibleRecordPinned(
      id: first.id!,
      pinned: true,
    );
    expect(pinned!.pinned, isTrue);
    expect(pinned.updatedAt, 3000);

    found = await repository.searchBibleRecords(
      'рассвет',
      forceLikeFallback: true,
    );
    expect(found.map((r) => r.id), <int?>[first.id]);
    found = await repository.searchBibleRecords(
      'вечернее',
      forceLikeFallback: true,
    );
    expect(found.map((r) => r.id), <int?>[second.id]);

    final listed = await repository.listBibleRecords();
    expect(listed.map((r) => r.id), <int?>[first.id, second.id]);

    final unpinned = await repository.setBibleRecordPinned(
      id: first.id!,
      pinned: false,
    );
    expect(unpinned!.pinned, isFalse);
    final afterUnpin = await repository.listBibleRecords();
    expect(afterUnpin.map((r) => r.id), <int?>[second.id, first.id]);
    expect(await repository.setBibleRecordPinned(id: 9999, pinned: true), isNull);
    expect(await repository.searchBibleRecords('  '), hasLength(2));
  });

  test('onUpgrade v12 -> v13 adds notebook columns and backfills index',
      () async {
    final tempDir = Directory.systemTemp.createTempSync('bible_quick_v12_');
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });
    final dbPath = p.join(tempDir.path, 'legacy_v12.db');

    final v12Db = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 12,
        onCreate: (database, _) async {
          await BibleDatabase.createSchema(database);
          await database.execute(
            'DROP TABLE ${BibleDatabase.bibleRecordsTable}',
          );
          await database.execute('''
            CREATE TABLE ${BibleDatabase.bibleRecordsTable} (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              text TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL
            )
          ''');
        },
      ),
    );
    await v12Db.insert(BibleDatabase.bibleRecordsTable, <String, Object?>{
      'text': 'Старая запись про надежду',
      'created_at': 1500,
      'updated_at': 2500,
    });
    await v12Db.close();

    final upgradedDb = await BibleDatabase.open(
      factory: databaseFactoryFfi,
      path: dbPath,
    );
    addTearDown(() async {
      await upgradedDb.close();
    });

    expect(await upgradedDb.getVersion(), BibleDatabase.schemaVersion);
    final upgradedRepo = BibleRepository(upgradedDb);
    final records = await upgradedRepo.listBibleRecords();
    expect(records, hasLength(1));
    expect(records.single.title, '');
    expect(records.single.folder, '');
    expect(records.single.tags, isEmpty);
    expect(records.single.pinned, isFalse);
    expect(records.single.createdAt, 1500);
    expect(records.single.updatedAt, 2500);

    final found = await upgradedRepo.searchBibleRecords(
      'надежд',
      forceLikeFallback: true,
    );
    expect(found.map((r) => r.id), <int?>[records.single.id]);

    final updated = await upgradedRepo.updateBibleRecord(
      id: records.single.id!,
      text: 'Старая запись про надежду',
      title: 'Надежда',
      folder: 'Личное',
      tags: const <String>['вера'],
      updatedAt: 2600,
    );
    expect(updated!.title, 'Надежда');
    expect(updated.tags, <String>['вера']);
    final searched = await upgradedRepo.searchBibleRecords(
      'вера',
      forceLikeFallback: true,
    );
    expect(searched.map((r) => r.id), <int?>[records.single.id]);
  });

  test(
    'onUpgrade v11 -> v12 adds bible_records and preserves footnotes',
    () async {
      final tempDir = Directory.systemTemp.createTempSync('bible_quick_v11_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });
      final dbPath = p.join(tempDir.path, 'legacy.db');

      final v11Db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 11,
          onCreate: (database, _) async {
            await BibleDatabase.createSchema(database);
            await database.execute(
              'DROP TABLE ${BibleDatabase.bibleRecordsTable}',
            );
          },
        ),
      );
      await v11Db.insert(BibleDatabase.footnotesTable, <String, Object?>{
        'translation': 'nwt',
        'book_id': 40,
        'chapter': 6,
        'verse': 33,
        'note_number': 1,
        'label': 'Мф 6:33',
        'text': 'Preserved note.',
        'offset': 2,
      });
      await v11Db.close();

      final upgradedDb = await BibleDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
      );
      addTearDown(() async {
        await upgradedDb.close();
      });

      expect(await upgradedDb.getVersion(), BibleDatabase.schemaVersion);
      final recordTables = await upgradedDb.query(
        'sqlite_master',
        columns: <String>['name'],
        where: 'type = ? AND name = ?',
        whereArgs: <Object>['table', BibleDatabase.bibleRecordsTable],
      );
      expect(recordTables, hasLength(1));

      final upgradedRepo = BibleRepository(upgradedDb);
      expect(
        (await upgradedRepo.getChapterFootnotes(40, 6)).single.text,
        'Preserved note.',
      );
      final saved = await upgradedRepo.addBibleRecord(
        text: 'Запись после миграции',
        createdAt: 5,
        updatedAt: 5,
      );
      expect(saved.id, 1);
      final records = await upgradedRepo.listBibleRecords();
      expect(records.single.text, 'Запись после миграции');
    },
  );
}
