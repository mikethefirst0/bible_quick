/// Immutable model representing a footnote attached to a verse.
///
/// Footnotes are parsed from NWT EPUB chapter files per `docs/EPUB_SPEC.md`
/// section 3.4: `a[epub:type="noteref"]` marks the inline position inside a
/// verse and `div.groupFootnote div[epub:type="footnote"][id^="footnote"]`
/// defines the note body.
class Footnote {
  /// Creates a [Footnote].
  const Footnote({
    required this.bookId,
    required this.chapter,
    required this.verse,
    required this.noteNumber,
    required this.text,
    this.label = '',
    this.offset,
  });

  /// Creates a [Footnote] from a SQLite row map.
  factory Footnote.fromMap(Map<String, Object?> map) {
    final rawOffset = map['offset'];
    return Footnote(
      bookId: map['book_id']! as int,
      chapter: map['chapter']! as int,
      verse: map['verse']! as int,
      noteNumber: map['note_number']! as int,
      text: map['text']! as String,
      label: (map['label'] as String?) ?? '',
      offset: rawOffset is int ? rawOffset : int.tryParse('$rawOffset'),
    );
  }

  /// Foreign key referencing [Book.id].
  final int bookId;

  /// Chapter number (1-based).
  final int chapter;

  /// Verse number the footnote belongs to (1-based).
  final int verse;

  /// Footnote identifier `N` from `footnotesource{N}` / `footnote{N}`.
  ///
  /// Numbering is continuous across the whole book file, so [noteNumber] is
  /// unique per `(bookId, chapter)`.
  final int noteNumber;

  /// Plain footnote body text without the leading back-reference.
  final String text;

  /// Verse reference label from `span.footnoteref` (e.g. `Мф 6:33`), or empty.
  final String label;

  /// UTF-16 offset in the verse text where the `*` marker is placed, or `null`
  /// when the footnote has no inline marker (e.g. notes on Psalm superscriptions
  /// or headings that are not rendered as verse text).
  final int? offset;

  /// Whether this footnote has an inline `*` marker inside the verse text.
  bool get hasInlineMarker => offset != null;

  /// Converts this footnote into a SQLite column map.
  Map<String, Object?> toMap() {
    return <String, Object?>{
      'book_id': bookId,
      'chapter': chapter,
      'verse': verse,
      'note_number': noteNumber,
      'label': label,
      'text': text,
      'offset': offset,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Footnote &&
        other.bookId == bookId &&
        other.chapter == chapter &&
        other.verse == verse &&
        other.noteNumber == noteNumber &&
        other.text == text &&
        other.label == label &&
        other.offset == offset;
  }

  @override
  int get hashCode =>
      Object.hash(bookId, chapter, verse, noteNumber, text, label, offset);

  @override
  String toString() =>
      'Footnote(bookId: $bookId, chapter: $chapter, verse: $verse, '
      'noteNumber: $noteNumber, offset: $offset, text: $text)';
}
