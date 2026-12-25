import 'book_abbreviations.dart';
import 'models/book.dart';
import 'models/bookmark.dart';

/// Pure state controller managing bookmarks ordered newest-first.
class BookmarksController {
  /// Creates a [BookmarksController], optionally seeded with [initial].
  BookmarksController([Iterable<Bookmark> initial = const <Bookmark>[]]) {
    replaceAll(initial);
  }

  final List<Bookmark> _bookmarks = <Bookmark>[];

  /// Bookmarks sorted by [Bookmark.createdAt] descending (newest first).
  List<Bookmark> get bookmarks => List<Bookmark>.unmodifiable(_bookmarks);

  /// Whether ([bookId], [chapter], [verse]) is currently bookmarked.
  bool isBookmarked({
    required int bookId,
    required int chapter,
    required int verse,
  }) {
    return _indexOf(bookId: bookId, chapter: chapter, verse: verse) != -1;
  }

  /// Returns the bookmark matching ([bookId], [chapter], [verse]), or `null`.
  Bookmark? find({
    required int bookId,
    required int chapter,
    required int verse,
  }) {
    final index = _indexOf(bookId: bookId, chapter: chapter, verse: verse);
    if (index == -1) {
      return null;
    }
    return _bookmarks[index];
  }

  /// Returns the trimmed note for ([bookId], [chapter], [verse]), or `null`
  /// when no bookmark exists or its note is blank.
  String? noteFor({
    required int bookId,
    required int chapter,
    required int verse,
  }) {
    final bookmark = find(bookId: bookId, chapter: chapter, verse: verse);
    return normalizeNote(bookmark?.note);
  }

  /// Trims [raw] note text and collapses empty/whitespace-only input to `null`.
  static String? normalizeNote(String? raw) {
    if (raw == null) {
      return null;
    }
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Replaces the full bookmark list with [items], sorted newest-first.
  List<Bookmark> replaceAll(Iterable<Bookmark> items) {
    _bookmarks
      ..clear()
      ..addAll(items);
    _sort();
    return bookmarks;
  }

  /// Inserts or replaces the bookmark matching `(bookId, chapter, verse)`
  /// and returns the updated sorted list.
  List<Bookmark> upsert(Bookmark bookmark) {
    final existingIndex = _indexOf(
      bookId: bookmark.bookId,
      chapter: bookmark.chapter,
      verse: bookmark.verse,
    );
    if (existingIndex != -1) {
      _bookmarks[existingIndex] = bookmark;
    } else {
      _bookmarks.add(bookmark);
    }
    _sort();
    return bookmarks;
  }

  /// Removes the bookmark matching ([bookId], [chapter], [verse]) and returns
  /// the removed [Bookmark] (for Undo), or `null` if none matched.
  Bookmark? remove({
    required int bookId,
    required int chapter,
    required int verse,
  }) {
    final index = _indexOf(bookId: bookId, chapter: chapter, verse: verse);
    if (index == -1) {
      return null;
    }
    return _bookmarks.removeAt(index);
  }

  /// Formats a human-readable bookmark reference such as `Мф 6:33` or `1 Кор 13:4`.
  static String formatReference(Bookmark bookmark, Book book) {
    final abbr = bookAbbreviationFor(book);
    return '$abbr ${bookmark.chapter}:${bookmark.verse}';
  }

  int _indexOf({
    required int bookId,
    required int chapter,
    required int verse,
  }) {
    return _bookmarks.indexWhere(
      (b) => b.bookId == bookId && b.chapter == chapter && b.verse == verse,
    );
  }

  void _sort() {
    _bookmarks.sort((a, b) {
      final dateCmp = b.createdAt.compareTo(a.createdAt);
      if (dateCmp != 0) {
        return dateCmp;
      }
      return (b.id ?? 0).compareTo(a.id ?? 0);
    });
  }
}
