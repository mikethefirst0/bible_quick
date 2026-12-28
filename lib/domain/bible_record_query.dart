import 'models/bible_record.dart';

/// Sort orders available for the personal records list.
enum BibleRecordSort {
  /// Most recently edited first (default).
  updated,

  /// Most recently created first.
  created,

  /// Alphabetical by title (or first body line when title is empty).
  title,
}

/// Active folder/tag filter of the personal records list.
class BibleRecordFilter {
  /// Creates a filter matching records in [folder].
  const BibleRecordFilter.folder(String folder)
    : kind = BibleRecordFilterKind.folder,
      value = folder;

  /// Creates a filter matching records carrying tag [tag].
  const BibleRecordFilter.tag(String tag)
    : kind = BibleRecordFilterKind.tag,
      value = tag;

  /// Kind of the active filter.
  final BibleRecordFilterKind kind;

  /// Folder name or tag value to match (case-insensitive).
  final String value;

  /// Whether [record] passes this filter.
  bool matches(BibleRecord record) {
    switch (kind) {
      case BibleRecordFilterKind.folder:
        return record.folder.trim().toLowerCase() == value.trim().toLowerCase();
      case BibleRecordFilterKind.tag:
        final needle = value.trim().toLowerCase();
        return record.tags.any((tag) => tag.toLowerCase() == needle);
    }
  }

  @override
  bool operator ==(Object other) =>
      other is BibleRecordFilter && other.kind == kind && other.value == value;

  @override
  int get hashCode => Object.hash(kind, value);
}

/// Kind of a [BibleRecordFilter].
enum BibleRecordFilterKind { folder, tag }

/// Returns records passing [filter], pinned first, ordered by [sort].
List<BibleRecord> organizeBibleRecords(
  Iterable<BibleRecord> records, {
  BibleRecordFilter? filter,
  BibleRecordSort sort = BibleRecordSort.updated,
}) {
  final result = records
      .where((record) => filter == null || filter.matches(record))
      .toList(growable: false);
  result.sort((a, b) {
    if (a.pinned != b.pinned) {
      return a.pinned ? -1 : 1;
    }
    final primary = switch (sort) {
      BibleRecordSort.updated => b.updatedAt.compareTo(a.updatedAt),
      BibleRecordSort.created => b.createdAt.compareTo(a.createdAt),
      BibleRecordSort.title => a.sortTitle.toLowerCase().compareTo(
        b.sortTitle.toLowerCase(),
      ),
    };
    if (primary != 0) {
      return primary;
    }
    return (b.id ?? 0).compareTo(a.id ?? 0);
  });
  return List<BibleRecord>.unmodifiable(result);
}

/// Distinct non-empty folder names present in [records], sorted alphabetically.
List<String> bibleRecordFolders(Iterable<BibleRecord> records) {
  final folders = <String, String>{};
  for (final record in records) {
    final folder = record.folder.trim();
    if (folder.isNotEmpty) {
      folders.putIfAbsent(folder.toLowerCase(), () => folder);
    }
  }
  final sorted = folders.values.toList(growable: false)
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return sorted;
}

/// Distinct non-empty tags present in [records], sorted alphabetically.
List<String> bibleRecordTags(Iterable<BibleRecord> records) {
  final tags = <String, String>{};
  for (final record in records) {
    for (final tag in record.tags) {
      final trimmed = tag.trim();
      if (trimmed.isNotEmpty) {
        tags.putIfAbsent(trimmed.toLowerCase(), () => trimmed);
      }
    }
  }
  final sorted = tags.values.toList(growable: false)
    ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  return sorted;
}
