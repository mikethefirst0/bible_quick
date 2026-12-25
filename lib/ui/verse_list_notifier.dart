import 'package:flutter/foundation.dart';

import '../data/bible_repository.dart';
import '../domain/verse_list.dart';

/// [ValueNotifier] holding the prepared «список стихов», saved in SQLite.
class VerseListNotifier extends ValueNotifier<List<VerseListItem>> {
  /// Creates a [VerseListNotifier] backed by [repository].
  VerseListNotifier(this.repository) : super(const <VerseListItem>[]);

  /// Key of the list inside the `app_settings` key-value table.
  static const String storageKey = 'verse_list_v1';

  /// Repository used to persist the list.
  final BibleRepository repository;

  bool _disposed = false;

  /// Loads the saved list.
  Future<void> load() async {
    final raw = await repository.loadSettingValue(storageKey);
    if (_disposed) return;
    value = List<VerseListItem>.unmodifiable(decodeVerseList(raw));
  }

  /// Appends [item]; returns `false` when it repeats the last entry.
  Future<bool> add(VerseListItem item) async {
    final next = addToVerseList(value, item);
    if (identical(next, value)) return false;
    await _set(next);
    return true;
  }

  /// Removes the entry at [index].
  Future<void> removeAt(int index) => _set(removeFromVerseList(value, index));

  /// Moves the entry at [from] so that it ends up at index [to].
  Future<void> move(int from, int to) => _set(moveInVerseList(value, from, to));

  /// Removes every entry.
  Future<void> clear() => _set(const <VerseListItem>[]);

  /// Replaces the whole list (used when restoring a backup).
  Future<void> replaceAll(List<VerseListItem> items) => _set(items);

  Future<void> _set(List<VerseListItem> next) async {
    if (identical(next, value)) return;
    value = List<VerseListItem>.unmodifiable(next);
    await repository.saveSettingValue(storageKey, encodeVerseList(next));
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
