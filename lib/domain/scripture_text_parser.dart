import 'input_controller.dart';
import 'models/book.dart';

/// A piece of personal record text, optionally linked to a scripture verse.
class ScriptureTextToken {
  /// Creates a [ScriptureTextToken].
  const ScriptureTextToken({required this.text, this.reference});

  /// Display text of this token (normalized when [reference] is non-null).
  final String text;

  /// Resolved scripture reference when this token is an interactive link.
  final ScriptureReference? reference;

  /// Whether this token should be rendered as a tappable scripture link.
  bool get isReference => reference != null;
}

/// Parsed personal record text with normalized references and link tokens.
class ScriptureTextParseResult {
  /// Creates a [ScriptureTextParseResult].
  const ScriptureTextParseResult({
    required this.tokens,
    required this.normalizedText,
  });

  /// Text fragments in source order, including interactive references.
  final List<ScriptureTextToken> tokens;

  /// Source text with every recognized reference replaced by its full name.
  final String normalizedText;

  /// Number of interactive scripture links found in the text.
  int get referenceCount => tokens.where((token) => token.isReference).length;
}

/// Common Russian book forms that differ from the canonical catalogue names
/// and abbreviations (`Псалмы`, `Эфесянам`, `Деяния`, `Откровение`, `Нав`).
///
/// Keys are normalized with [_bookKey]; values are canonical book ids.
const Map<String, int> russianBookAliases = <String, int>{
  'псалом': 19,
  'иснав': 6,
  'деян': 44,
  'еф': 49,
  'откр': 66,
};

final RegExp _referencePattern = RegExp(
  r'(?<![\p{L}\p{N}])(?:([1-4])\s*)?(\p{L}+(?:\s+\p{L}+){0,2})\.?\s*(\d{1,3})'
  r'(?:\s*:\s*(\d{1,3})|\s+(\d{1,3}))?'
  r'(?:\s*[-–—]\s*(\d{1,3}))?(?![\p{L}\p{N}])',
  unicode: true,
);
final RegExp _spaces = RegExp(r'\s+');
final RegExp _whitespace = RegExp(r'\s');

String _bookKey(String value) => value
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll('.', '')
    .replaceAll(_spaces, '');

/// Common Latin book abbreviations (including the user-facing `MF` form).
const Map<String, int> latinBookAliases = <String, int>{
  'ge': 1,
  'gen': 1,
  'genesis': 1,
  'ex': 2,
  'exo': 2,
  'exod': 2,
  'exodus': 2,
  'lev': 3,
  'le': 3,
  'num': 4,
  'nu': 4,
  'deut': 5,
  'de': 5,
  'josh': 6,
  'jos': 6,
  'judg': 7,
  'jdg': 7,
  'ruth': 8,
  'ru': 8,
  '1sam': 9,
  '1sa': 9,
  '2sam': 10,
  '2sa': 10,
  '1kgs': 11,
  '1ki': 11,
  '1kings': 11,
  '2kgs': 12,
  '2ki': 12,
  '2kings': 12,
  '1chr': 13,
  '1ch': 13,
  '1chron': 13,
  '2chr': 14,
  '2ch': 14,
  '2chron': 14,
  'ezra': 15,
  'ezr': 15,
  'neh': 16,
  'ne': 16,
  'esth': 17,
  'est': 17,
  'job': 18,
  'ps': 19,
  'psa': 19,
  'psalm': 19,
  'prov': 20,
  'pr': 20,
  'eccl': 21,
  'ec': 21,
  'ecc': 21,
  'song': 22,
  'sos': 22,
  'isa': 23,
  'is': 23,
  'jer': 24,
  'lam': 25,
  'ezek': 26,
  'eze': 26,
  'dan': 27,
  'da': 27,
  'hos': 28,
  'joel': 29,
  'joe': 29,
  'amos': 30,
  'amo': 30,
  'obad': 31,
  'ob': 31,
  'jonah': 32,
  'jon': 32,
  'mic': 33,
  'nah': 34,
  'na': 34,
  'hab': 35,
  'zeph': 36,
  'zep': 36,
  'hag': 37,
  'zech': 38,
  'zec': 38,
  'mal': 39,
  'mf': 40,
  'mt': 40,
  'matt': 40,
  'matthew': 40,
  'mk': 41,
  'mark': 41,
  'mar': 41,
  'mr': 41,
  'lk': 42,
  'luke': 42,
  'lu': 42,
  'jn': 43,
  'john': 43,
  'joh': 43,
  'acts': 44,
  'ac': 44,
  'rom': 45,
  'ro': 45,
  '1cor': 46,
  '1co': 46,
  '2cor': 47,
  '2co': 47,
  'gal': 48,
  'ga': 48,
  'eph': 49,
  'phil': 50,
  'php': 50,
  'ph': 50,
  'col': 51,
  '1thess': 52,
  '1th': 52,
  '1thes': 52,
  '2thess': 53,
  '2th': 53,
  '2thes': 53,
  '1tim': 54,
  '1ti': 54,
  '2tim': 55,
  '2ti': 55,
  'tit': 56,
  'phm': 57,
  'philem': 57,
  'heb': 58,
  'jas': 59,
  'james': 59,
  'jam': 59,
  '1pet': 60,
  '1pe': 60,
  '2pet': 61,
  '2pe': 61,
  '1jn': 62,
  '1john': 62,
  '1joh': 62,
  '2jn': 63,
  '2john': 63,
  '2joh': 63,
  '3jn': 64,
  '3john': 64,
  '3joh': 64,
  'jude': 65,
  'jud': 65,
  'rev': 66,
  'revelation': 66,
  'revel': 66,
};

