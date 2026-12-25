/// Immutable model representing a saved verse bookmark.
class Bookmark {
  /// Creates a [Bookmark] instance.
  const Bookmark({
    this.id,
    required this.bookId,
    required this.chapter,
    required this.verse,
    this.note,
    required this.createdAt,
  });

  /// Creates a [Bookmark] from a SQLite row map.
  factory Bookmark.fromMap(Map<String, Object?> map) {
    return Bookmark(
      id: map['id'] as int?,
      bookId: map['book_id']! as int,
      chapter: map['chapter']! as int,
      verse: map['verse']! as int,
      note: map['note'] as String?,
      createdAt: map['created_at']! as int,
    );
  }

  /// Auto-increment SQLite primary key, or `null` before persistence.
  final int? id;

  /// Canonical book ID (`1..66`).
  final int bookId;

  /// 1-based chapter number.
  final int chapter;

  /// 1-based verse number.
  final int verse;

  /// Optional short bookmark note.
  final String? note;

  /// Creation timestamp in Unix epoch milliseconds.
  final int createdAt;

  /// Returns a copy with overridden fields.
  Bookmark copyWith({
    int? id,
    int? bookId,
    int? chapter,
    int? verse,
    String? note,
    bool clearNote = false,
    int? createdAt,
  }) {
    return Bookmark(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      chapter: chapter ?? this.chapter,
      verse: verse ?? this.verse,
      note: clearNote ? null : (note ?? this.note),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// Converts this bookmark into a SQLite column map.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      if (id != null) 'id': id,
      'book_id': bookId,
      'chapter': chapter,
      'verse': verse,
      'note': note,
      'created_at': createdAt,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Bookmark &&
        other.id == id &&
        other.bookId == bookId &&
        other.chapter == chapter &&
        other.verse == verse &&
        other.note == note &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(id, bookId, chapter, verse, note, createdAt);

  @override
  String toString() =>
      'Bookmark(id: $id, bookId: $bookId, chapter: $chapter, verse: $verse, '
      'note: $note, createdAt: $createdAt)';
}
