import 'dart:convert';

import 'book_abbreviations.dart';
import 'bookmarks_controller.dart';
import 'models/bible_translation.dart';
import 'models/bible_record.dart';
import 'models/book.dart';
import 'models/bookmark.dart';
import 'models/verse_highlight.dart';

/// Output serialization format for exporting personal notes and highlights.
enum StudyExportFormat { markdown, json }

/// Composite key identifying a single verse.
typedef VerseKey = ({int bookId, int chapter, int verse});

/// Snapshot of user study annotations prepared for Markdown/JSON export.
class StudyExportData {
  /// Creates a [StudyExportData].
  const StudyExportData({
    required this.booksById,
    required this.bookmarks,
    required this.highlights,
    required this.verseTextsByKey,
    required this.exportedAt,
    this.translation,
    this.records = const <BibleRecord>[],
  });

  /// Canonical books catalog indexed by ID.
  final Map<int, Book> booksById;

  /// Saved bookmarks (with or without personal notes).
  final List<Bookmark> bookmarks;

  /// Saved in-verse text highlights.
  final List<VerseHighlight> highlights;

  /// Imported verse texts indexed by `(bookId, chapter, verse)`.
  final Map<VerseKey, String> verseTextsByKey;

  /// Timestamp of the export.
  final DateTime exportedAt;

  /// Translation whose verse numbering the entries use. Written to JSON so
  /// that a restore can map them back (Synodal psalms are numbered apart).
  final BibleTranslation? translation;

  /// Free-form personal records (advanced notebook).
  final List<BibleRecord> records;
}

/// Formats [data] as a structured UTF-8 Markdown document.
String formatStudyExportMarkdown(StudyExportData data) {
  final buffer = StringBuffer()
    ..writeln('# Личные заметки и выделения')
    ..writeln()
    ..writeln('Экспортировано: ${_formatDateTime(data.exportedAt)}');

  final noteBookmarks = <Bookmark>[];
  final plainBookmarks = <Bookmark>[];
  for (final bookmark in data.bookmarks) {
    final normalizedNote = BookmarksController.normalizeNote(bookmark.note);
    if (normalizedNote != null) {
      noteBookmarks.add(bookmark.copyWith(note: normalizedNote));
    } else {
      plainBookmarks.add(bookmark);
    }
  }

  if (noteBookmarks.isEmpty &&
      data.highlights.isEmpty &&
      plainBookmarks.isEmpty &&
      data.records.isEmpty) {
    buffer
      ..writeln()
      ..writeln('Заметок, выделений и закладок пока нет.');
    return buffer.toString().trimRight();
  }

  if (noteBookmarks.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('## Заметки');
    for (final bookmark in noteBookmarks) {
      final book = data.booksById[bookmark.bookId];
      final abbr = book != null
          ? bookAbbreviationFor(book)
          : 'Кн.${bookmark.bookId}';
      final bookName = book?.name ?? 'Книга ${bookmark.bookId}';
      final ref = '$abbr ${bookmark.chapter}:${bookmark.verse}';
      final verseText =
          data.verseTextsByKey[(
            bookId: bookmark.bookId,
            chapter: bookmark.chapter,
            verse: bookmark.verse,
          )];

      buffer
        ..writeln()
        ..writeln('### $ref — $bookName');
      if (verseText != null && verseText.trim().isNotEmpty) {
        buffer.writeln('> ${verseText.trim()}');
      }
      buffer.writeln(bookmark.note!);
    }
  }

  if (data.records.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('## Записи');
    for (final record in data.records) {
      final title = record.title.trim().isEmpty
          ? 'Без названия'
          : record.title.trim();
      buffer
        ..writeln()
        ..writeln('### $title${record.pinned ? ' (закреплено)' : ''}');
      final meta = <String>[
        if (record.folder.trim().isNotEmpty) 'Папка: ${record.folder.trim()}',
        if (record.tags.isNotEmpty) 'Теги: ${record.tags.join(', ')}',
      ];
      if (meta.isNotEmpty) {
        buffer.writeln(meta.join(' · '));
      }
      buffer
        ..writeln()
        ..writeln(record.text);
    }
  }

  if (data.highlights.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('## Выделения внутри стихов')
      ..writeln();
    for (final highlight in data.highlights) {
      final book = data.booksById[highlight.bookId];
      final abbr = book != null
          ? bookAbbreviationFor(book)
          : 'Кн.${highlight.bookId}';
      final ref = '$abbr ${highlight.chapter}:${highlight.verse}';
      final verseText =
          data.verseTextsByKey[(
            bookId: highlight.bookId,
            chapter: highlight.chapter,
            verse: highlight.verse,
          )] ??
          '';
      final excerpt = highlight.extractExcerpt(verseText).trim();
      final displayExcerpt = excerpt.isNotEmpty
          ? '«$excerpt»'
          : '(символы ${highlight.startOffset}–${highlight.endOffset})';
      buffer.writeln(
        '- **$ref** (${highlight.color.labelRu}): $displayExcerpt',
      );
    }
  }

  if (plainBookmarks.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('## Закладки')
      ..writeln();
    for (final bookmark in plainBookmarks) {
      final book = data.booksById[bookmark.bookId];
      final abbr = book != null
          ? bookAbbreviationFor(book)
          : 'Кн.${bookmark.bookId}';
      final bookName = book?.name ?? 'Книга ${bookmark.bookId}';
      final ref = '$abbr ${bookmark.chapter}:${bookmark.verse}';
      buffer.writeln('- **$ref** — $bookName');
    }
  }

  return buffer.toString().trimRight();
}

