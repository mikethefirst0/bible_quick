import 'dart:convert';

import 'bookmarks_controller.dart';
import 'models/bible_record.dart';
import 'models/bible_translation.dart';
import 'models/bookmark.dart';
import 'models/verse_highlight.dart';
import 'versification_mapper.dart';

/// Contents of a JSON file written by `formatStudyExportJson`.
class StudyBackup {
  /// Creates a [StudyBackup].
  const StudyBackup({
    required this.bookmarks,
    required this.highlights,
    this.translationId,
    this.records = const <BibleRecord>[],
  });

  /// Bookmarks and notes, in the verse numbering of the export translation.
  final List<Bookmark> bookmarks;

  /// In-verse highlights of the export translation.
  final List<VerseHighlight> highlights;

  /// `BibleTranslation.id` the export was made in; `null` in files written
  /// before the field existed.
  final String? translationId;

  /// Free-form personal records included in the backup.
  final List<BibleRecord> records;
}

/// What a restore is going to write.
typedef StudyRestorePlan = ({
  List<Bookmark> bookmarks,
  List<VerseHighlight> highlights,
  List<BibleRecord> records,
  int skipped,
});

int? _int(Object? value) => value is int ? value : null;

/// Parses a JSON export. Throws a [FormatException] with a message for the
/// user when [raw] is not such a file; broken entries inside it are skipped.
StudyBackup parseStudyBackupJson(String raw) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    throw const FormatException('Это не файл экспорта в формате JSON');
  }
  if (decoded is! Map<String, Object?> ||
      _int(decoded['version']) != 1 ||
      (decoded['notes'] is! List &&
          decoded['bookmarks'] is! List &&
          decoded['highlights'] is! List &&
          decoded['records'] is! List)) {
    throw const FormatException(
      'В файле нет закладок, заметок и выделений этого приложения',
    );
  }
  final now = DateTime.now().millisecondsSinceEpoch;

  ({int bookId, int chapter, int verse})? coordinate(Object? entry) {
    if (entry is! Map) return null;
    final bookId = _int(entry['bookId']);
    final chapter = _int(entry['chapter']);
    final verse = _int(entry['verse']);
    if (bookId == null || chapter == null || verse == null) return null;
    if (bookId < 1 || bookId > 66 || chapter < 1 || verse < 1) return null;
    return (bookId: bookId, chapter: chapter, verse: verse);
  }

  final bookmarks = <Bookmark>[];
  for (final key in const <String>['notes', 'bookmarks']) {
    final list = decoded[key];
    if (list is! List) continue;
    for (final entry in list) {
      final at = coordinate(entry);
      if (at == null) continue;
      final map = entry as Map;
      final note = map['note'];
      bookmarks.add(
        Bookmark(
          bookId: at.bookId,
          chapter: at.chapter,
          verse: at.verse,
          note: BookmarksController.normalizeNote(note is String ? note : null),
          createdAt: _int(map['createdAt']) ?? now,
        ),
      );
    }
  }

  final highlights = <VerseHighlight>[];
  final rawHighlights = decoded['highlights'];
  if (rawHighlights is List) {
    for (final entry in rawHighlights) {
      final at = coordinate(entry);
      if (at == null) continue;
      final map = entry as Map;
      final start = _int(map['startOffset']);
      final end = _int(map['endOffset']);
      if (start == null || end == null || start < 0 || end <= start) continue;
      final color = map['color'];
      highlights.add(
        VerseHighlight(
          bookId: at.bookId,
          chapter: at.chapter,
          verse: at.verse,
          startOffset: start,
          endOffset: end,
          color: HighlightColor.fromStorageKey(color is String ? color : null),
          createdAt: _int(map['createdAt']) ?? now,
        ),
      );
    }
  }

  final records = <BibleRecord>[];
  final rawRecords = decoded['records'];
  if (rawRecords is List) {
    for (final entry in rawRecords) {
      if (entry is! Map) continue;
      final rawText = entry['text'];
      if (rawText is! String || rawText.trim().isEmpty) continue;
      final rawTags = entry['tags'];
      final tags = <String>[];
      if (rawTags is List) {
        for (final tag in rawTags) {
          if (tag is String) tags.add(tag);
        }
      } else if (rawTags is String) {
        tags.addAll(rawTags.split(','));
      }
      final rawPinned = entry['pinned'];
      final createdAt = _int(entry['createdAt']) ?? now;
      records.add(
        BibleRecord(
          title: entry['title'] is String
              ? (entry['title']! as String).trim()
              : '',
          text: rawText.trim(),
          folder: entry['folder'] is String
              ? (entry['folder']! as String).trim()
              : '',
          tags: BibleRecord.parseTags(tags.join(',')),
          pinned: rawPinned is bool ? rawPinned : rawPinned == 1,
          createdAt: createdAt,
          updatedAt: _int(entry['updatedAt']) ?? createdAt,
        ),
      );
    }
  }

  final translation = decoded['translation'];
  return StudyBackup(
    bookmarks: bookmarks,
    highlights: highlights,
    translationId: translation is String ? translation : null,
    records: records,
  );
}

