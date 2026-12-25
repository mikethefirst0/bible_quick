import 'input_controller.dart';
import 'models/book.dart';
import 'text_normalizer.dart';

/// Search bar interpretation mode.
enum SearchMode {
  /// Automatically detects scripture references, treating everything else as text.
  auto,

  /// Always treats non-empty input as a text search query.
  text,

  /// Always expects a scripture reference.
  reference,
}

/// Result produced by [QueryParser.parse].
sealed class ParsedQuery {
  const ParsedQuery();
}

/// Empty query or punctuation-only input with no searchable tokens.
final class EmptyQuery extends ParsedQuery {
  /// Creates an [EmptyQuery].
  const EmptyQuery();

  @override
  bool operator ==(Object other) => other is EmptyQuery;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Parsed scripture reference query (e.g. `Мф 6:33`, `1кор 13`, `Ин 3:16-18`).
final class ReferenceQuery extends ParsedQuery {
  /// Creates a [ReferenceQuery].
  const ReferenceQuery({
    required this.book,
    required this.chapter,
    this.verse,
    this.endVerse,
  });

  /// Matched Bible book.
  final Book book;

  /// Validated 1-based chapter number (`1..book.chapters`).
  final int chapter;

  /// Optional 1-based starting verse number.
  final int? verse;

  /// Optional 1-based ending verse number for ranges (`endVerse >= verse`).
  final int? endVerse;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ReferenceQuery &&
        other.book == book &&
        other.chapter == chapter &&
        other.verse == verse &&
        other.endVerse == endVerse;
  }

  @override
  int get hashCode => Object.hash(book, chapter, verse, endVerse);

  @override
  String toString() =>
      'ReferenceQuery(book: ${book.abbr}, chapter: $chapter, verse: $verse, '
      'endVerse: $endVerse)';
}

/// Normalized full-text search query.
final class TextQuery extends ParsedQuery {
  /// Creates a [TextQuery].
  const TextQuery({
    required this.raw,
    required this.normalized,
    required this.tokens,
  });

  /// Original trimmed user input.
  final String raw;

  /// Normalized query string (`ё -> е`, lowercase, punctuation removed).
  final String normalized;

  /// Non-empty normalized query tokens.
  final List<String> tokens;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! TextQuery ||
        other.raw != raw ||
        other.normalized != normalized ||
        other.tokens.length != tokens.length) {
      return false;
    }
    for (var i = 0; i < tokens.length; i++) {
      if (other.tokens[i] != tokens[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(raw, normalized, Object.hashAll(tokens));

  @override
  String toString() =>
      'TextQuery(raw: $raw, normalized: $normalized, tokens: $tokens)';
}

/// Non-empty input that failed reference parsing in [SearchMode.reference].
final class InvalidReferenceQuery extends ParsedQuery {
  /// Creates an [InvalidReferenceQuery].
  const InvalidReferenceQuery({required this.raw});

  /// Original trimmed input.
  final String raw;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is InvalidReferenceQuery && other.raw == raw;
  }

  @override
  int get hashCode => raw.hashCode;

  @override
  String toString() => 'InvalidReferenceQuery(raw: $raw)';
}

/// Pure parser distinguishing scripture references from full-text queries.
class QueryParser {
  /// Creates a [QueryParser] indexed by [books]' `abbr` and `code`.
  QueryParser(
    List<Book> books, {
    ChapterVerseCounts maxVersesByChapter =
        const <({int bookId, int chapter}), int>{},
  }) : _booksByCompactKey = _buildLookup(books),
       _maxVersesByChapter = ChapterVerseCounts.unmodifiable(
         maxVersesByChapter,
       );

  static final RegExp _referencePattern = RegExp(
    r'^\s*([1-4]?\s*[а-яА-ЯёЁ]+)\s*(\d+)(?:\s*:\s*(\d+)(?:\s*[-–—]\s*(\d+))?)?\s*$',
  );
  static final RegExp _whitespacePattern = RegExp(r'\s+');

  final Map<String, Book> _booksByCompactKey;
  final ChapterVerseCounts _maxVersesByChapter;

  static Map<String, Book> _buildLookup(List<Book> books) {
    final map = <String, Book>{};
    for (final book in books) {
      map[_compactKey(book.abbr)] = book;
      map[_compactKey(book.code)] = book;
    }
    for (final book in books) {
      map.putIfAbsent(_compactKey(book.name), () => book);
    }
    return Map<String, Book>.unmodifiable(map);
  }

  static String _compactKey(String value) {
    return value
        .toLowerCase()
        .replaceAll('ё', 'е')
        .replaceAll(_whitespacePattern, '');
  }

  /// Parses [rawInput] according to [mode].
  ParsedQuery parse(String rawInput, {SearchMode mode = SearchMode.auto}) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      return const EmptyQuery();
    }

    switch (mode) {
      case SearchMode.reference:
        return _tryParseReference(trimmed) ??
            InvalidReferenceQuery(raw: trimmed);

      case SearchMode.text:
        return _buildTextQuery(trimmed);

      case SearchMode.auto:
        final reference = _tryParseReference(trimmed);
        if (reference != null) {
          return reference;
        }
        return _buildTextQuery(trimmed);
    }
  }

  ParsedQuery _buildTextQuery(String trimmed) {
    final tokens = tokenizeSearchQuery(trimmed);
    if (tokens.isEmpty) {
      return const EmptyQuery();
    }
    return TextQuery(
      raw: trimmed,
      normalized: tokens.join(' '),
      tokens: tokens,
    );
  }

  ReferenceQuery? _tryParseReference(String trimmed) {
    final match = _referencePattern.firstMatch(trimmed);
    if (match == null) {
      return null;
    }

    final bookKey = _compactKey(match.group(1)!);
    final book = _booksByCompactKey[bookKey];
    if (book == null) {
      return null;
    }

    final chapter = int.tryParse(match.group(2)!);
    if (chapter == null || chapter < 1 || chapter > book.chapters) {
      return null;
    }

    final maxVerse = _maxVersesByChapter[(bookId: book.id, chapter: chapter)];

    int? verse;
    final rawVerse = match.group(3);
    if (rawVerse != null) {
      verse = int.tryParse(rawVerse);
      if (verse == null ||
          verse < 1 ||
          (maxVerse != null && verse > maxVerse)) {
        return null;
      }
    }

    int? endVerse;
    final rawEndVerse = match.group(4);
    if (rawEndVerse != null) {
      endVerse = int.tryParse(rawEndVerse);
      if (endVerse == null ||
          verse == null ||
          endVerse < verse ||
          (maxVerse != null && endVerse > maxVerse)) {
        return null;
      }
    }

    return ReferenceQuery(
      book: book,
      chapter: chapter,
      verse: verse,
      endVerse: endVerse,
    );
  }
}