/// A recognized scripture reference inside raw text.
class ScriptureReferenceMatch {
  /// Creates a match spanning `[start, end)` of the raw text.
  const ScriptureReferenceMatch({
    required this.start,
    required this.end,
    required this.text,
    required this.reference,
  });

  /// Start offset in the raw text (inclusive).
  final int start;

  /// End offset in the raw text (exclusive).
  final int end;

  /// Normalized form, for example `Матфея 1:2–3`.
  final String text;

  /// Parsed reference.
  final ScriptureReference reference;
}

/// Returns every recognized scripture reference in [text] with its raw span.
List<ScriptureReferenceMatch> findScriptureReferences(
  String text,
  List<Book> books,
) {
  if (text.isEmpty || books.isEmpty) return const <ScriptureReferenceMatch>[];
  final lookup = _cachedLookup(books);
  final replacements = <ScriptureReferenceMatch>[];
  var position = 0;

  while (position < text.length) {
    final matches = _referencePattern.allMatches(text, position).iterator;
    if (!matches.moveNext()) {
      break;
    }
    final match = matches.current;

    final resolved = _resolveMatch(match, lookup);
    if (resolved != null) {
      replacements.add(
        ScriptureReferenceMatch(
          start: resolved.start,
          end: match.end,
          text: _formatReference(resolved.reference),
          reference: resolved.reference,
        ),
      );
      position = match.end;
      continue;
    }

    // A rejected candidate may have swallowed the start of a valid reference
    // («в 3 Иоанна 1:4»), so resume after its first word.
    final firstWhitespace = _whitespace.firstMatch(text.substring(match.start));
    position = firstWhitespace == null
        ? match.start + 1
        : match.start + firstWhitespace.start + 1;
  }
  return replacements;
}

/// Finds scripture references in [text] and normalizes them to full Russian
/// book names, for example `MF 6 33` → `Матфея 6:33`.
///
/// [books] is the canonical catalogue; Latin aliases such as `MF`, `Mt`,
/// `John` and Russian names/codes/abbreviations are recognized. The function
/// is pure and does not validate verse numbers against imported translations.
ScriptureTextParseResult parseScriptureText(String text, List<Book> books) {
  if (text.isEmpty || books.isEmpty) {
    return ScriptureTextParseResult(
      tokens: <ScriptureTextToken>[
        if (text.isNotEmpty) ScriptureTextToken(text: text),
      ],
      normalizedText: text,
    );
  }

  // Record cards and editors re-read their lines on every rebuild and when
  // scrolling them back into view, so parsed lines are memoized per catalogue
  // instance. The cache is bounded to keep long editing sessions light.
  var cache = _parseCache[books];
  if (cache == null) {
    cache = <String, ScriptureTextParseResult>{};
    _parseCache[books] = cache;
  }
  final cached = cache[text];
  if (cached != null) {
    return cached;
  }
  final result = _parseScriptureTextUncached(text, books);
  if (cache.length >= _maxParseCacheEntries) {
    cache.clear();
  }
  cache[text] = result;
  return result;
}

ScriptureTextParseResult _parseScriptureTextUncached(
  String text,
  List<Book> books,
) {
  final replacements = findScriptureReferences(text, books);

  if (replacements.isEmpty) {
    return ScriptureTextParseResult(
      tokens: <ScriptureTextToken>[ScriptureTextToken(text: text)],
      normalizedText: text,
    );
  }

  final tokens = <ScriptureTextToken>[];
  final normalized = StringBuffer();
  var cursor = 0;
  for (final replacement in replacements) {
    if (replacement.start > cursor) {
      final plain = text.substring(cursor, replacement.start);
      tokens.add(ScriptureTextToken(text: plain));
      normalized.write(plain);
    }
    tokens.add(
      ScriptureTextToken(
        text: replacement.text,
        reference: replacement.reference,
      ),
    );
    normalized.write(replacement.text);
    cursor = replacement.end;
  }
  if (cursor < text.length) {
    final tail = text.substring(cursor);
    tokens.add(ScriptureTextToken(text: tail));
    normalized.write(tail);
  }

  return ScriptureTextParseResult(
    tokens: List<ScriptureTextToken>.unmodifiable(tokens),
    normalizedText: normalized.toString(),
  );
}