/// Decides what to write so that nothing already saved is lost or changed:
/// only missing bookmarks and highlights are added, and a bookmark without a
/// note receives the note from the file. Everything else counts as skipped.
///
/// [translation] is the numbering the file was exported in. Planned
/// bookmarks use canonical (NWT) numbering like [existingBookmarks];
/// highlights stay in [translation], like [existingHighlights].
StudyRestorePlan planStudyRestore(
  StudyBackup backup, {
  required BibleTranslation translation,
  required Iterable<Bookmark> existingBookmarks,
  required Iterable<VerseHighlight> existingHighlights,
  Iterable<BibleRecord> existingRecords = const <BibleRecord>[],
}) {
  var skipped = 0;
  final byKey = <(int, int, int), Bookmark>{
    for (final b in existingBookmarks) (b.bookId, b.chapter, b.verse): b,
  };
  final bookmarks = <(int, int, int), Bookmark>{};
  for (final entry in backup.bookmarks) {
    final canonical = convertVerseReference(
      VerseRef(
        bookId: entry.bookId,
        chapter: entry.chapter,
        verse: entry.verse,
      ),
      from: translation,
      to: BibleTranslation.nwt,
    );
    final key = (canonical.bookId, canonical.chapter, canonical.verse);
    final existing = byKey[key];
    final existingNote = BookmarksController.normalizeNote(existing?.note);
    final fills =
        existing != null && existingNote == null && entry.note != null;
    if ((existing != null && !fills) || bookmarks.containsKey(key)) {
      skipped++;
      continue;
    }
    bookmarks[key] = Bookmark(
      bookId: canonical.bookId,
      chapter: canonical.chapter,
      verse: canonical.verse,
      note: entry.note,
      // A bookmark that only receives a note keeps its own date.
      createdAt: existing?.createdAt ?? entry.createdAt,
    );
  }

  (int, int, int, int, int, String) highlightKey(VerseHighlight h) => (
    h.bookId,
    h.chapter,
    h.verse,
    h.startOffset,
    h.endOffset,
    h.color.storageKey,
  );
  final seen = <(int, int, int, int, int, String)>{
    for (final h in existingHighlights) highlightKey(h),
  };
  final highlights = <VerseHighlight>[];
  for (final entry in backup.highlights) {
    if (!seen.add(highlightKey(entry))) {
      skipped++;
      continue;
    }
    highlights.add(entry);
  }

  String recordKey(BibleRecord record) =>
      '${record.createdAt}|${record.text.trim()}';
  final seenRecords = <String>{
    for (final record in existingRecords) recordKey(record),
  };
  final records = <BibleRecord>[];
  for (final entry in backup.records) {
    if (!seenRecords.add(recordKey(entry))) {
      skipped++;
      continue;
    }
    records.add(entry);
  }

  return (
    bookmarks: bookmarks.values.toList(growable: false),
    highlights: highlights,
    records: records,
    skipped: skipped,
  );
}
