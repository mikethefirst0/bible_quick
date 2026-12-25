import 'models/verse_highlight.dart';

/// A word token inside a verse with exact UTF-16 character offsets.
class VerseWordToken {
  /// Creates a [VerseWordToken].
  const VerseWordToken({
    required this.text,
    required this.start,
    required this.end,
  });

  /// Token substring.
  final String text;

  /// Inclusive start index in the source verse text.
  final int start;

  /// Exclusive end index in the source verse text.
  final int end;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VerseWordToken &&
        other.text == text &&
        other.start == start &&
        other.end == end;
  }

  @override
  int get hashCode => Object.hash(text, start, end);
}

/// Contiguous segment of verse text rendered with an optional [HighlightColor].
class VerseTextSegment {
  /// Creates a [VerseTextSegment].
  const VerseTextSegment({
    required this.text,
    required this.start,
    required this.end,
    this.color,
  });

  /// Segment substring.
  final String text;

  /// Inclusive start offset in source verse text.
  final int start;

  /// Exclusive end offset in source verse text.
  final int end;

  /// Marker color applied to this segment, or `null` for plain text.
  final HighlightColor? color;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VerseTextSegment &&
        other.text == text &&
        other.start == start &&
        other.end == end &&
        other.color == color;
  }

  @override
  int get hashCode => Object.hash(text, start, end, color);
}

final RegExp _wordTokenPattern = RegExp(r'\S+');

/// Splits [text] into non-whitespace word tokens preserving exact character offsets.
List<VerseWordToken> tokenizeVerseWords(String text) {
  if (text.isEmpty) {
    return const <VerseWordToken>[];
  }
  return _wordTokenPattern
      .allMatches(text)
      .map((m) => VerseWordToken(text: m.group(0)!, start: m.start, end: m.end))
      .toList(growable: false);
}

/// Partitions [text] into minimal non-overlapping [VerseTextSegment]s using
/// [highlights].
///
/// Overlapping spans are resolved deterministically by sorting `(createdAt ASC,
/// id ASC)` so newer highlights override older ones on shared characters, and
/// adjacent intervals with the same color are merged cleanly.
List<VerseTextSegment> buildVerseHighlightSegments(
  String text,
  List<VerseHighlight> highlights,
) {
  if (text.isEmpty) {
    return const <VerseTextSegment>[];
  }
  final len = text.length;
  final valid =
      <({int start, int end, HighlightColor color, int createdAt, int id})>[];

  for (final h in highlights) {
    final start = h.startOffset.clamp(0, len);
    final end = h.endOffset.clamp(0, len);
    if (start < end) {
      valid.add((
        start: start,
        end: end,
        color: h.color,
        createdAt: h.createdAt,
        id: h.id ?? 0,
      ));
    }
  }

  if (valid.isEmpty) {
    return <VerseTextSegment>[VerseTextSegment(text: text, start: 0, end: len)];
  }

  valid.sort((a, b) {
    final createdCmp = a.createdAt.compareTo(b.createdAt);
    if (createdCmp != 0) {
      return createdCmp;
    }
    return a.id.compareTo(b.id);
  });

  final boundarySet = <int>{0, len};
  for (final item in valid) {
    boundarySet
      ..add(item.start)
      ..add(item.end);
  }
  final boundaries = boundarySet.toList()..sort();

  final rawSegments = <({int start, int end, HighlightColor? color})>[];
  for (var i = 0; i < boundaries.length - 1; i++) {
    final segStart = boundaries[i];
    final segEnd = boundaries[i + 1];
    if (segStart >= segEnd) {
      continue;
    }

    HighlightColor? activeColor;
    for (final item in valid) {
      if (item.start <= segStart && item.end >= segEnd) {
        activeColor = item.color;
      }
    }

    if (rawSegments.isNotEmpty && rawSegments.last.color == activeColor) {
      final prev = rawSegments.removeLast();
      rawSegments.add((start: prev.start, end: segEnd, color: activeColor));
    } else {
      rawSegments.add((start: segStart, end: segEnd, color: activeColor));
    }
  }

  return rawSegments
      .map(
        (seg) => VerseTextSegment(
          text: text.substring(seg.start, seg.end),
          start: seg.start,
          end: seg.end,
          color: seg.color,
        ),
      )
      .toList(growable: false);
}
