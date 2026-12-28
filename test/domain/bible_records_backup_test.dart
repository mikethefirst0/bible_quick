import 'dart:convert';
import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/bible_record.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/study_notes_exporter.dart';
import 'package:bib_go/domain/study_notes_importer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  final booksById = <int, dynamic>{
    for (final book in books) book.id: book,
  };

  const record = BibleRecord(
    title: 'Утреннее чтение',
    text: '# Заголовок\nТекст MF 6 33',
    folder: 'Личное',
    tags: <String>['молитва', 'утро'],
    pinned: true,
    createdAt: 1000,
    updatedAt: 2000,
  );

  test('exports records to JSON and Markdown alongside study data', () {
    final data = StudyExportData(
      booksById: booksById.cast(),
      bookmarks: const [],
      highlights: const [],
      verseTextsByKey: const {},
      exportedAt: DateTime(2026, 12, 27, 10, 30),
      records: const <BibleRecord>[record],
    );

    final json = jsonDecode(formatStudyExportJson(data)) as Map<String, Object?>;
    expect(json['version'], 1);
    final records = json['records']! as List<Object?>;
    expect(records, hasLength(1));
    final encoded = records.single! as Map<String, Object?>;
    expect(encoded['title'], 'Утреннее чтение');
    expect(encoded['text'], record.text);
    expect(encoded['folder'], 'Личное');
    expect(encoded['tags'], <String>['молитва', 'утро']);
    expect(encoded['pinned'], isTrue);
    expect(encoded['createdAt'], 1000);
    expect(encoded['updatedAt'], 2000);

    final markdown = formatStudyExportMarkdown(data);
    expect(markdown, contains('## Записи'));
    expect(markdown, contains('### Утреннее чтение (закреплено)'));
    expect(markdown, contains('Папка: Личное · Теги: молитва, утро'));
    expect(markdown, contains(record.text));
    expect(markdown, isNot(contains('пока нет')));
  });

  test('round-trips records through backup import and dedupes on restore', () {
    final data = StudyExportData(
      booksById: booksById.cast(),
      bookmarks: const [],
      highlights: const [],
      verseTextsByKey: const {},
      exportedAt: DateTime(2026, 12, 27),
      records: const <BibleRecord>[record],
    );
    final raw = formatStudyExportJson(data);

    final backup = parseStudyBackupJson(raw);
    expect(backup.records, hasLength(1));
    expect(backup.records.single.title, record.title);
    expect(backup.records.single.folder, record.folder);
    expect(backup.records.single.tags, record.tags);
    expect(backup.records.single.pinned, isTrue);
    expect(backup.records.single.createdAt, 1000);

    final fresh = planStudyRestore(
      backup,
      translation: BibleTranslation.nwt,
      existingBookmarks: const [],
      existingHighlights: const [],
    );
    expect(fresh.records, hasLength(1));
    expect(fresh.skipped, 0);

    final repeat = planStudyRestore(
      backup,
      translation: BibleTranslation.nwt,
      existingBookmarks: const [],
      existingHighlights: const [],
      existingRecords: backup.records,
    );
    expect(repeat.records, isEmpty);
    expect(repeat.skipped, 1);
  });

  test('import skips malformed record entries and keeps valid ones', () {
    final raw = jsonEncode(<String, Object?>{
      'version': 1,
      'notes': <Object?>[],
      'highlights': <Object?>[],
      'bookmarks': <Object?>[],
      'records': <Object?>[
        <String, Object?>{'text': '  '},
        <String, Object?>{'title': 'Без текста'},
        <String, Object?>{
          'text': 'Валидная запись',
          'tags': 'тег1, тег2, тег1',
          'pinned': 1,
        },
      ],
    });

    final backup = parseStudyBackupJson(raw);
    expect(backup.records, hasLength(1));
    expect(backup.records.single.text, 'Валидная запись');
    expect(backup.records.single.tags, <String>['тег1', 'тег2']);
    expect(backup.records.single.pinned, isTrue);
    expect(backup.records.single.updatedAt, backup.records.single.createdAt);
  });
}
