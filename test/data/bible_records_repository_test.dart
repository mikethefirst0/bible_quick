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
