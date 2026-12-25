import 'memorization/memory_models.dart';
import 'models/bible_translation.dart';

/// Canonical scripture coordinate `(bookId, chapter, verse)` used for
/// cross-translation versification mapping.
class VerseRef {
  /// Creates a [VerseRef].
  const VerseRef({
    required this.bookId,
    required this.chapter,
    required this.verse,
  });

  /// Canonical book ID (`1..66`).
  final int bookId;

  /// 1-based chapter number in the source/target translation.
  final int chapter;

  /// 1-based verse number in the source/target translation.
  final int verse;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is VerseRef &&
        other.bookId == bookId &&
        other.chapter == chapter &&
        other.verse == verse;
  }

  @override
  int get hashCode => Object.hash(bookId, chapter, verse);

  @override
  String toString() => 'VerseRef($bookId $chapter:$verse)';
}

/// Synodal Psalm numbers (1..150) whose Hebrew superscription takes 2 numbered
/// verses in the Russian Synodal translation (`russyn.epub`).
const Set<int> _synPsalmsOffset2 = <int>{50, 51, 53, 59};

/// Synodal Psalm numbers (1..150) whose Hebrew superscription takes 1 numbered
/// verse (`verse 1`) in the Russian Synodal translation (`russyn.epub`).
const Set<int> _synPsalmsOffset1 = <int>{
  3,
  4,
  5,
  6,
  7,
  8,
  11,
  17,
  18,
  19,
  20,
  21,
  29,
  30,
  33,
  35,
  37,
  38,
  39,
  40,
  41,
  43,
  44,
  45,
  46,
  47,
  48,
  52,
  54,
  55,
  56,
  57,
  58,
  60,
  61,
  62,
  63,
  64,
  66,
  67,
  68,
  69,
  74,
  75,
  76,
  79,
  80,
  82,
  83,
  84,
  87,
  88,
  89,
  91,
  101,
  107,
  139,
};

/// Converts [ref] between [from] (`NWT` or `Synodal`) and [to] accounting for
/// Russian Synodal vs Masoretic/NA28 chapter and verse numbering differences.
VerseRef convertVerseReference(
  VerseRef ref, {
  required BibleTranslation from,
  required BibleTranslation to,
}) {
  // Восточный перевод and СРП follow Synodal numbering except the Romans
  // doxology, which they place at 16:25-27 like NWT (EPUB_SPEC 7.3, 8.4).
  final doxology = _romansDoxology(ref, from: from, to: to);
  if (doxology != null) return doxology;
  final fromSynodal = from.usesSynodalVersification;
  final toSynodal = to.usesSynodalVersification;
  if (fromSynodal == toSynodal) {
    return ref;
  }
  final safeChapter = ref.chapter < 1 ? 1 : ref.chapter;
  final safeVerse = ref.verse < 1 ? 1 : ref.verse;

  if (!fromSynodal && toSynodal) {
    return _nwtToSynodal(ref.bookId, safeChapter, safeVerse);
  }
  return _synodalToNwt(ref.bookId, safeChapter, safeVerse);
}

VerseRef? _romansDoxology(
  VerseRef ref, {
  required BibleTranslation from,
  required BibleTranslation to,
}) {
  if (ref.bookId != 45 || from == to) return null;
  final fromSynodalOnly = from == BibleTranslation.synodal;
  final toSynodalOnly = to == BibleTranslation.synodal;
  // Source places the doxology at 16:25-27 (NWT, ВП, СРП).
  if (!fromSynodalOnly && ref.chapter == 16 && ref.verse >= 25) {
    return toSynodalOnly
        ? VerseRef(bookId: 45, chapter: 14, verse: ref.verse - 1)
        : ref;
  }
  // Synodal 14:24-26 maps to 16:25-27 everywhere else.
  if (fromSynodalOnly &&
      !toSynodalOnly &&
      ref.chapter == 14 &&
      ref.verse >= 24) {
    return VerseRef(bookId: 45, chapter: 16, verse: ref.verse + 1);
  }
  return null;
}

/// Maps [card] from NWT coordinates into [translation], converting chapter and
/// verse numbers and deduplicating merged verses while preserving [MemoryCard.id].
MemoryCard localizeMemoryCardForTranslation(
  MemoryCard card,
  BibleTranslation translation,
) {
  if (!translation.usesSynodalVersification || card.verses.isEmpty) {
    return card;
  }

  final mappedFirst = convertVerseReference(
    VerseRef(
      bookId: card.bookId,
      chapter: card.chapter,
      verse: card.verses.first,
    ),
    from: BibleTranslation.nwt,
    to: translation,
  );
  final mappedVerses = <int>[];
  for (final v in card.verses) {
    final converted = convertVerseReference(
      VerseRef(bookId: card.bookId, chapter: card.chapter, verse: v),
      from: BibleTranslation.nwt,
      to: translation,
    );
    if (converted.chapter == mappedFirst.chapter &&
        !mappedVerses.contains(converted.verse)) {
      mappedVerses.add(converted.verse);
    }
  }
  if (mappedVerses.isEmpty) {
    mappedVerses.add(mappedFirst.verse);
  }
  mappedVerses.sort();

  return MemoryCard(
    id: card.id,
    bookId: card.bookId,
    chapter: mappedFirst.chapter,
    verses: List<int>.unmodifiable(mappedVerses),
    topicIds: card.topicIds,
    truthNumbers: card.truthNumbers,
    truthSummaries: card.truthSummaries,
  );
}

