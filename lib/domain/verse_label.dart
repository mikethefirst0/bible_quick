final RegExp _whitespace = RegExp(r'\s+');
final RegExp _verseLabel = RegExp(r'^(\d+)[а-яa-z]?(?:[-–~](\d+)?[а-яa-z]?)?$');

/// Parsed verse label: «4», «4-5», «6б-11», «З» (Cyrillic Ze typo for 3).
class VerseLabel {
  /// Creates a [VerseLabel].
  const VerseLabel(this.start, this.end);

  /// First verse number.
  final int start;

  /// Last verse number of a merged range, equal to [start] otherwise.
  final int end;

  /// Parses [raw] or returns `null` for footnote letters and other markers.
  static VerseLabel? tryParse(String raw) {
    final cleaned = raw
        .replaceAll('З', '3')
        .replaceAll(_whitespace, '')
        .toLowerCase();
    final m = _verseLabel.firstMatch(cleaned);
    if (m == null) return null;
    final start = int.parse(m.group(1)!);
    final end = m.group(2) == null ? start : int.parse(m.group(2)!);
    if (start <= 0) return null;
    return VerseLabel(start, end < start ? start : end);
  }
}
