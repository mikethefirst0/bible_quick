import '../text_normalizer.dart';

/// Immutable model representing a single Bible verse.
class Verse {
  /// Creates a [Verse] instance.
  const Verse({
    required this.bookId,
    required this.chapter,
    required this.verse,
    required this.text,
    this.textNorm,
  });

  /// Creates a [Verse] from a SQLite row map.
  factory Verse.fromMap(Map<String, Object?> map) {
    return Verse(
      bookId: map['book_id']! as int,
      chapter: map['chapter']! as int,
      verse: map['verse']! as int,
      text: map['text']! as String,
      textNorm: map['text_norm'] as String?,
    );
  }

  /// Foreign key referencing [Book.id].
  final int bookId;

  /// Chapter number (1-based).
  final int chapter;

  /// Verse number (1-based).
  final int verse;

  /// Plain verse text.
  final String text;

  /// Normalized searchable text (`lowercase`, `ё -> е`, punctuation stripped).
  final String? textNorm;

  /// Converts this verse into a SQLite column map.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      'book_id': bookId,
      'chapter': chapter,
      'verse': verse,
      'text': text,
      'text_norm': textNorm ?? normalizeSearchText(text),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Verse &&
        other.bookId == bookId &&
        other.chapter == chapter &&
        other.verse == verse &&
        other.text == text;
  }

  @override
  int get hashCode => Object.hash(bookId, chapter, verse, text);

  @override
  String toString() =>
      'Verse(bookId: $bookId, chapter: $chapter, verse: $verse, text: $text)';
}
