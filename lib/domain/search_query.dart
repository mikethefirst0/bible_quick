import 'search_snippet.dart';
import 'text_normalizer.dart';

/// Light Russian stemmer used by full-text search.
///
/// Strips the longest common inflectional ending (reflexive `ся/сь` first)
/// while keeping a stem of at least [minStem] letters. Words not longer than
/// [minStem] are returned unchanged. Input must already be normalized
/// (lowercase, `ё -> е`).
String stemRussianWord(String word, {int minStem = 3}) {
  if (word.length <= minStem || !_cyrillic.hasMatch(word)) {
    return word;
  }
  var w = word;
  for (final reflexive in const <String>['ся', 'сь']) {
    if (w.endsWith(reflexive) && w.length - reflexive.length >= minStem + 1) {
      w = w.substring(0, w.length - reflexive.length);
      break;
    }
  }
  for (final ending in _endings) {
    if (w.endsWith(ending) && w.length - ending.length >= minStem) {
      w = w.substring(0, w.length - ending.length);
      break;
    }
  }
  while (w.length > minStem && (w.endsWith('ь') || w.endsWith('й'))) {
    w = w.substring(0, w.length - 1);
  }
  return w;
}

/// Returns stem variants for [word]: the stem itself plus a variant without
/// a fleeting vowel (`любов -> любв`, `отец -> отц`) when applicable.
List<String> russianStemVariants(String word) {
  final stem = stemRussianWord(word);
  final variants = <String>[stem];
  if (stem.length >= 4) {
    final last = stem[stem.length - 1];
    final vowel = stem[stem.length - 2];
    final beforeVowel = stem[stem.length - 3];
    if ((vowel == 'о' || vowel == 'е') &&
        _consonants.contains(last) &&
        _consonants.contains(beforeVowel)) {
      variants.add(stem.substring(0, stem.length - 2) + last);
    }
  }
  if (stem.length >= 3 && stem.length < word.length) {
    final last = stem[stem.length - 1];
    final prev = stem[stem.length - 2];
    if (_consonants.contains(last) && _consonants.contains(prev)) {
      final head = stem.substring(0, stem.length - 1);
      variants
        ..add('$headо$last')
        ..add('$headе$last');
    }
  }
  return variants;
}

final RegExp _cyrillic = RegExp('[а-я]');
const String _consonants = 'бвгджзклмнпрстфхцчшщ';

/// Endings ordered from longest to shortest so the longest match wins.
final List<String> _endings = () {
  final list = <String>[
    // adjectives / participles
    'ейшими', 'айшими', 'ующими', 'ающими', 'яющими',
    'ими', 'ыми', 'его', 'ого', 'ему', 'ому', 'ую', 'юю', 'ая', 'яя',
    'ое', 'ее', 'ые', 'ие', 'ый', 'ий', 'ой', 'ых', 'их', 'ым', 'им',
    // verbs
    'ать',
    'ять',
    'ить',
    'еть',
    'ыть',
    'уть',
    'ивши',
    'ывши',
    'вши',
    'ешь',
    'ете',
    'ишь',
    'ите',
    'ует',
    'уют',
    'ает', 'ают', 'яет', 'яют', 'ило', 'ыло', 'ила', 'ыла', 'или', 'ыли',
    'ала', 'али', 'ало', 'яла', 'яли', 'ело', 'ела', 'ели',
    'ют', 'ят', 'ет', 'ит', 'ем', 'ть', 'ти', 'ил', 'ыл', 'ал', 'ял', 'ел',
    'ла', 'ло', 'ли',
    // nouns
    'иями', 'ями', 'ами', 'иях', 'ях', 'ах', 'ов', 'ев', 'ей', 'ам', 'ям',
    'ом', 'ою', 'ею', 'ью', 'ия', 'ье', 'ья', 'ию', 'ии',
    'а', 'я', 'о', 'е', 'у', 'ю', 'ы', 'и', 'ь', 'й',
  ];
  list.sort((a, b) => b.length.compareTo(a.length));
  return List<String>.unmodifiable(list);
}();

