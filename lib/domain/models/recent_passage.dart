/// Immutable history entry for a recently opened Bible passage.
class RecentPassage {
  /// Creates a [RecentPassage].
  const RecentPassage({
    required this.bookId,
    required this.chapter,
    required this.verse,
    required this.openedAt,
  });

  /// Creates a [RecentPassage] from a SQLite `recent_history` row.
  factory RecentPassage.fromMap(Map<String, Object?> map) {
    return RecentPassage(
      bookId: map['book_id']! as int,
      chapter: map['chapter']! as int,
      verse: map['verse']! as int,
      openedAt: map['opened_at']! as int,
    );
  }

  /// Canonical book ID (`1..66`).
  final int bookId;

  /// 1-based chapter number.
  final int chapter;

  /// 1-based verse number.
  final int verse;

  /// Timestamp in Unix epoch milliseconds when last opened.
  final int openedAt;

  /// Converts this entry into a SQLite column map.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      'book_id': bookId,
      'chapter': chapter,
      'verse': verse,
      'opened_at': openedAt,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RecentPassage &&
        other.bookId == bookId &&
        other.chapter == chapter &&
        other.verse == verse &&
        other.openedAt == openedAt;
  }

  @override
  int get hashCode => Object.hash(bookId, chapter, verse, openedAt);

  @override
  String toString() =>
      'RecentPassage(bookId: $bookId, chapter: $chapter, verse: $verse, '
      'openedAt: $openedAt)';
}
