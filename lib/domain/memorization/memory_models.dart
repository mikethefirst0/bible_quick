import '../book_abbreviations.dart';
import '../models/book.dart';

/// Thematic category from Appendix A («Истины, о которых мы любим рассказывать»).
enum MemoryTopicId {
  future,
  family,
  god,
  prayer,
  jesus,
  kingdom,
  suffering,
  death,
  religion,
}

/// Metadata for a memorization topic.
class MemoryTopic {
  /// Creates a [MemoryTopic].
  const MemoryTopic({required this.id, required this.title});

  /// Topic identifier.
  final MemoryTopicId id;

  /// Russian display title.
  final String title;
}

/// Numbered Bible truth (`1..34`) from Appendix A.
class MemoryTruth {
  /// Creates a [MemoryTruth].
  const MemoryTruth({
    required this.number,
    required this.topicId,
    required this.statement,
  });

  /// Truth number (`1..34`).
  final int number;

  /// Parent topic category.
  final MemoryTopicId topicId;

  /// Short statement of the truth shown as a hint or study guide.
  final String statement;
}

/// Immutable scripture passage card to memorize.
///
/// Stores only coordinates (`bookId`, `chapter`, `verses`) and thematic
/// metadata — actual verse text is loaded from the user's imported SQLite DB.
class MemoryCard {
  /// Creates a [MemoryCard].
  const MemoryCard({
    required this.id,
    required this.bookId,
    required this.chapter,
    required this.verses,
    required this.topicIds,
    required this.truthNumbers,
    required this.truthSummaries,
  });

  /// Deterministic card identifier (for example `40_24_3-7-8`).
  final String id;

  /// Canonical book ID (`1..66`).
  final int bookId;

  /// 1-based chapter number.
  final int chapter;

  /// Strictly increasing 1-based verse numbers belonging to [chapter].
  final List<int> verses;

  /// Topics associated with this passage (multiple when shared across truths).
  final List<MemoryTopicId> topicIds;

  /// Appendix A truth numbers (`1..34`) citing this passage.
  final List<int> truthNumbers;

  /// Truth summary statements matching [truthNumbers].
  final List<String> truthSummaries;

  /// First verse number in [verses], used to highlight the target in the reader.
  int get firstVerse => verses.first;

  /// Formats this card's scripture reference using [book] abbreviation, e.g.
  /// `Мф 24:3, 7-8` or `2 Тим 3:1-5`.
  String formatReference(Book book) {
    final abbr = bookAbbreviationFor(book);
    return '$abbr $chapter:${formatMemoryVerseNumbers(verses)}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MemoryCard && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'MemoryCard(id: $id, truths: $truthNumbers)';
}

/// Formats sorted verse numbers into compact ranges (e.g. `3, 7-8` or `1-5`).
String formatMemoryVerseNumbers(List<int> sortedVerses) {
  if (sortedVerses.isEmpty) {
    return '';
  }
  final segments = <String>[];
  var rangeStart = sortedVerses.first;
  var rangeEnd = sortedVerses.first;

  for (var i = 1; i < sortedVerses.length; i++) {
    final current = sortedVerses[i];
    if (current == rangeEnd + 1) {
      rangeEnd = current;
    } else {
      segments.add(_formatVerseSegment(rangeStart, rangeEnd));
      rangeStart = current;
      rangeEnd = current;
    }
  }
  segments.add(_formatVerseSegment(rangeStart, rangeEnd));
  return segments.join(', ');
}

String _formatVerseSegment(int start, int end) {
  return start == end ? '$start' : '$start-$end';
}
