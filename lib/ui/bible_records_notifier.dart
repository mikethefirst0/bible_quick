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

  /// Loads all records from SQLite ordered by last edit descending.
  Future<void> load() async {
    final items = await repository.listBibleRecords();
    value = _sorted(items);
  }

  /// Creates a record when [id] is `null`, otherwise updates it, and returns
  /// the persisted [BibleRecord].
  Future<BibleRecord> save({int? id, required String text}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final BibleRecord saved;
    if (id == null) {
      saved = await repository.addBibleRecord(
        text: text,
        createdAt: now,
        updatedAt: now,
      );
    } else {
      final updated = await repository.updateBibleRecord(
        id: id,
        text: text,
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
        final edited = b.updatedAt.compareTo(a.updatedAt);
        if (edited != 0) {
          return edited;
        }
        return (b.id ?? 0).compareTo(a.id ?? 0);
      });
    return List<BibleRecord>.unmodifiable(sorted);
  }
}
