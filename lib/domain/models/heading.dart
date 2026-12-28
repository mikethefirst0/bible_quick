/// Kind of a chapter heading extracted from the NWT EPUB per `docs/EPUB_SPEC.md`.
enum HeadingKind {
  /// Psalm superscription from `p.sw` (book 19 only).
  superscription,

  /// Section divider, acrostic letter, or closing subscription from `p.ss`.
  section,

  /// Editorial note from `p.sd` (e.g. end of the Hebrew-Aramaic Scriptures).
  note,
}

/// Immutable model representing a heading or superscription within a chapter.
///
/// Headings are not part of verse text. Each heading is anchored to the last
/// verse seen before it in document order ([afterVerse] `== 0` means it comes
/// before verse 1), and [order] disambiguates multiple headings sharing the
/// same anchor.
class Heading {
  /// Creates a [Heading].
  const Heading({
    required this.bookId,
    required this.chapter,
    required this.afterVerse,
    required this.order,
    required this.kind,
    required this.text,
  });

  /// Creates a [Heading] from a SQLite row map.
  factory Heading.fromMap(Map<String, Object?> map) {
    final rawKind = map['kind'] as String? ?? '';
    return Heading(
      bookId: map['book_id']! as int,
      chapter: map['chapter']! as int,
      afterVerse: map['after_verse']! as int,
      order: map['ord']! as int,
      kind: HeadingKind.values.firstWhere(
        (value) => value.name == rawKind,
        orElse: () => HeadingKind.section,
      ),
      text: map['text']! as String,
    );
  }

  /// Foreign key referencing [Book.id].
  final int bookId;

  /// Chapter number (1-based).
  final int chapter;

  /// Last verse number seen before this heading (0 if before verse 1).
  final int afterVerse;

  /// Zero-based position among headings sharing the same `(chapter, afterVerse)`.
  final int order;

  /// Structural role of the heading.
  final HeadingKind kind;

  /// Plain heading text with page/position anchors and footnote markers removed.
  final String text;

  /// Converts this heading into a SQLite column map.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      'book_id': bookId,
      'chapter': chapter,
      'after_verse': afterVerse,
      'ord': order,
      'kind': kind.name,
      'text': text,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Heading &&
        other.bookId == bookId &&
        other.chapter == chapter &&
        other.afterVerse == afterVerse &&
        other.order == order &&
        other.kind == kind &&
        other.text == text;
  }

  @override
  int get hashCode =>
      Object.hash(bookId, chapter, afterVerse, order, kind, text);

  @override
  String toString() =>
      'Heading(bookId: $bookId, chapter: $chapter, afterVerse: $afterVerse, '
      'order: $order, kind: ${kind.name}, text: $text)';
}
