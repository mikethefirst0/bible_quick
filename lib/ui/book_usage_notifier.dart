import 'package:flutter/foundation.dart';

import '../data/bible_repository.dart';
import '../domain/book_usage.dart';

/// [ValueNotifier] counting how often each book is opened, saved in SQLite.
class BookUsageNotifier extends ValueNotifier<BookUsage> {
  /// Creates a [BookUsageNotifier] backed by [repository].
  BookUsageNotifier(this.repository) : super(const <int, int>{});

  /// Key of the counters inside the `app_settings` key-value table.
  static const String storageKey = 'book_usage_v1';

  /// Repository used to persist the counters.
  final BibleRepository repository;

  bool _disposed = false;

  /// Loads the saved counters.
  Future<void> load() async {
    final raw = await repository.loadSettingValue(storageKey);
    if (_disposed) return;
    value = Map<int, int>.unmodifiable(decodeBookUsage(raw));
  }

  /// Counts one more opening of the book with canonical id [bookId].
  Future<void> record(int bookId) async {
    final next = incrementBookUsage(value, bookId);
    if (identical(next, value) || _disposed) return;
    value = Map<int, int>.unmodifiable(next);
    await repository.saveSettingValue(storageKey, encodeBookUsage(next));
  }

  /// Replaces all counters (used when restoring a backup).
  Future<void> replaceAll(BookUsage usage) async {
    if (_disposed) return;
    value = Map<int, int>.unmodifiable(usage);
    await repository.saveSettingValue(storageKey, encodeBookUsage(usage));
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
