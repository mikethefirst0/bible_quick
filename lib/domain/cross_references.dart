import 'models/bible_translation.dart';
import 'versification_mapper.dart';

/// One cross-reference target; [endVerse] is set for same-chapter ranges.
class CrossReference {
  /// Creates a [CrossReference].
  const CrossReference(this.start, {this.endVerse});

  /// First verse of the target passage.
  final VerseRef start;

  /// Last verse of a same-chapter range, or `null` for a single verse.
  final int? endVerse;

  @override
  bool operator ==(Object other) =>
      other is CrossReference &&
      other.start == start &&
      other.endVerse == endVerse;

  @override
  int get hashCode => Object.hash(start, endVerse);

  @override
  String toString() =>
      'CrossReference($start${endVerse == null ? '' : '-$endVerse'})';
}

/// Cross-reference lookup keyed by NWT/KJV coordinates.
///
/// Data: OpenBible.info (CC BY 4.0), rows `B.C.V<TAB>B.C.V[-B.C.V];...` as
/// produced by `tools/xref/build_xref.js`; contains no Bible text.
class CrossReferenceIndex {
  /// Creates an index from prepared [entries].
  const CrossReferenceIndex(this._entries);

  /// Empty index used before the asset is loaded.
  static const CrossReferenceIndex empty = CrossReferenceIndex(
    <int, List<CrossReference>>{},
  );

  final Map<int, List<CrossReference>> _entries;

  /// Number of source verses with at least one reference.
  int get length => _entries.length;

  static int _key(int b, int c, int v) => b * 1000000 + c * 1000 + v;

  static VerseRef? _parseRef(String raw) {
    final parts = raw.split('.');
    if (parts.length != 3) return null;
    final b = int.tryParse(parts[0]);
    final c = int.tryParse(parts[1]);
    final v = int.tryParse(parts[2]);
    if (b == null || c == null || v == null) return null;
    if (b < 1 || b > 66 || c < 1 || v < 1) return null;
    return VerseRef(bookId: b, chapter: c, verse: v);
  }

  /// Parses the TSV payload; malformed rows are skipped.
  static CrossReferenceIndex parse(String tsv) {
    final entries = <int, List<CrossReference>>{};
    for (final line in tsv.split('\n')) {
      if (line.isEmpty || line.startsWith('#')) continue;
      final tab = line.indexOf('\t');
      if (tab <= 0) continue;
      final from = _parseRef(line.substring(0, tab));
      if (from == null) continue;
      final targets = <CrossReference>[];
      for (final item in line.substring(tab + 1).split(';')) {
        final range = item.trim().split('-');
        final start = _parseRef(range.first);
        if (start == null) continue;
        int? end;
        if (range.length == 2) {
          final last = _parseRef(range[1]);
          if (last != null &&
              last.bookId == start.bookId &&
              last.chapter == start.chapter &&
              last.verse > start.verse) {
            end = last.verse;
          }
        }
        targets.add(CrossReference(start, endVerse: end));
      }
      if (targets.isNotEmpty) {
        entries[_key(from.bookId, from.chapter, from.verse)] = targets;
      }
    }
    return CrossReferenceIndex(entries);
  }

  /// References for [ref] given in [translation] numbering, mapped back into
  /// [translation].
  List<CrossReference> lookup(VerseRef ref, BibleTranslation translation) {
    final canonical = convertVerseReference(
      ref,
      from: translation,
      to: BibleTranslation.nwt,
    );
    final raw =
        _entries[_key(canonical.bookId, canonical.chapter, canonical.verse)];
    if (raw == null) return const <CrossReference>[];
    final result = <CrossReference>[];
    final seen = <VerseRef>{};
    for (final item in raw) {
      final mapped = convertVerseReference(
        item.start,
        from: BibleTranslation.nwt,
        to: translation,
      );
      if (mapped == ref || !seen.add(mapped)) continue;
      final end = item.endVerse;
      result.add(
        CrossReference(
          mapped,
          endVerse: end == null ? null : end - item.start.verse + mapped.verse,
        ),
      );
    }
    return List<CrossReference>.unmodifiable(result);
  }
}
