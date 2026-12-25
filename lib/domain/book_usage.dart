/// How many times each book was opened, keyed by canonical book id.
typedef BookUsage = Map<int, int>;

/// Serializes [usage] as `bookId:count,…`.
String encodeBookUsage(BookUsage usage) {
  final ids = usage.keys.toList()..sort();
  return ids.map((id) => '$id:${usage[id]}').join(',');
}

/// Parses the output of [encodeBookUsage]; malformed entries are skipped.
BookUsage decodeBookUsage(String? raw) {
  final result = <int, int>{};
  if (raw == null || raw.isEmpty) return result;
  for (final entry in raw.split(',')) {
    final parts = entry.split(':');
    if (parts.length != 2) continue;
    final id = int.tryParse(parts[0]);
    final count = int.tryParse(parts[1]);
    if (id == null || count == null || id < 1 || id > 66 || count < 1) {
      continue;
    }
    result[id] = count;
  }
  return result;
}

/// Returns [usage] with one more opening of [bookId].
BookUsage incrementBookUsage(BookUsage usage, int bookId) {
  if (bookId < 1 || bookId > 66) return usage;
  return <int, int>{...usage, bookId: (usage[bookId] ?? 0) + 1};
}

/// Up to [limit] most opened books, most frequent first (canon order on a
/// tie). A book counts as frequent after [minOpens] openings, so a single
/// visit does not put it on top of the list.
List<int> frequentBookIds(BookUsage usage, {int limit = 6, int minOpens = 2}) {
  final ids = usage.keys.where((id) => usage[id]! >= minOpens).toList()
    ..sort((a, b) {
      final byCount = usage[b]!.compareTo(usage[a]!);
      return byCount != 0 ? byCount : a.compareTo(b);
    });
  return ids.length > limit ? ids.sublist(0, limit) : ids;
}
