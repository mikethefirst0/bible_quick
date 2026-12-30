/// Stages of importing a Bible EPUB into SQLite.
enum EpubImportStage {
  readingArchive,
  parsingSpine,
  parsingChapters,
  savingToDatabase,
  completed,
}

/// Progress update emitted during EPUB parsing and database persistence.
class EpubImportProgress {
  /// Creates an [EpubImportProgress].
  const EpubImportProgress({
    required this.stage,
    required this.current,
    required this.total,
    required this.message,
  });

  /// Current import stage.
  final EpubImportStage stage;

  /// Completed units within [stage].
  final int current;

  /// Total units within [stage].
  final int total;

  /// Human-readable status description.
  final String message;

  /// Normalized progress in `[0.0, 1.0]` for the current stage.
  double get fraction => total > 0 ? (current / total).clamp(0.0, 1.0) : 0.0;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EpubImportProgress &&
        other.stage == stage &&
        other.current == current &&
        other.total == total &&
        other.message == message;
  }

  @override
  int get hashCode => Object.hash(stage, current, total, message);

  @override
  String toString() =>
      'EpubImportProgress(stage: $stage, current: $current, total: $total, message: $message)';
}

/// Records a verse number absent from an EPUB chapter without inventing text.
class MissingVerseEntry {
  /// Creates a [MissingVerseEntry].
  const MissingVerseEntry({
    required this.bookId,
    required this.chapter,
    required this.verse,
  });

  /// Canonical book number (1..66).
  final int bookId;

  /// Chapter number (1-based).
  final int chapter;

  /// Missing verse number (1-based).
  final int verse;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is MissingVerseEntry &&
        other.bookId == bookId &&
        other.chapter == chapter &&
        other.verse == verse;
  }

  @override
  int get hashCode => Object.hash(bookId, chapter, verse);

  @override
  String toString() =>
      'MissingVerseEntry(bookId: $bookId, chapter: $chapter, verse: $verse)';
}

/// Summary report produced after a successful EPUB import.
class EpubImportReport {
  /// Creates an [EpubImportReport].
  const EpubImportReport({
    required this.booksCount,
    required this.chaptersCount,
    required this.versesCount,
    required this.missingVerses,
    this.footnotesCount = 0,
    this.headingsCount = 0,
  });

  /// Number of imported books (expected 66).
  final int booksCount;

  /// Number of imported chapters.
  final int chaptersCount;

  /// Number of imported verses.
  final int versesCount;

  /// Verses absent from the EPUB (e.g. skipped verse numbers).
  final List<MissingVerseEntry> missingVerses;

  /// Number of footnotes imported alongside verses (0 when the EPUB layout
  /// carries no footnotes).
  final int footnotesCount;

  /// Number of chapter headings/superscriptions imported alongside verses
  /// (0 when the EPUB layout carries no headings).
  final int headingsCount;
}

/// Exception thrown when an EPUB fails structural or content validation.
class EpubValidationException implements Exception {
  /// Creates an [EpubValidationException].
  const EpubValidationException(this.message);

  /// Validation failure reason.
  final String message;

  @override
  String toString() => 'EpubValidationException: $message';
}

/// Maximum number of file entries accepted in an EPUB ZIP archive.
const int epubMaxArchiveEntries = 20000;

/// Maximum uncompressed size allowed for a single EPUB text entry (16 MB).
const int epubMaxEntryUncompressedBytes = 16 * 1024 * 1024;

/// Maximum cumulative uncompressed size allowed across read EPUB entries (128 MB).
const int epubMaxTotalUncompressedBytes = 128 * 1024 * 1024;
