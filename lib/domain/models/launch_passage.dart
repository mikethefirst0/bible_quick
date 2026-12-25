import '../book_abbreviations.dart';
import 'book.dart';

/// Immutable passage launch target received from an Android home screen widget
/// or pinned chapter shortcut.
class LaunchPassage {
  /// Creates a [LaunchPassage].
  const LaunchPassage({
    required this.bookId,
    required this.chapter,
    this.verse = 1,
  });

  /// Canonical book ID (`1..66`).
  final int bookId;

  /// 1-based chapter number.
  final int chapter;

  /// 1-based verse number (defaults to `1`).
  final int verse;

  /// Parses [raw] channel payload into a valid [LaunchPassage], or returns
  /// `null` if [raw] is `null` or contains invalid/out-of-range coordinates.
  static LaunchPassage? tryFromMap(Map<Object?, Object?>? raw) {
    if (raw == null) {
      return null;
    }

    final bookId = _parsePositiveInt(raw['bookId']);
    if (bookId == null || bookId < 1 || bookId > 66) {
      return null;
    }

    final chapter = _parsePositiveInt(raw['chapter']);
    if (chapter == null || chapter < 1) {
      return null;
    }

    final rawVerse = raw['verse'];
    final verse = rawVerse == null ? 1 : _parsePositiveInt(rawVerse);
    if (verse == null || verse < 1) {
      return null;
    }

    return LaunchPassage(bookId: bookId, chapter: chapter, verse: verse);
  }

  static int? _parsePositiveInt(Object? value) {
    if (value is int) {
      return value > 0 ? value : null;
    }
    if (value is String) {
      final parsed = int.tryParse(value.trim());
      return parsed != null && parsed > 0 ? parsed : null;
    }
    return null;
  }

  /// Formats a concise reference string for the Android home widget
  /// (for example `Мф 5:3` or `1 Кор 13:4`).
  static String formatWidgetReference(Book book, int chapter, int verse) {
    return '${bookAbbreviationFor(book)} $chapter:$verse';
  }

  /// Formats a short label for a pinned Android chapter shortcut
  /// (for example `Мф 5` or `1 Кор 13`).
  static String formatChapterShortcutShortLabel(Book book, int chapter) {
    return '${bookAbbreviationFor(book)} $chapter';
  }

  /// Formats a long label for a pinned Android chapter shortcut
  /// (for example `Матфея 5` or `1 Коринфянам 13`).
  static String formatChapterShortcutLongLabel(Book book, int chapter) {
    return '${book.name} $chapter';
  }

  /// Returns a stable deterministic shortcut ID for ([bookId], [chapter]).
  static String chapterShortcutId(int bookId, int chapter) {
    return 'chapter_${bookId}_$chapter';
  }

  /// Serializes this launch target into a method-channel map.
  Map<String, Object> toMap() {
    return <String, Object>{
      'bookId': bookId,
      'chapter': chapter,
      'verse': verse,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LaunchPassage &&
        other.bookId == bookId &&
        other.chapter == chapter &&
        other.verse == verse;
  }

  @override
  int get hashCode => Object.hash(bookId, chapter, verse);

  @override
  String toString() =>
      'LaunchPassage(bookId: $bookId, chapter: $chapter, verse: $verse)';
}
