import 'package:flutter/foundation.dart';

import '../data/bible_repository.dart';
import '../domain/models/recent_passage.dart';

/// [ValueNotifier] backing the up-to-5 recently opened Bible passages.
class RecentPassagesNotifier extends ValueNotifier<List<RecentPassage>> {
  /// Creates a [RecentPassagesNotifier] backed by [repository].
  RecentPassagesNotifier(
    this.repository, [
    Iterable<RecentPassage> initial = const <RecentPassage>[],
  ]) : super(List<RecentPassage>.unmodifiable(initial));

  /// SQLite repository managing `recent_history`.
  final BibleRepository repository;

  bool _disposed = false;

  /// Loads recent passages (up to 5, newest-first) from SQLite.
  Future<void> load() async {
    final items = await repository.listRecentPassages();
    if (_disposed) {
      return;
    }
    value = items;
  }

  /// Records ([bookId], [chapter], [verse]) as the latest opened passage and
  /// refreshes listeners.
  Future<void> record({
    required int bookId,
    required int chapter,
    required int verse,
  }) async {
    await repository.recordRecentPassage(
      bookId: bookId,
      chapter: chapter,
      verse: verse,
    );
    final items = await repository.listRecentPassages();
    if (_disposed) {
      return;
    }
    value = items;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
