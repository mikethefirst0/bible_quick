import 'package:flutter/foundation.dart';

import '../data/bible_repository.dart';
import '../domain/bookmarks_controller.dart';
import '../domain/models/bookmark.dart';

/// [ValueNotifier] backing reactive bookmark state synchronized with SQLite.
class BookmarksNotifier extends ValueNotifier<List<Bookmark>> {
  /// Creates a [BookmarksNotifier] backed by [repository].
  BookmarksNotifier(
    this.repository, [
    Iterable<Bookmark> initial = const <Bookmark>[],
  ]) : _controller = BookmarksController(initial),
       super(BookmarksController(initial).bookmarks);

  /// Repository used to persist bookmark changes.
  final BibleRepository repository;

  final BookmarksController _controller;

  /// Loads all bookmarks from SQLite ordered newest-first.
  Future<void> load() async {
    final items = await repository.listBookmarks();
    value = _controller.replaceAll(items);
  }

  /// Whether ([bookId], [chapter], [verse]) is currently bookmarked.
  bool isBookmarked({
    required int bookId,
    required int chapter,
    required int verse,
  }) {
    return _controller.isBookmarked(
      bookId: bookId,
      chapter: chapter,
      verse: verse,
    );
  }

  /// Returns the normalized note for ([bookId], [chapter], [verse]), or `null`.
  String? noteFor({
    required int bookId,
    required int chapter,
    required int verse,
  }) {
    return _controller.noteFor(bookId: bookId, chapter: chapter, verse: verse);
  }

  /// Saves or clears the note for ([bookId], [chapter], [verse]).
  ///
  /// Preserves the existing `createdAt` timestamp when already bookmarked, or
  /// creates a bookmark with the note when not yet bookmarked.
  Future<Bookmark> saveNote({
    required int bookId,
    required int chapter,
    required int verse,
    String? note,
  }) async {
    final normalizedNote = BookmarksController.normalizeNote(note);
    final existing = _controller.find(
      bookId: bookId,
      chapter: chapter,
      verse: verse,
    );
    final saved = await repository.addBookmark(
      bookId: bookId,
      chapter: chapter,
      verse: verse,
      note: normalizedNote,
      createdAt: existing?.createdAt,
    );
    value = _controller.upsert(saved);
    return saved;
  }

  /// Persists a bookmark for ([bookId], [chapter], [verse]) and updates state.
  Future<Bookmark> add({
    required int bookId,
    required int chapter,
    required int verse,
    String? note,
    int? createdAt,
  }) async {
    final saved = await repository.addBookmark(
      bookId: bookId,
      chapter: chapter,
      verse: verse,
      note: note,
      createdAt: createdAt,
    );
    value = _controller.upsert(saved);
    return saved;
  }

  /// Removes the bookmark for ([bookId], [chapter], [verse]) from SQLite and
  /// returns the removed [Bookmark] (for Undo), or `null` if absent.
  Future<Bookmark?> remove({
    required int bookId,
    required int chapter,
    required int verse,
  }) async {
    final removedFromState = _controller.remove(
      bookId: bookId,
      chapter: chapter,
      verse: verse,
    );
    await repository.removeBookmark(
      bookId: bookId,
      chapter: chapter,
      verse: verse,
    );
    value = _controller.bookmarks;
    return removedFromState;
  }

  /// Toggles the bookmark for ([bookId], [chapter], [verse]).
  ///
  /// Returns `true` when added or `false` when removed.
  Future<bool> toggle({
    required int bookId,
    required int chapter,
    required int verse,
  }) async {
    if (isBookmarked(bookId: bookId, chapter: chapter, verse: verse)) {
      await remove(bookId: bookId, chapter: chapter, verse: verse);
      return false;
    }
    await add(bookId: bookId, chapter: chapter, verse: verse);
    return true;
  }
}
