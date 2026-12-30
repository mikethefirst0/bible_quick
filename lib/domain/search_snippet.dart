import 'text_normalizer.dart';

final RegExp _wordSpanPattern = RegExp(r'[\p{L}\p{N}\u0301]+', unicode: true);

/// Character range `[start, end)` inside a snippet string.
class HighlightRange {
  /// Creates a [HighlightRange].
  const HighlightRange(this.start, this.end);

  /// Inclusive start index.
  final int start;

  /// Exclusive end index.
  final int end;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HighlightRange && other.start == start && other.end == end;
  }

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'HighlightRange($start, $end)';
}

/// Display snippet paired with relative [HighlightRange]s for matched words.
class HighlightedSnippet {
  /// Creates a [HighlightedSnippet].
  const HighlightedSnippet({required this.text, required this.highlights});

  /// Possibly truncated snippet text.
  final String text;

  /// Highlight ranges valid within [text].
  final List<HighlightRange> highlights;
}

/// Finds word ranges in [text] whose normalized form starts with any token in
/// [queryTokens]. Token normalization matches repository search semantics.
List<HighlightRange> findHighlightRanges(
  String text,
  List<String> queryTokens,
) {
  final normalizedTokens = queryTokens
      .map(normalizeSearchText)
      .where((t) => t.isNotEmpty)
      .toList(growable: false);
  if (normalizedTokens.isEmpty) {
    return const <HighlightRange>[];
  }

  final matches = <HighlightRange>[];
  for (final match in _wordSpanPattern.allMatches(text)) {
    final wordNorm = normalizeSearchText(match.group(0)!);
    if (wordNorm.isEmpty) continue;
    final isHit = normalizedTokens.any(wordNorm.startsWith);
    if (isHit) {
      matches.add(HighlightRange(match.start, match.end));
    }
  }
  return List<HighlightRange>.unmodifiable(matches);
}

/// Builds a display snippet from [verseText] and computes highlight ranges for
/// words whose normalized form starts with any token in [queryTokens].
HighlightedSnippet buildHighlightedSnippet(
  String verseText,
  List<String> queryTokens, {
  int maxLength = 140,
  List<HighlightRange>? matches,
}) {
  final allMatches = matches != null
      ? <HighlightRange>[...matches]
      : findHighlightRanges(verseText, queryTokens);

  if (verseText.length <= maxLength) {
    return HighlightedSnippet(
      text: verseText,
      highlights: List<HighlightRange>.unmodifiable(allMatches),
    );
  }

  final anchor = allMatches.isNotEmpty ? allMatches.first.start : 0;
  var windowStart = anchor - (maxLength ~/ 3);
  if (windowStart < 0) {
    windowStart = 0;
  }
  var windowEnd = windowStart + maxLength;
  if (windowEnd > verseText.length) {
    windowEnd = verseText.length;
    windowStart = (windowEnd - maxLength).clamp(0, verseText.length);
  }

  final hasPrefixEllipsis = windowStart > 0;
  final hasSuffixEllipsis = windowEnd < verseText.length;
  final prefix = hasPrefixEllipsis ? '…' : '';
  final suffix = hasSuffixEllipsis ? '…' : '';
  final slice = verseText.substring(windowStart, windowEnd);
  final snippetText = '$prefix$slice$suffix';
  final offsetShift = prefix.length - windowStart;

  final relativeRanges = <HighlightRange>[];
  for (final range in allMatches) {
    final clippedStart = range.start < windowStart ? windowStart : range.start;
    final clippedEnd = range.end > windowEnd ? windowEnd : range.end;
    if (clippedEnd > clippedStart) {
      relativeRanges.add(
        HighlightRange(clippedStart + offsetShift, clippedEnd + offsetShift),
      );
    }
  }

  return HighlightedSnippet(
    text: snippetText,
    highlights: List<HighlightRange>.unmodifiable(relativeRanges),
  );
}