/// Part of the canon a full-text search is limited to.
enum SearchScope {
  /// Whole Bible.
  all(1, 66),

  /// Hebrew-Aramaic Scriptures (Genesis–Malachi).
  oldTestament(1, 39),

  /// Christian Greek Scriptures (Matthew–Revelation).
  newTestament(40, 66);

  const SearchScope(this.firstBookId, this.lastBookId);

  /// First book id included.
  final int firstBookId;

  /// Last book id included.
  final int lastBookId;
}

/// One word of a compiled search query.
class SearchTerm {
  /// Creates a [SearchTerm].
  const SearchTerm({
    required this.word,
    required this.prefixes,
    required this.exact,
  });

  /// Normalized word as typed.
  final String word;

  /// Normalized prefixes; a text word matches when it starts with any.
  final List<String> prefixes;

  /// Whether only the exact word form matches (short words, quoted phrases).
  final bool exact;

  /// Whether normalized [textWord] matches this term.
  bool matches(String textWord) {
    if (exact) {
      return textWord == word;
    }
    for (final p in prefixes) {
      if (textWord.startsWith(p)) {
        return true;
      }
    }
    return false;
  }
}

/// Parsed, ready-to-run full-text query shared by SQL, ranking and
/// highlighting so all three always agree.
class CompiledSearchQuery {
  CompiledSearchQuery._(this.terms, this.phrases, this.normalized);

  /// Compiles [raw] user input. Text inside double quotes (`"..."`, `«...»`)
  /// is an exact phrase; other words match all their word forms when
  /// [allWordForms] is `true`, or by plain prefix otherwise.
  ///
  /// Returns `null` when [raw] contains no searchable words.
  static CompiledSearchQuery? compile(String raw, {bool allWordForms = true}) {
    final terms = <SearchTerm>[];
    final phrases = <List<String>>[];
    final unified = raw.replaceAll('«', '"').replaceAll('»', '"');
    final parts = unified.split('"');
    for (var i = 0; i < parts.length; i++) {
      final words = tokenizeSearchQuery(parts[i]);
      if (words.isEmpty) {
        continue;
      }
      final quoted = i.isOdd && i < parts.length - 1;
      if (quoted && words.length > 1) {
        phrases.add(words);
      }
      for (final word in words) {
        if (terms.any((t) => t.word == word && t.exact == quoted)) {
          continue;
        }
        if (quoted || word.length <= 2) {
          terms.add(
            SearchTerm(word: word, prefixes: <String>[word], exact: true),
          );
        } else if (allWordForms) {
          final variants = <String>{word, ...russianStemVariants(word)};
          final minimal = variants
              .where((v) => !variants.any((o) => o != v && v.startsWith(o)))
              .toList(growable: false);
          terms.add(SearchTerm(word: word, prefixes: minimal, exact: false));
        } else {
          terms.add(
            SearchTerm(word: word, prefixes: <String>[word], exact: false),
          );
        }
      }
    }
    if (terms.isEmpty) {
      return null;
    }
    final normalized = terms.map((t) => t.word).join(' ');
    return CompiledSearchQuery._(
      List<SearchTerm>.unmodifiable(terms),
      List<List<String>>.unmodifiable(phrases),
      normalized,
    );
  }

  /// Query terms (each must be present in a matching verse).
  final List<SearchTerm> terms;

  /// Exact phrases (sequences of normalized words) that must be present.
  final List<List<String>> phrases;

  /// Space-joined normalized words of the query.
  final String normalized;

