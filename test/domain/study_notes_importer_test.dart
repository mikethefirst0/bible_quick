import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/bookmark.dart';
import 'package:bib_go/domain/models/verse_highlight.dart';
import 'package:bib_go/domain/study_notes_exporter.dart';
import 'package:bib_go/domain/study_notes_importer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  final booksById = {for (final b in books) b.id: b};

  const note = Bookmark(
    bookId: 40,
    chapter: 6,
    verse: 33,
    note: 'Искать прежде Царство',
    createdAt: 1000,
  );
  const plain = Bookmark(bookId: 43, chapter: 3, verse: 16, createdAt: 2000);
  const highlight = VerseHighlight(
    bookId: 40,
    chapter: 6,
    verse: 33,
    startOffset: 7,
    endOffset: 13,
    color: HighlightColor.blue,
    createdAt: 3000,
  );

  String export({BibleTranslation? translation}) => formatStudyExportJson(
    StudyExportData(
      booksById: booksById,
      bookmarks: const <Bookmark>[note, plain],
      highlights: const <VerseHighlight>[highlight],
      verseTextsByKey: const <VerseKey, String>{},
      exportedAt: DateTime.utc(2026, 12, 25),
      translation: translation,
    ),
  );

  test('an export is read back with notes, dates, colours and translation', () {
    final backup = parseStudyBackupJson(
      export(translation: BibleTranslation.nwt),
    );
    expect(backup.translationId, 'nwt');
    expect(backup.bookmarks, hasLength(2));
    final restoredNote = backup.bookmarks.firstWhere((b) => b.note != null);
    expect(restoredNote.bookId, 40);
    expect(restoredNote.note, 'Искать прежде Царство');
    expect(restoredNote.createdAt, 1000);
    final h = backup.highlights.single;
    expect(h.startOffset, 7);
    expect(h.endOffset, 13);
    expect(h.color, HighlightColor.blue);
    expect(h.createdAt, 3000);

    expect(parseStudyBackupJson(export()).translationId, isNull);
  });

  test('other files are refused with a message, broken entries skipped', () {
    expect(
      () => parseStudyBackupJson('просто текст'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          'Это не файл экспорта в формате JSON',
        ),
      ),
    );
    expect(() => parseStudyBackupJson('[1, 2]'), throwsFormatException);
    expect(() => parseStudyBackupJson('{"version": 2}'), throwsFormatException);
    expect(
      () => parseStudyBackupJson('{"version": 1, "other": []}'),
      throwsFormatException,
    );

    final backup = parseStudyBackupJson('''
      {"version": 1,
       "bookmarks": [
         {"bookId": 43, "chapter": 3, "verse": 16, "createdAt": 5},
         {"bookId": 99, "chapter": 1, "verse": 1},
         {"bookId": 43, "chapter": "x", "verse": 1},
         "мусор"],
       "highlights": [
         {"bookId": 43, "chapter": 3, "verse": 16,
          "startOffset": 9, "endOffset": 4, "color": "blue"}]}''');
    expect(backup.bookmarks.single.verse, 16);
    expect(backup.highlights, isEmpty);
  });

  test('restore only adds what is missing and never changes a note', () {
    final backup = parseStudyBackupJson(
      export(translation: BibleTranslation.nwt),
    );

    final fresh = planStudyRestore(
      backup,
      translation: BibleTranslation.nwt,
      existingBookmarks: const <Bookmark>[],
      existingHighlights: const <VerseHighlight>[],
    );
    expect(fresh.bookmarks, hasLength(2));
    expect(fresh.highlights, hasLength(1));
    expect(fresh.skipped, 0);

    final merged = planStudyRestore(
      backup,
      translation: BibleTranslation.nwt,
      existingBookmarks: const <Bookmark>[
        // Own note stays as it is.
        Bookmark(
          bookId: 40,
          chapter: 6,
          verse: 33,
          note: 'Моя новая заметка',
          createdAt: 9000,
        ),
      ],
      existingHighlights: const <VerseHighlight>[highlight],
    );
    expect(merged.bookmarks.single.bookId, 43);
    expect(merged.highlights, isEmpty);
    expect(merged.skipped, 2);

    // A bookmark without a note receives the note and keeps its date.
    final filled = planStudyRestore(
      backup,
      translation: BibleTranslation.nwt,
      existingBookmarks: const <Bookmark>[
        Bookmark(bookId: 40, chapter: 6, verse: 33, createdAt: 9000),
        plain,
      ],
      existingHighlights: const <VerseHighlight>[],
    );
    expect(filled.bookmarks.single.note, 'Искать прежде Царство');
    expect(filled.bookmarks.single.createdAt, 9000);
    expect(filled.skipped, 1);
  });

  test('a Synodal export is mapped back to canonical numbering', () {
    final backup = parseStudyBackupJson('''
      {"version": 1, "translation": "synodal",
       "bookmarks": [
         {"bookId": 19, "chapter": 82, "verse": 19, "createdAt": 5},
         {"bookId": 19, "chapter": 82, "verse": 19, "createdAt": 6}],
       "highlights": []}''');
    final plan = planStudyRestore(
      backup,
      translation: BibleTranslation.synodal,
      existingBookmarks: const <Bookmark>[],
      existingHighlights: const <VerseHighlight>[],
    );
    expect(plan.bookmarks.single.chapter, 83);
    expect(plan.bookmarks.single.verse, 18);
    expect(plan.skipped, 1, reason: 'the repeated entry of the file');
  });
}
