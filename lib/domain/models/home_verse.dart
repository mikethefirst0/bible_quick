import 'verse.dart';

/// Source of the verse shown on the home screen card.
enum HomeVerseSource {
  /// Newest recent passage (the default until the user picks another source).
  lastRead,

  /// The verse the user marked as favourite in the reader verse menu.
  favourite,

  /// A random verse of the active translation, chosen once per app launch.
  random,

  /// Recent passages shown one after another, advancing on each app launch.
  recentRotation,

  /// A verse that changes once per calendar day.
  verseOfDay,

  /// No card and no hint.
  hidden;

  /// Parses a persisted source name, falling back to [HomeVerseSource.lastRead].
  static HomeVerseSource fromStorage(Object? raw) {
    for (final source in HomeVerseSource.values) {
      if (source.name == raw) {
        return source;
      }
    }
    return HomeVerseSource.lastRead;
  }
}

/// A verse ready for the home card, in the coordinates of the active
/// translation.
class HomeVerse {
  /// Creates a [HomeVerse].
  const HomeVerse({
    required this.bookId,
    required this.chapter,
    required this.verse,
    required this.text,
  });

  /// Creates a [HomeVerse] from a [Verse] of the active translation.
  factory HomeVerse.fromVerse(Verse verse) {
    return HomeVerse(
      bookId: verse.bookId,
      chapter: verse.chapter,
      verse: verse.verse,
      text: verse.text,
    );
  }

  /// Book id in the active translation.
  final int bookId;

  /// Chapter number (1-based).
  final int chapter;

  /// Verse number (1-based).
  final int verse;

  /// Verse text.
  final String text;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HomeVerse &&
        other.bookId == bookId &&
        other.chapter == chapter &&
        other.verse == verse &&
        other.text == text;
  }

  @override
  int get hashCode => Object.hash(bookId, chapter, verse, text);

  @override
  String toString() =>
      'HomeVerse(bookId: $bookId, chapter: $chapter, verse: $verse)';
}

/// Canonical (NWT) coordinates of the user's favourite verse.
class FavouriteVerse {
  /// Creates a [FavouriteVerse].
  const FavouriteVerse({
    required this.bookId,
    required this.chapter,
    required this.verse,
  });

  /// Parses canonical coordinates encoded as `bookId:chapter:verse`.
  ///
  /// Returns `null` when [raw] is missing, malformed or non-positive.
  static FavouriteVerse? tryParse(Object? raw) {
    if (raw is! String) {
      return null;
    }
    final parts = raw.split(':');
    if (parts.length != 3) {
      return null;
    }
    final bookId = int.tryParse(parts[0]);
    final chapter = int.tryParse(parts[1]);
    final verse = int.tryParse(parts[2]);
    if (bookId == null ||
        chapter == null ||
        verse == null ||
        bookId <= 0 ||
        chapter <= 0 ||
        verse <= 0) {
      return null;
    }
    return FavouriteVerse(bookId: bookId, chapter: chapter, verse: verse);
  }

  /// Canonical NWT book id.
  final int bookId;

  /// Chapter number (1-based).
  final int chapter;

  /// Verse number (1-based).
  final int verse;

  /// Encodes the coordinates for storage.
  String encode() => '$bookId:$chapter:$verse';

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FavouriteVerse &&
        other.bookId == bookId &&
        other.chapter == chapter &&
        other.verse == verse;
  }

  @override
  int get hashCode => Object.hash(bookId, chapter, verse);

  @override
  String toString() => 'FavouriteVerse($bookId:$chapter:$verse)';
}

/// Zero-based index of the verse of the day among [count] verses.
///
/// The same local calendar day always yields the same index.
int homeVerseOfDayIndex(DateTime date, int count) {
  if (count <= 0) {
    return 0;
  }
  final dayNumber =
      DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
  final index = dayNumber % count;
  return index < 0 ? index + count : index;
}

/// Index of the next recent verse when rotating through [count] items.
///
/// [previous] may be `-1` before the first rotation; returns `-1` when
/// [count] is not positive.
int nextRecentRotationIndex(int previous, int count) {
  if (count <= 0) {
    return -1;
  }
  return (previous + 1) % count;
}
