/// Supported marker colors for in-verse highlighting.
enum HighlightColor {
  yellow('yellow', 'Жёлтый'),
  green('green', 'Зелёный'),
  blue('blue', 'Голубой'),
  pink('pink', 'Розовый'),
  purple('purple', 'Фиолетовый');

  const HighlightColor(this.storageKey, this.labelRu);

  /// Stable SQLite/JSON serialization key.
  final String storageKey;

  /// Human-readable Russian label.
  final String labelRu;

  /// Resolves a [HighlightColor] from [raw], defaulting to [HighlightColor.yellow].
  static HighlightColor fromStorageKey(String? raw) {
    if (raw == null) {
      return HighlightColor.yellow;
    }
    final normalized = raw.trim().toLowerCase();
    for (final value in values) {
      if (value.storageKey == normalized) {
        return value;
      }
    }
    return HighlightColor.yellow;
  }
}

/// Immutable model representing a highlighted text span inside a single verse.
class VerseHighlight {
  /// Creates a [VerseHighlight].
  const VerseHighlight({
    this.id,
    required this.bookId,
    required this.chapter,
    required this.verse,
    required this.startOffset,
    required this.endOffset,
    required this.color,
    required this.createdAt,
  });

  /// Creates a [VerseHighlight] from a SQLite `verse_highlights` row map.
  factory VerseHighlight.fromMap(Map<String, Object?> map) {
    return VerseHighlight(
      id: map['id'] as int?,
      bookId: map['book_id']! as int,
      chapter: map['chapter']! as int,
      verse: map['verse']! as int,
      startOffset: map['start_offset']! as int,
      endOffset: map['end_offset']! as int,
      color: HighlightColor.fromStorageKey(map['color'] as String?),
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

  /// Inclusive UTF-16 start character index within [verse] text.
  final int startOffset;

  /// Exclusive UTF-16 end character index within [verse] text.
  final int endOffset;

  /// Marker color.
  final HighlightColor color;

  /// Creation timestamp in Unix epoch milliseconds.
  final int createdAt;

  /// Extracts the highlighted substring from [verseText] safely clamping
  /// out-of-range offsets, returning `''` when the range is empty.
  String extractExcerpt(String verseText) {
    final len = verseText.length;
    if (len == 0) {
      return '';
    }
    final start = startOffset.clamp(0, len);
    final end = endOffset.clamp(0, len);
    if (start >= end) {
      return '';
    }
    return verseText.substring(start, end);
  }

  /// Returns a copy with overridden fields.
  VerseHighlight copyWith({
    int? id,
    int? bookId,
    int? chapter,
    int? verse,
    int? startOffset,
    int? endOffset,
    HighlightColor? color,
    int? createdAt,
  }) {
    return VerseHighlight(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      chapter: chapter ?? this.chapter,
      verse: verse ?? this.verse,
      startOffset: startOffset ?? this.startOffset,
      endOffset: endOffset ?? this.endOffset,
      color: color ?? this.color,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  /// Converts this highlight into a SQLite column map.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      if (id != null) 'id': id,
      'book_id': bookId,
      'chapter': chapter,
      'verse': verse,
      'start_offset': startOffset,
      'end_offset': endOffset,
      'color': color.storageKey,
      'created_at': createdAt,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VerseHighlight &&
        other.id == id &&
        other.bookId == bookId &&
        other.chapter == chapter &&
        other.verse == verse &&
        other.startOffset == startOffset &&
        other.endOffset == endOffset &&
        other.color == color &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    bookId,
    chapter,
    verse,
    startOffset,
    endOffset,
    color,
    createdAt,
  );

  @override
  String toString() =>
      'VerseHighlight(id: $id, bookId: $bookId, chapter: $chapter, verse: $verse, '
      'startOffset: $startOffset, endOffset: $endOffset, color: ${color.storageKey}, '
      'createdAt: $createdAt)';
}
