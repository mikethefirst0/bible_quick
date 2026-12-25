import 'package:flutter/foundation.dart';

import '../data/bible_repository.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/verse_highlight.dart';

/// [ValueNotifier] managing reactive in-verse highlight spans backed by SQLite.
class VerseHighlightsNotifier extends ValueNotifier<List<VerseHighlight>> {
  /// Creates a [VerseHighlightsNotifier] backed by [repository].
  VerseHighlightsNotifier(
    this.repository, {
    this.translation = BibleTranslation.nwt,
  }) : super(const <VerseHighlight>[]);

  /// Repository persisting `verse_highlights` rows.
  final BibleRepository repository;

  /// Active translation whose highlight offsets belong to this notifier.
  BibleTranslation translation;

  bool _disposed = false;

  /// Updates [translation] used for subsequent highlight queries and writes.
  void setTranslation(BibleTranslation nextTranslation) {
    translation = nextTranslation;
  }

  /// Loads all highlights belonging to ([bookId], [chapter]).
  Future<void> loadChapter(int bookId, int chapter) async {
    final items = await repository.getChapterHighlights(
      bookId,
      chapter,
      translation: translation,
    );
    if (_disposed) {
      return;
    }
    value = List<VerseHighlight>.unmodifiable(items);
  }

  /// Loads all saved highlights across the entire Bible (newest first).
  Future<void> loadAll() async {
    final items = await repository.listAllHighlights(translation: translation);
    if (_disposed) {
      return;
    }
    value = List<VerseHighlight>.unmodifiable(items);
  }

  /// Returns highlights targeting ([bookId], [chapter], [verse]).
  List<VerseHighlight> highlightsForVerse({
    required int bookId,
    required int chapter,
    required int verse,
  }) {
    return value
        .where(
          (h) => h.bookId == bookId && h.chapter == chapter && h.verse == verse,
        )
        .toList(growable: false);
  }

  /// Persists a new highlight and appends it to [value].
  Future<VerseHighlight> add({
    required int bookId,
    required int chapter,
    required int verse,
    required int startOffset,
    required int endOffset,
    required HighlightColor color,
  }) async {
    final saved = await repository.addVerseHighlight(
      bookId: bookId,
      chapter: chapter,
      verse: verse,
      startOffset: startOffset,
      endOffset: endOffset,
      color: color,
      translation: translation,
    );
    if (_disposed) {
      return saved;
    }
    value = List<VerseHighlight>.unmodifiable(<VerseHighlight>[
      ...value,
      saved,
    ]);
    return saved;
  }

  /// Removes a single highlight by [id].
  Future<void> remove(int id) async {
    await repository.removeVerseHighlight(id);
    if (_disposed) {
      return;
    }
    value = List<VerseHighlight>.unmodifiable(value.where((h) => h.id != id));
  }

  /// Clears all highlights attached to ([bookId], [chapter], [verse]).
  Future<void> clearForVerse({
    required int bookId,
    required int chapter,
    required int verse,
  }) async {
    await repository.clearVerseHighlights(
      bookId: bookId,
      chapter: chapter,
      verse: verse,
      translation: translation,
    );
    if (_disposed) {
      return;
    }
    value = List<VerseHighlight>.unmodifiable(
      value.where(
        (h) =>
            !(h.bookId == bookId && h.chapter == chapter && h.verse == verse),
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