VerseRef _nwtToSynodal(int bookId, int c, int v) {
  switch (bookId) {
    case 4: // Числа
      if (c == 29 && v == 40) {
        return const VerseRef(bookId: 4, chapter: 30, verse: 1);
      }
      if (c == 30) return VerseRef(bookId: 4, chapter: 30, verse: v + 1);
    case 9: // 1 Самуила -> 1 Царств
      if (c == 23 && v == 29) {
        return const VerseRef(bookId: 9, chapter: 24, verse: 1);
      }
      if (c == 24) return VerseRef(bookId: 9, chapter: 24, verse: v + 1);
    case 18: // Иов
      if (c == 40 && v <= 5) {
        return VerseRef(bookId: 18, chapter: 39, verse: v + 30);
      }
      if (c == 40 && v >= 6) {
        return VerseRef(bookId: 18, chapter: 40, verse: v - 5);
      }
      if (c == 41 && v <= 8) {
        return VerseRef(bookId: 18, chapter: 40, verse: v + 19);
      }
      if (c == 41 && v >= 9) {
        return VerseRef(bookId: 18, chapter: 41, verse: v - 8);
      }
    case 19: // Псалмы -> Псалтирь
      return _nwtPsalmToSynodal(c, v);
    case 22: // Песнь песней
      if (c == 6 && v == 13) {
        return const VerseRef(bookId: 22, chapter: 7, verse: 1);
      }
      if (c == 7) return VerseRef(bookId: 22, chapter: 7, verse: v + 1);
    case 27: // Даниил
      if (c == 4 && v <= 3) {
        return VerseRef(bookId: 27, chapter: 3, verse: v + 30);
      }
      if (c == 4 && v >= 4) {
        return VerseRef(bookId: 27, chapter: 4, verse: v - 3);
      }
    case 32: // Иона
      if (c == 1 && v == 17) {
        return const VerseRef(bookId: 32, chapter: 2, verse: 1);
      }
      if (c == 2) return VerseRef(bookId: 32, chapter: 2, verse: v + 1);
    case 44: // Деяния
      if (c == 19 && v >= 41) {
        return const VerseRef(bookId: 44, chapter: 19, verse: 40);
      }
    case 45: // Римлянам
      if (c == 16 && v >= 25 && v <= 27) {
        return VerseRef(bookId: 45, chapter: 14, verse: v - 1);
      }
    case 47: // 2 Коринфянам
      if (c == 13 && v >= 13) {
        return VerseRef(bookId: 47, chapter: 13, verse: v - 1);
      }
    case 64: // 3 Иоанна
      if (c == 1 && v >= 15) {
        return const VerseRef(bookId: 64, chapter: 1, verse: 15);
      }
  }
  return VerseRef(bookId: bookId, chapter: c, verse: v);
}

VerseRef _synodalToNwt(int bookId, int c, int v) {
  switch (bookId) {
    case 4: // Числа
      if (c == 30 && v == 1) {
        return const VerseRef(bookId: 4, chapter: 29, verse: 40);
      }
      if (c == 30 && v >= 2) {
        return VerseRef(bookId: 4, chapter: 30, verse: v - 1);
      }
    case 9: // 1 Царств -> 1 Самуила
      if (c == 20 && v >= 43) {
        return const VerseRef(bookId: 9, chapter: 20, verse: 42);
      }
      if (c == 24 && v == 1) {
        return const VerseRef(bookId: 9, chapter: 23, verse: 29);
      }
      if (c == 24 && v >= 2) {
        return VerseRef(bookId: 9, chapter: 24, verse: v - 1);
      }
    case 18: // Иов
      if (c == 39 && v >= 31) {
        return VerseRef(bookId: 18, chapter: 40, verse: v - 30);
      }
      if (c == 40 && v <= 19) {
        return VerseRef(bookId: 18, chapter: 40, verse: v + 5);
      }
      if (c == 40 && v >= 20) {
        return VerseRef(bookId: 18, chapter: 41, verse: v - 19);
      }
      if (c == 41) return VerseRef(bookId: 18, chapter: 41, verse: v + 8);
    case 19: // Псалтирь -> Псалмы
      return _synodalPsalmToNwt(c, v);
    case 22: // Песнь Песней
      if (c == 7 && v == 1) {
        return const VerseRef(bookId: 22, chapter: 6, verse: 13);
      }
      if (c == 7 && v >= 2) {
        return VerseRef(bookId: 22, chapter: 7, verse: v - 1);
      }
    case 27: // Даниил
      if (c == 3 && v >= 31) {
        return VerseRef(bookId: 27, chapter: 4, verse: v - 30);
      }
      if (c == 4) return VerseRef(bookId: 27, chapter: 4, verse: v + 3);
    case 32: // Иона
      if (c == 2 && v == 1) {
        return const VerseRef(bookId: 32, chapter: 1, verse: 17);
      }
      if (c == 2 && v >= 2) {
        return VerseRef(bookId: 32, chapter: 2, verse: v - 1);
      }
    case 44: // Деяния
      if (c == 19 && v >= 40) {
        return const VerseRef(bookId: 44, chapter: 19, verse: 40);
      }
    case 45: // Римлянам
      if (c == 14 && v >= 24 && v <= 26) {
        return VerseRef(bookId: 45, chapter: 16, verse: v + 1);
      }
    case 47: // 2 Коринфянам
      if (c == 13 && v == 12) {
        return const VerseRef(bookId: 47, chapter: 13, verse: 12);
      }
      if (c == 13 && v >= 13) {
        return VerseRef(bookId: 47, chapter: 13, verse: v + 1);
      }
    case 64: // 3 Иоанна
      if (c == 1 && v >= 15) {
        return const VerseRef(bookId: 64, chapter: 1, verse: 14);
      }
  }
  return VerseRef(bookId: bookId, chapter: c, verse: v);
}

