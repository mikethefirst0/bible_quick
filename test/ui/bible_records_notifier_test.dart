import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/bible_record.dart';
import 'package:bib_go/ui/bible_records_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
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

  test('sorts initial records by last edit descending, then by id', () {
    const initial = <BibleRecord>[
      BibleRecord(id: 1, text: 'Старая', createdAt: 10, updatedAt: 100),
      BibleRecord(id: 2, text: 'Новее', createdAt: 10, updatedAt: 200),
      BibleRecord(id: 3, text: 'Ровесник', createdAt: 10, updatedAt: 200),
    ];
    final notifier = BibleRecordsNotifier(repository, initial);
    addTearDown(notifier.dispose);

    expect(notifier.value.map((record) => record.id), <int?>[3, 2, 1]);
    expect(
      () => notifier.value.add(
        const BibleRecord(id: 4, text: 'x', createdAt: 0, updatedAt: 0),
      ),
      throwsUnsupportedError,
    );
  });

  test('load, save, update and remove keep notifier state in sync', () async {
    await repository.addBibleRecord(
      text: 'Первая',
      createdAt: 1000,
      updatedAt: 1000,
    );
    await repository.addBibleRecord(
      text: 'Вторая',
      createdAt: 2000,
      updatedAt: 2000,
    );

    final notifier = BibleRecordsNotifier(repository);
    addTearDown(notifier.dispose);

    await notifier.load();
    expect(notifier.value.map((record) => record.text), <String>[
      'Вторая',
      'Первая',
    ]);

    final firstId = notifier.value.last.id!;
    final created = await notifier.save(text: 'Третья MF 6 33');
    expect(created.id, isNotNull);
    expect(created.text, 'Третья MF 6 33');
    expect(notifier.value.first.id, created.id);
    expect(notifier.value, hasLength(3));

    final updated = await notifier.save(
      id: firstId,
      text: 'Первая — обновлено',
    );
    expect(updated.id, firstId);
    expect(updated.text, 'Первая — обновлено');
    expect(updated.createdAt, 1000);
    expect(updated.updatedAt, greaterThanOrEqualTo(1000));
    expect(notifier.value.map((record) => record.id).toSet(), <int?>{
      firstId,
      2,
      created.id,
    });
    expect(notifier.value, hasLength(3));

    expect(await notifier.remove(firstId), isTrue);
    expect(notifier.value.any((record) => record.id == firstId), isFalse);
    expect(await notifier.remove(9999), isFalse);
    expect(notifier.value, hasLength(2));

    final persisted = await repository.listBibleRecords();
    expect(persisted, hasLength(2));
    expect(persisted.any((record) => record.id == firstId), isFalse);
  });

  test('pinned records first, metadata is saved and search delegates', () async {
    final first = await repository.addBibleRecord(
      text: 'Первая запись',
      title: 'Альфа',
      folder: 'Папка',
      tags: const <String>['тег'],
      createdAt: 1000,
      updatedAt: 3000,
    );
    final second = await repository.addBibleRecord(
      text: 'Вторая запись',
      title: 'Бета',
      createdAt: 2000,
      updatedAt: 2000,
    );

    final notifier = BibleRecordsNotifier(repository);
    addTearDown(notifier.dispose);
    await notifier.load();
    expect(notifier.value.map((r) => r.id), <int?>[first.id, second.id]);

    await notifier.setPinned(second.id!, true);
    expect(notifier.value.map((r) => r.id), <int?>[second.id, first.id]);
    expect(notifier.value.first.pinned, isTrue);

    final saved = await notifier.save(
      text: 'Обновлённая запись',
      title: 'Гамма',
      folder: 'Другая',
      tags: const <String>['новый'],
    );
    expect(saved.title, 'Гамма');
    expect(saved.folder, 'Другая');
    expect(saved.tags, <String>['новый']);
    expect(
      notifier.value.map((r) => r.id),
      <int?>[second.id, saved.id, first.id],
    );

    final results = await notifier.search('гамма');
    expect(results.map((r) => r.id), <int?>[saved.id]);

    await notifier.setPinned(second.id!, false);
    expect(notifier.value.map((r) => r.id), <int?>[saved.id, first.id, second.id]);
  });

  test('save of a missing record throws StateError', () async {
    final notifier = BibleRecordsNotifier(repository);
    addTearDown(notifier.dispose);

    await expectLater(
      notifier.save(id: 9999, text: 'Нет такой записи'),
      throwsA(isA<StateError>()),
    );
    expect(notifier.value, isEmpty);
  });
}
