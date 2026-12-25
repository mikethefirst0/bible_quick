import 'dart:convert';

import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/bookmark.dart';
import 'package:bib_go/domain/models/verse_highlight.dart';
import 'package:bib_go/domain/study_notes_exporter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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

  final sampleData = StudyExportData(
    booksById: const <int, Book>{40: matthew, 46: cor1},
    bookmarks: const <Bookmark>[
      Bookmark(
        id: 1,
        bookId: 40,
        chapter: 6,
        verse: 33,
        note: 'Личная заметка к синтетическому стиху.',
        createdAt: 1700000001000,
      ),
      Bookmark(
        id: 2,
        bookId: 46,
        chapter: 13,
        verse: 4,
        note: '   ',
        createdAt: 1700000002000,
      ),
    ],
    highlights: const <VerseHighlight>[
      VerseHighlight(
        id: 10,
        bookId: 40,
        chapter: 6,
        verse: 33,
        startOffset: 0,
        endOffset: 13,
        color: HighlightColor.green,
        createdAt: 1700000003000,
      ),
    ],
    verseTextsByKey: const <VerseKey, String>{
      (bookId: 40, chapter: 6, verse: 33): 'Синтетический текст стиха 33.',
    },
    exportedAt: DateTime.utc(2026, 12, 4, 15, 30),
  );

  group('StudyNotesExporter', () {
    test('formats Markdown with notes, highlights, and plain bookmarks', () {
      final md = formatStudyExportMarkdown(sampleData);

      expect(md, contains('# Личные заметки и выделения'));
      expect(md, contains('## Заметки'));
      expect(md, contains('### Мф 6:33 — Матфея'));
      expect(md, contains('> Синтетический текст стиха 33.'));
      expect(md, contains('Личная заметка к синтетическому стиху.'));
      expect(md, contains('## Выделения внутри стихов'));
      expect(md, contains('**Мф 6:33** (Зелёный): «Синтетический»'));
      expect(md, contains('## Закладки'));
      expect(md, contains('**1 Кор 13:4** — 1 Коринфянам'));
    });

    test('formats empty export cleanly without empty section headers', () {
      final md = formatStudyExportMarkdown(
        StudyExportData(
          booksById: const <int, Book>{40: matthew},
          bookmarks: const <Bookmark>[],
          highlights: const <VerseHighlight>[],
          verseTextsByKey: const <VerseKey, String>{},
          exportedAt: DateTime.utc(2026, 12, 4, 15, 30),
        ),
      );
      expect(md, contains('Заметок, выделений и закладок пока нет.'));
      expect(md, isNot(contains('## Заметки')));
    });

    test('formats valid indented JSON and date-stamped filenames', () {
      final rawJson = formatStudyExportJson(sampleData);
      final decoded = jsonDecode(rawJson) as Map<String, Object?>;

      expect(decoded['version'], 1);
      final notes = decoded['notes']! as List<Object?>;
      expect(notes, hasLength(1));
      final firstNote = notes.first! as Map<String, Object?>;
      expect(firstNote['bookAbbr'], 'Мф');
      expect(firstNote['note'], 'Личная заметка к синтетическому стиху.');

      final highlights = decoded['highlights']! as List<Object?>;
      expect(highlights, hasLength(1));
      final firstHighlight = highlights.first! as Map<String, Object?>;
      expect(firstHighlight['color'], 'green');
      expect(firstHighlight['excerpt'], 'Синтетический');

      final bookmarks = decoded['bookmarks']! as List<Object?>;
      expect(bookmarks, hasLength(1));

      expect(
        buildStudyExportFileName(
          StudyExportFormat.markdown,
          DateTime(2026, 12, 4),
        ),
        'bible_notes_2026-12-04.md',
      );
      expect(
        buildStudyExportFileName(StudyExportFormat.json, DateTime(2026, 12, 4)),
        'bible_notes_2026-12-04.json',
      );
    });
  });
}