VerseRef _nwtPsalmToSynodal(int c, int v) {
  if (c == 9) return VerseRef(bookId: 19, chapter: 9, verse: v + 1);
  if (c == 10) return VerseRef(bookId: 19, chapter: 9, verse: v + 21);
  if (c == 13) {
    // Synodal 12 merges NWT 13:5 & 13:6 into Synodal 12:6 and puts heading at v1.
    if (v <= 4) return VerseRef(bookId: 19, chapter: 12, verse: v + 1);
    return const VerseRef(bookId: 19, chapter: 12, verse: 6);
  }
  if (c == 87) {
    // Synodal 86 has heading at v1 and combines NWT 87:1+2 at Synodal 86:2.
    if (v <= 2) return const VerseRef(bookId: 19, chapter: 86, verse: 2);
    return VerseRef(bookId: 19, chapter: 86, verse: v);
  }
  if (c == 114) return VerseRef(bookId: 19, chapter: 113, verse: v);
  if (c == 115) return VerseRef(bookId: 19, chapter: 113, verse: v + 8);
  if (c == 116) {
    if (v <= 9) return VerseRef(bookId: 19, chapter: 114, verse: v);
    return VerseRef(bookId: 19, chapter: 115, verse: v - 9);
  }
  if (c == 147) {
    if (v <= 11) return VerseRef(bookId: 19, chapter: 146, verse: v);
    return VerseRef(bookId: 19, chapter: 147, verse: v - 11);
  }

  final int synCh;
  if (c >= 11 && c <= 113) {
    synCh = c - 1;
  } else if (c >= 117 && c <= 146) {
    synCh = c - 1;
  } else {
    synCh = c;
  }

  final offset = _synPsalmsOffset2.contains(synCh)
      ? 2
      : _synPsalmsOffset1.contains(synCh)
      ? 1
      : 0;
  return VerseRef(bookId: 19, chapter: synCh, verse: v + offset);
}

VerseRef _synodalPsalmToNwt(int c, int v) {
  if (c == 9) {
    if (v <= 21) {
      return VerseRef(bookId: 19, chapter: 9, verse: v <= 1 ? 1 : v - 1);
    }
    return VerseRef(bookId: 19, chapter: 10, verse: v - 21);
  }
  if (c == 12) {
    if (v <= 1) return const VerseRef(bookId: 19, chapter: 13, verse: 1);
    if (v <= 5) return VerseRef(bookId: 19, chapter: 13, verse: v - 1);
    return const VerseRef(bookId: 19, chapter: 13, verse: 5);
  }
  if (c == 86) {
    if (v <= 2) return const VerseRef(bookId: 19, chapter: 87, verse: 1);
    return VerseRef(bookId: 19, chapter: 87, verse: v);
  }
  if (c == 113) {
    if (v <= 8) return VerseRef(bookId: 19, chapter: 114, verse: v);
    return VerseRef(bookId: 19, chapter: 115, verse: v - 8);
  }
  if (c == 114) return VerseRef(bookId: 19, chapter: 116, verse: v);
  if (c == 115) return VerseRef(bookId: 19, chapter: 116, verse: v + 9);
  if (c == 146) return VerseRef(bookId: 19, chapter: 147, verse: v);
  if (c == 147) return VerseRef(bookId: 19, chapter: 147, verse: v + 11);

  final int nwtCh;
  if (c >= 10 && c <= 112) {
    nwtCh = c + 1;
  } else if (c >= 116 && c <= 145) {
    nwtCh = c + 1;
  } else {
    nwtCh = c;
  }

  final offset = _synPsalmsOffset2.contains(c)
      ? 2
      : _synPsalmsOffset1.contains(c)
      ? 1
      : 0;
  final nwtVerse = v <= offset ? 1 : v - offset;
  return VerseRef(bookId: 19, chapter: nwtCh, verse: nwtVerse);
}
