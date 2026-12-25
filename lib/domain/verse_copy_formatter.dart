import 'models/verse.dart';

/// Formats [verses] from [chapter] using [bookAbbr] for clipboard copy.
///
/// Examples:
/// - Single verse: `Мф 6:33 «...»`
/// - Contiguous range: `Мф 6:33-34 «... ...»`
/// - Numbered book: `1 Кор 13:4 «...»`
String formatVerseForCopy({
  required String bookAbbr,
  required int chapter,
  required List<Verse> verses,
}) {
  final reference = formatVerseReference(
    bookAbbr: bookAbbr,
    chapter: chapter,
    verses: verses,
  );
  final sorted = _validatedSortedVerses(chapter: chapter, verses: verses);
  final joinedText = sorted
      .map((v) => v.text.trim())
      .where((t) => t.isNotEmpty)
      .join(' ');
  return '$reference «$joinedText»';
}

/// Formats only the scripture reference prefix (e.g. `Мф 6:33` or `Мф 6:33-34`).
String formatVerseReference({
  required String bookAbbr,
  required int chapter,
  required List<Verse> verses,
}) {
  final trimmedAbbr = bookAbbr.trim();
  if (trimmedAbbr.isEmpty) {
    throw ArgumentError.value(
      bookAbbr,
      'bookAbbr',
      'Book abbreviation must not be empty.',
    );
  }
  if (chapter < 1) {
    throw RangeError.value(chapter, 'chapter', 'Chapter must be >= 1.');
  }

  final sorted = _validatedSortedVerses(chapter: chapter, verses: verses);
  final verseSpec = _formatVerseNumbers(
    sorted.map((v) => v.verse).toList(growable: false),
  );
  return '$trimmedAbbr $chapter:$verseSpec';
}

List<Verse> _validatedSortedVerses({
  required int chapter,
  required List<Verse> verses,
}) {
  if (verses.isEmpty) {
    throw ArgumentError.value(
      verses,
      'verses',
      'At least one verse is required.',
    );
  }

  final expectedBookId = verses.first.bookId;
  for (final verse in verses) {
    if (verse.chapter != chapter) {
      throw ArgumentError(
        'Verse ${verse.verse} belongs to chapter ${verse.chapter}, '
        'expected $chapter.',
      );
    }
    if (verse.bookId != expectedBookId) {
      throw ArgumentError(
        'All verses must belong to the same book '
        '(expected $expectedBookId, got ${verse.bookId}).',
      );
    }
    if (verse.verse < 1) {
      throw ArgumentError.value(
        verse.verse,
        'verses',
        'Verse number must be >= 1.',
      );
    }
  }

  final sorted = List<Verse>.of(verses)
    ..sort((a, b) => a.verse.compareTo(b.verse));
  for (var i = 1; i < sorted.length; i++) {
    if (sorted[i].verse == sorted[i - 1].verse) {
      throw ArgumentError('Duplicate verse number: ${sorted[i].verse}');
    }
  }
  return sorted;
}

String _formatVerseNumbers(List<int> sortedNumbers) {
  final segments = <String>[];
  var rangeStart = sortedNumbers.first;
  var rangeEnd = sortedNumbers.first;

  for (var i = 1; i < sortedNumbers.length; i++) {
    final current = sortedNumbers[i];
    if (current == rangeEnd + 1) {
      rangeEnd = current;
    } else {
      segments.add(_formatSegment(rangeStart, rangeEnd));
      rangeStart = current;
      rangeEnd = current;
    }
  }
  segments.add(_formatSegment(rangeStart, rangeEnd));
  return segments.join(', ');
}

String _formatSegment(int start, int end) {
  return start == end ? '$start' : '$start-$end';
}