  /// SQLite FTS4 standard-syntax MATCH expression. `OR` binds tighter than
  /// the implicit `AND`, so `a* OR b* c*` means `(a* OR b*) AND c*`.
  String toFts4Match() {
    final parts = <String>[
      for (final phrase in phrases) '"${phrase.join(' ')}"',
      for (final term in terms)
        if (term.exact)
          term.word
        else
          term.prefixes.map((p) => '$p*').join(' OR '),
    ];
    return parts.join(' ');
  }

  /// Whether normalized verse text satisfies every term and phrase.
  bool matchesNormalized(String textNorm) {
    final words = _split(textNorm);
    for (final term in terms) {
      if (!words.any(term.matches)) {
        return false;
      }
    }
    for (final phrase in phrases) {
      if (_indexOfPhrase(words, phrase) < 0) {
        return false;
      }
    }
    return true;
  }

  /// Relevance score for normalized verse text (higher is better).
  double score(String textNorm) {
    final words = _split(textNorm);
    if (words.isEmpty) {
      return 0;
    }
    var score = 0.0;
    final allWords = normalized.split(' ');
    if (allWords.length > 1 && _indexOfPhrase(words, allWords) >= 0) {
      score += 100;
    }
    score += 40.0 * phrases.length;

    final positions = <List<int>>[];
    for (final term in terms) {
      final hits = <int>[];
      var exactSeen = false;
      for (var i = 0; i < words.length; i++) {
        if (term.matches(words[i])) {
          hits.add(i);
          if (words[i] == term.word) {
            exactSeen = true;
          }
        }
      }
      score += exactSeen ? 10 : 5;
      score += (hits.length - 1).clamp(0, 3) * 1.0;
      positions.add(hits);
    }

    if (positions.length > 1 && positions.every((p) => p.isNotEmpty)) {
      final span = _minimalWindow(positions);
      score += 20.0 * (positions.length - 1) / span;
    }
    score -= words.length / 40.0;
    return score;
  }

  /// Character ranges of query words inside display [verseText].
  List<HighlightRange> findMatches(String verseText) {
    final ranges = <HighlightRange>[];
    for (final m in _displayWord.allMatches(verseText)) {
      final norm = normalizeSearchText(m.group(0)!);
      if (norm.isEmpty) {
        continue;
      }
      if (terms.any((t) => t.matches(norm))) {
        ranges.add(HighlightRange(m.start, m.end));
      }
    }
    return ranges;
  }

  static final RegExp _displayWord = RegExp(
    r'[\p{L}\p{N}\u0301]+',
    unicode: true,
  );

  static List<String> _split(String textNorm) => textNorm.isEmpty
      ? const <String>[]
      : textNorm.split(' ').where((w) => w.isNotEmpty).toList(growable: false);

  static int _indexOfPhrase(List<String> words, List<String> phrase) {
    if (phrase.isEmpty || phrase.length > words.length) {
      return -1;
    }
    for (var i = 0; i <= words.length - phrase.length; i++) {
      var ok = true;
      for (var j = 0; j < phrase.length; j++) {
        if (words[i + j] != phrase[j]) {
          ok = false;
          break;
        }
      }
      if (ok) {
        return i;
      }
    }
    return -1;
  }

  /// Smallest number of words spanning at least one hit of every term.
  static int _minimalWindow(List<List<int>> positions) {
    final events = <({int pos, int term})>[
      for (var t = 0; t < positions.length; t++)
        for (final p in positions[t]) (pos: p, term: t),
    ]..sort((a, b) => a.pos.compareTo(b.pos));
    final counts = List<int>.filled(positions.length, 0);
    var covered = 0;
    var best = 1 << 30;
    var left = 0;
    for (var right = 0; right < events.length; right++) {
      if (counts[events[right].term]++ == 0) {
        covered++;
      }
      while (covered == positions.length) {
        final width = events[right].pos - events[left].pos + 1;
        if (width < best) {
          best = width;
        }
        if (--counts[events[left].term] == 0) {
          covered--;
        }
        left++;
      }
    }
    return best == 1 << 30 ? 1 : best;
  }
}
