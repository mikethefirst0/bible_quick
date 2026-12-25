import 'models/book.dart';

/// Normalizes a book code or prefix for case-insensitive matching.
String normalizeBookCode(String input) => input.trim().toUpperCase();

/// Result of searching books by a code prefix.
class BookPrefixSearchResult {
  /// Creates a [BookPrefixSearchResult].
  BookPrefixSearchResult({
    required this.normalizedPrefix,
    required List<Book> matches,
    required this.exactMatch,
    required Set<String> nextCharacters,
  }) : matches = List<Book>.unmodifiable(matches),
       nextCharacters = Set<String>.unmodifiable(nextCharacters);

  /// Normalized prefix used for the search.
  final String normalizedPrefix;

  /// All books whose normalized code starts with [normalizedPrefix].
  final List<Book> matches;

  /// Book whose normalized code equals [normalizedPrefix], if any.
  final Book? exactMatch;

  /// Valid next characters that can continue [normalizedPrefix].
  final Set<String> nextCharacters;

  /// Whether exactly one book matches the prefix.
  bool get isUniqueMatch => matches.length == 1;

  /// Whether multiple books match the prefix.
  bool get isAmbiguous => matches.length > 1;

  /// Whether no books match the prefix.
  bool get hasNoMatches => matches.isEmpty;

  /// Returns the resolved book only when the match is unambiguous.
  Book? get resolvedBook => isUniqueMatch ? matches.first : null;
}

/// Pure functions for filtering and resolving books by quick-input code.
abstract final class BookCodeSearch {
  /// Returns all books whose code starts with [prefix] in input order.
  static List<Book> filterByPrefix(List<Book> books, String prefix) {
    final normalized = normalizeBookCode(prefix);
    if (normalized.isEmpty) {
      return List<Book>.unmodifiable(books);
    }
    return List<Book>.unmodifiable(
      books.where(
        (book) => normalizeBookCode(book.code).startsWith(normalized),
      ),
    );
  }

  /// Returns the book whose normalized code equals [code], or `null`.
  static Book? findExactByCode(List<Book> books, String code) {
    final normalized = normalizeBookCode(code);
    if (normalized.isEmpty) {
      return null;
    }
    for (final book in books) {
      if (normalizeBookCode(book.code) == normalized) {
        return book;
      }
    }
    return null;
  }

  /// Searches [books] by [prefix] and computes valid next characters.
  static BookPrefixSearchResult searchPrefix(List<Book> books, String prefix) {
    final normalized = normalizeBookCode(prefix);
    final matches = filterByPrefix(books, normalized);
    final nextChars = <String>{};
    Book? exactMatch;

    for (final book in matches) {
      final code = normalizeBookCode(book.code);
      if (code == normalized) {
        exactMatch = book;
      }
      if (code.length > normalized.length) {
        nextChars.add(code[normalized.length]);
      }
    }

    return BookPrefixSearchResult(
      normalizedPrefix: normalized,
      matches: matches,
      exactMatch: exactMatch,
      nextCharacters: nextChars,
    );
  }

  /// Extracts all distinct sorted non-digit characters used across [books] codes.
  static List<String> extractBookCodeLetters(List<Book> books) {
    final letterSet = <String>{};
    for (final book in books) {
      for (final rune in book.code.toUpperCase().runes) {
        final ch = String.fromCharCode(rune);
        if (ch.compareTo('0') >= 0 && ch.compareTo('9') <= 0) {
          continue;
        }
        letterSet.add(ch);
      }
    }
    final list = letterSet.toList()..sort();
    return List<String>.unmodifiable(list);
  }
}
