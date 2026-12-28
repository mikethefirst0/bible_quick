import 'package:flutter/foundation.dart';

import '../data/bible_repository.dart';
import '../domain/models/bible_record.dart';

/// [ValueNotifier] backing personal Bible records synchronized with SQLite.
class BibleRecordsNotifier extends ValueNotifier<List<BibleRecord>> {
  /// Creates a [BibleRecordsNotifier] backed by [repository].
  BibleRecordsNotifier(
    this.repository, [
    Iterable<BibleRecord> initial = const <BibleRecord>[],
  ]) : super(_sorted(initial));

  /// Repository used to persist record changes.
  final BibleRepository repository;

  /// Loads all records from SQLite, pinned first then by last edit descending.
  Future<void> load() async {
    final items = await repository.listBibleRecords();
    value = _sorted(items);
  }

  /// Creates a record when [id] is `null`, otherwise updates it, and returns
  /// the persisted [BibleRecord]. Omitted metadata keeps its stored value on
  /// update and defaults to empty/false on creation.
  Future<BibleRecord> save({
    int? id,
    required String text,
    String? title,
    String? folder,
    List<String>? tags,
    bool? pinned,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final BibleRecord saved;
    if (id == null) {
      saved = await repository.addBibleRecord(
        text: text,
        title: title ?? '',
        folder: folder ?? '',
        tags: tags ?? const <String>[],
        pinned: pinned ?? false,
        createdAt: now,
        updatedAt: now,
      );
    } else {
      final updated = await repository.updateBibleRecord(
        id: id,
        text: text,
        title: title,
        folder: folder,
        tags: tags,
        pinned: pinned,
        updatedAt: now,
      );
      if (updated == null) {
        throw StateError('Bible record $id no longer exists');
      }
      saved = updated;
    }
    value = _sorted(<BibleRecord>[
      saved,
      ...value.where((record) => record.id != saved.id),
    ]);
    return saved;
  }

  /// Pins or unpins record [id] without touching its edit timestamp.
  Future<BibleRecord?> setPinned(int id, bool pinned) async {
    final updated = await repository.setBibleRecordPinned(
      id: id,
      pinned: pinned,
    );
    if (updated == null) {
      return null;
    }
    value = _sorted(<BibleRecord>[
      updated,
      ...value.where((record) => record.id != updated.id),
    ]);
    return updated;
  }

  /// Searches records by title, body, folder and tags.
  Future<List<BibleRecord>> search(String query) {
    return repository.searchBibleRecords(query);
  }

  /// Deletes the record with [id] from SQLite and local state.
  Future<bool> remove(int id) async {
    final removed = await repository.deleteBibleRecord(id);
    if (removed) {
      value = _sorted(value.where((record) => record.id != id));
    }
    return removed;
  }

  static List<BibleRecord> _sorted(Iterable<BibleRecord> items) {
    final sorted = items.toList(growable: false)
      ..sort((a, b) {
        if (a.pinned != b.pinned) {
          return a.pinned ? -1 : 1;
        }
        final edited = b.updatedAt.compareTo(a.updatedAt);
        if (edited != 0) {
          return edited;
        }
        return (b.id ?? 0).compareTo(a.id ?? 0);
      });
    return List<BibleRecord>.unmodifiable(sorted);
  }
}