/// Serializes [data] as indented JSON (`version: 1`).
String formatStudyExportJson(StudyExportData data) {
  final notesList = <Map<String, Object?>>[];
  final bookmarksList = <Map<String, Object?>>[];

  for (final bookmark in data.bookmarks) {
    final book = data.booksById[bookmark.bookId];
    final abbr = book != null
        ? bookAbbreviationFor(book)
        : 'Кн.${bookmark.bookId}';
    final normalizedNote = BookmarksController.normalizeNote(bookmark.note);
    final verseText =
        data.verseTextsByKey[(
          bookId: bookmark.bookId,
          chapter: bookmark.chapter,
          verse: bookmark.verse,
        )];

    if (normalizedNote != null) {
      notesList.add(<String, Object?>{
        'bookId': bookmark.bookId,
        'bookAbbr': abbr,
        if (book != null) 'bookName': book.name,
        'chapter': bookmark.chapter,
        'verse': bookmark.verse,
        'verseText': ?verseText,
        'note': normalizedNote,
        'createdAt': bookmark.createdAt,
      });
    } else {
      bookmarksList.add(<String, Object?>{
        'bookId': bookmark.bookId,
        'bookAbbr': abbr,
        if (book != null) 'bookName': book.name,
        'chapter': bookmark.chapter,
        'verse': bookmark.verse,
        'createdAt': bookmark.createdAt,
      });
    }
  }

  final highlightsList = <Map<String, Object?>>[];
  for (final highlight in data.highlights) {
    final book = data.booksById[highlight.bookId];
    final abbr = book != null
        ? bookAbbreviationFor(book)
        : 'Кн.${highlight.bookId}';
    final verseText =
        data.verseTextsByKey[(
          bookId: highlight.bookId,
          chapter: highlight.chapter,
          verse: highlight.verse,
        )] ??
        '';
    highlightsList.add(<String, Object?>{
      'bookId': highlight.bookId,
      'bookAbbr': abbr,
      if (book != null) 'bookName': book.name,
      'chapter': highlight.chapter,
      'verse': highlight.verse,
      'startOffset': highlight.startOffset,
      'endOffset': highlight.endOffset,
      'color': highlight.color.storageKey,
      'excerpt': highlight.extractExcerpt(verseText),
      'createdAt': highlight.createdAt,
    });
  }

  final recordsList = <Map<String, Object?>>[
    for (final record in data.records)
      <String, Object?>{
        'title': record.title,
        'text': record.text,
        'folder': record.folder,
        'tags': record.tags,
        'pinned': record.pinned,
        'createdAt': record.createdAt,
        'updatedAt': record.updatedAt,
      },
  ];

  final payload = <String, Object?>{
    'version': 1,
    'exportedAt': data.exportedAt.toUtc().toIso8601String(),
    if (data.translation != null) 'translation': data.translation!.id,
    'notes': notesList,
    'highlights': highlightsList,
    'bookmarks': bookmarksList,
    'records': recordsList,
  };

  return const JsonEncoder.withIndent('  ').convert(payload);
}

/// Builds a date-stamped filename for [format], e.g. `bible_notes_2026-12-04.md`.
String buildStudyExportFileName(StudyExportFormat format, DateTime now) {
  final yyyy = now.year.toString().padLeft(4, '0');
  final mm = now.month.toString().padLeft(2, '0');
  final dd = now.day.toString().padLeft(2, '0');
  final ext = switch (format) {
    StudyExportFormat.markdown => 'md',
    StudyExportFormat.json => 'json',
  };
  return 'bible_notes_$yyyy-$mm-$dd.$ext';
}

String _formatDateTime(DateTime dt) {
  final yyyy = dt.year.toString().padLeft(4, '0');
  final mm = dt.month.toString().padLeft(2, '0');
  final dd = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final min = dt.minute.toString().padLeft(2, '0');
  return '$yyyy-$mm-$dd $hh:$min';
}
