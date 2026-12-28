import 'package:bib_go/domain/bible_record_query.dart';
import 'package:bib_go/domain/models/bible_record.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const records = <BibleRecord>[
    BibleRecord(
      id: 1,
      title: 'Яблоко',
      text: '# Заголовок\nТекст',
      folder: 'Личное',
      tags: <String>['молитва'],
      createdAt: 100,
      updatedAt: 300,
    ),
    BibleRecord(
      id: 2,
      title: 'Буква',
      text: 'Другой текст',
      folder: 'Учёба',
      tags: <String>['план', 'Молитва'],
      pinned: true,
      createdAt: 200,
      updatedAt: 100,
    ),
    BibleRecord(
      id: 3,
      title: '',
      text: '- Первый пункт',
      folder: '',
      tags: <String>[],
      createdAt: 300,
      updatedAt: 200,
    ),
  ];

  test('parseTags trims, drops empty and deduplicates case-insensitively', () {
    expect(
      BibleRecord.parseTags(' молитва, План,, молитва ,  '),
      <String>['молитва', 'План'],
    );
    expect(BibleRecord.parseTags(' , '), isEmpty);
  });

  test('model exposes searchable text and readable sort title', () {
    expect(records[0].searchableText, contains('Яблоко'));
    expect(records[0].searchableText, contains('Личное'));
    expect(records[0].searchableText, contains('молитва'));
    expect(records[2].sortTitle, 'Первый пункт');
  });

  test('organize sorts pinned first and supports updated, created, title', () {
    expect(
      organizeBibleRecords(records).map((r) => r.id),
      <int?>[2, 1, 3],
    );
    expect(
      organizeBibleRecords(
        records,
        sort: BibleRecordSort.created,
      ).map((r) => r.id),
      <int?>[2, 3, 1],
    );
    expect(
      organizeBibleRecords(
        records,
        sort: BibleRecordSort.title,
      ).map((r) => r.id),
      <int?>[2, 3, 1],
    );
  });

  test('filters by folder and tag and collects distinct values', () {
    expect(
      organizeBibleRecords(
        records,
        filter: const BibleRecordFilter.folder('личное'),
      ).map((r) => r.id),
      <int?>[1],
    );
    expect(
      organizeBibleRecords(
        records,
        filter: const BibleRecordFilter.tag('МОЛИТВА'),
      ).map((r) => r.id),
      <int?>[2, 1],
    );
    expect(bibleRecordFolders(records), <String>['Личное', 'Учёба']);
    expect(bibleRecordTags(records), <String>['молитва', 'план']);
  });
}