/// Returns [text] with every recognized scripture reference replaced by its
/// full Russian book name and `chapter:verse` form.
String normalizeScriptureText(String text, List<Book> books) {
  return parseScriptureText(text, books).normalizedText;
}

// Catalogues are treated as immutable once passed in: callers build a new list
// when the translation or localization changes.
final Expando<Map<String, Book>> _lookupCache = Expando<Map<String, Book>>(
  'scriptureLookup',
);
final Expando<Map<String, ScriptureTextParseResult>> _parseCache =
    Expando<Map<String, ScriptureTextParseResult>>('scriptureParse');
const int _maxParseCacheEntries = 512;

Map<String, Book> _cachedLookup(List<Book> books) {
  var lookup = _lookupCache[books];
  if (lookup == null) {
    lookup = _buildLookup(books);
    _lookupCache[books] = lookup;
  }
  return lookup;
}

Map<String, Book> _buildLookup(List<Book> books) {
  final lookup = <String, Book>{};
  final byId = <int, Book>{};
  for (final book in books) {
    byId[book.id] = book;
    lookup.putIfAbsent(_bookKey(book.abbr), () => book);
    lookup.putIfAbsent(_bookKey(book.code), () => book);
  }
  for (final book in books) {
    lookup.putIfAbsent(_bookKey(book.name), () => book);
  }
  for (final entry in latinBookAliases.entries) {
    final book = byId[entry.value];
    if (book != null) {
      lookup.putIfAbsent(entry.key, () => book);
    }
  }
  for (final entry in russianBookAliases.entries) {
    final book = byId[entry.value];
    if (book != null) {
      lookup.putIfAbsent(entry.key, () => book);
    }
  }
  return lookup;
}

class _ResolvedMatch {
  const _ResolvedMatch({required this.reference, required this.start});

  final ScriptureReference reference;

  /// Start offset of the recognized reference, excluding swallowed preceding
  /// words such as «Утром прочитай» before `MF 6 33`.
  final int start;
}

_ResolvedMatch? _resolveMatch(RegExpMatch match, Map<String, Book> lookup) {
  final number = match.group(1);
  final wordsGroup = match.group(2)!;
  final matchedText = match.group(0)!;
  final group2SearchFrom = number == null ? 0 : number.length;
  final group2Offset = matchedText.indexOf(wordsGroup, group2SearchFrom);
  final group2Start = match.start + group2Offset;
  final words = wordsGroup.split(_spaces);
  final wordMatches = RegExp(
    r'\p{L}+',
    unicode: true,
  ).allMatches(wordsGroup).toList();

  Book? book;
  var referenceStart = match.start;
  var matchedWithNumber = false;
  for (var take = words.length; take >= 1 && book == null; take--) {
    final tail = words.sublist(words.length - take).join();
    if (number != null && take == words.length) {
      book = lookup[_bookKey('$number$tail')];
      if (book != null) {
        referenceStart = match.start;
        matchedWithNumber = true;
      }
    }
    book ??= lookup[_bookKey(tail)];
    if (book != null && !matchedWithNumber) {
      final firstWord = wordMatches[wordMatches.length - take];
      referenceStart = group2Start + firstWord.start;
    }
  }
  if (book == null) {
    return null;
  }

  final chapter = int.parse(match.group(3)!);
  if (chapter < 1 || chapter > book.chapters) {
    return null;
  }

  final rawVerse = match.group(4) ?? match.group(5);
  if (rawVerse == null) {
    return _ResolvedMatch(
      reference: ScriptureReference(book: book, chapter: chapter),
      start: referenceStart,
    );
  }
  final verse = int.parse(rawVerse);
  if (verse < 1) {
    return null;
  }

  final rawEnd = match.group(6);
  final end = rawEnd == null ? null : int.parse(rawEnd);
  final validEnd = end != null && end > verse;
  return _ResolvedMatch(
    reference: ScriptureReference(
      book: book,
      chapter: chapter,
      verse: verse,
      endVerse: validEnd ? end : null,
    ),
    start: referenceStart,
  );
}

String _formatReference(ScriptureReference reference) {
  final name = reference.book.name;
  final verse = reference.verse;
  if (verse == null) {
    return '$name ${reference.chapter}';
  }
  final end = reference.endVerse;
  if (end == null) {
    return '$name ${reference.chapter}:$verse';
  }
  return '$name ${reference.chapter}:$verse–$end';
}
