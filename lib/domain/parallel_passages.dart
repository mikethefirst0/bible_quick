import 'models/bible_translation.dart';
import 'versification_mapper.dart';

typedef _RawRef = ({int b, int c, int v});

VerseRef _toRef(_RawRef r) => VerseRef(bookId: r.b, chapter: r.c, verse: r.v);

/// Groups of canonically equivalent or strongly parallel NWT verse coordinates.
///
/// Stored strictly as numerical `(bookId, chapter, verse)` tuples with zero
/// Bible text, then mapped dynamically into the active [BibleTranslation].
const List<List<_RawRef>> _parallelGroups = <List<_RawRef>>[
  // Creation & Word
  <_RawRef>[
    (b: 1, c: 1, v: 1),
    (b: 43, c: 1, v: 1),
    (b: 51, c: 1, v: 16),
    (b: 58, c: 11, v: 3),
    (b: 66, c: 4, v: 11),
  ],
  <_RawRef>[
    (b: 1, c: 1, v: 26),
    (b: 1, c: 1, v: 27),
    (b: 40, c: 19, v: 4),
    (b: 41, c: 10, v: 6),
  ],
  <_RawRef>[
    (b: 1, c: 2, v: 24),
    (b: 40, c: 19, v: 5),
    (b: 41, c: 10, v: 7),
    (b: 46, c: 6, v: 16),
    (b: 49, c: 5, v: 31),
  ],
  <_RawRef>[
    (b: 1, c: 3, v: 15),
    (b: 45, c: 16, v: 20),
    (b: 66, c: 12, v: 9),
    (b: 66, c: 20, v: 2),
  ],
  <_RawRef>[
    (b: 1, c: 12, v: 3),
    (b: 1, c: 22, v: 18),
    (b: 44, c: 3, v: 25),
    (b: 48, c: 3, v: 8),
    (b: 48, c: 3, v: 16),
  ],
  <_RawRef>[
    (b: 1, c: 15, v: 6),
    (b: 45, c: 4, v: 3),
    (b: 48, c: 3, v: 6),
    (b: 59, c: 2, v: 23),
  ],

  // God's name, justice & partiality
  <_RawRef>[
    (b: 2, c: 3, v: 15),
    (b: 19, c: 83, v: 18),
    (b: 23, c: 42, v: 8),
    (b: 24, c: 10, v: 10),
    (b: 45, c: 10, v: 13),
  ],
  <_RawRef>[
    (b: 5, c: 10, v: 17),
    (b: 44, c: 10, v: 34),
    (b: 44, c: 10, v: 35),
    (b: 45, c: 2, v: 11),
  ],
  <_RawRef>[(b: 5, c: 32, v: 4), (b: 19, c: 92, v: 15), (b: 59, c: 1, v: 13)],

  // Temptation & Greatest Commandments
  <_RawRef>[(b: 5, c: 8, v: 3), (b: 40, c: 4, v: 4), (b: 42, c: 4, v: 4)],
  <_RawRef>[(b: 5, c: 6, v: 16), (b: 40, c: 4, v: 7), (b: 42, c: 4, v: 12)],
  <_RawRef>[(b: 5, c: 6, v: 13), (b: 40, c: 4, v: 10), (b: 42, c: 4, v: 8)],
  <_RawRef>[
    (b: 5, c: 6, v: 4),
    (b: 5, c: 6, v: 5),
    (b: 40, c: 22, v: 37),
    (b: 41, c: 12, v: 29),
    (b: 41, c: 12, v: 30),
    (b: 42, c: 10, v: 27),
  ],
  <_RawRef>[
    (b: 3, c: 19, v: 18),
    (b: 40, c: 22, v: 39),
    (b: 41, c: 12, v: 31),
    (b: 45, c: 13, v: 9),
    (b: 48, c: 5, v: 14),
    (b: 59, c: 2, v: 8),
  ],

  // Psalms & Wisdom -> NT
  <_RawRef>[
    (b: 19, c: 2, v: 7),
    (b: 44, c: 13, v: 33),
    (b: 58, c: 1, v: 5),
    (b: 58, c: 5, v: 5),
  ],
  <_RawRef>[(b: 19, c: 16, v: 10), (b: 44, c: 2, v: 27), (b: 44, c: 13, v: 35)],
  <_RawRef>[(b: 19, c: 22, v: 1), (b: 40, c: 27, v: 46), (b: 41, c: 15, v: 34)],
  <_RawRef>[
    (b: 19, c: 22, v: 18),
    (b: 40, c: 27, v: 35),
    (b: 43, c: 19, v: 24),
  ],
  <_RawRef>[
    (b: 19, c: 23, v: 1),
    (b: 43, c: 10, v: 11),
    (b: 60, c: 5, v: 4),
    (b: 66, c: 7, v: 17),
  ],
  <_RawRef>[(b: 19, c: 34, v: 20), (b: 2, c: 12, v: 46), (b: 43, c: 19, v: 36)],
  <_RawRef>[(b: 19, c: 37, v: 11), (b: 19, c: 37, v: 29), (b: 40, c: 5, v: 5)],
  <_RawRef>[
    (b: 19, c: 46, v: 9),
    (b: 19, c: 37, v: 10),
    (b: 23, c: 2, v: 4),
    (b: 33, c: 4, v: 3),
  ],
  <_RawRef>[
    (b: 19, c: 55, v: 22),
    (b: 19, c: 62, v: 8),
    (b: 40, c: 6, v: 34),
    (b: 60, c: 5, v: 7),
  ],
  <_RawRef>[
    (b: 19, c: 91, v: 11),
    (b: 19, c: 91, v: 12),
    (b: 40, c: 4, v: 6),
    (b: 42, c: 4, v: 10),
    (b: 42, c: 4, v: 11),
  ],
  <_RawRef>[(b: 19, c: 104, v: 5), (b: 21, c: 1, v: 4), (b: 23, c: 45, v: 18)],
  <_RawRef>[
    (b: 19, c: 110, v: 1),
    (b: 40, c: 22, v: 44),
    (b: 41, c: 12, v: 36),
    (b: 42, c: 20, v: 42),
    (b: 44, c: 2, v: 34),
    (b: 58, c: 1, v: 13),
  ],
  <_RawRef>[
    (b: 19, c: 118, v: 22),
    (b: 40, c: 21, v: 42),
    (b: 41, c: 12, v: 10),
    (b: 44, c: 4, v: 11),
    (b: 60, c: 2, v: 7),
  ],
  <_RawRef>[
    (b: 20, c: 3, v: 11),
    (b: 20, c: 3, v: 12),
    (b: 58, c: 12, v: 5),
    (b: 58, c: 12, v: 6),
    (b: 66, c: 3, v: 19),
  ],
  <_RawRef>[(b: 20, c: 25, v: 21), (b: 45, c: 12, v: 20)],
  <_RawRef>[
    (b: 21, c: 9, v: 5),
    (b: 21, c: 9, v: 10),
    (b: 19, c: 146, v: 4),
    (b: 43, c: 11, v: 11),
    (b: 43, c: 11, v: 14),
  ],

  // Prophets -> NT
  <_RawRef>[(b: 23, c: 7, v: 14), (b: 40, c: 1, v: 23)],
  <_RawRef>[
    (b: 23, c: 9, v: 6),
    (b: 42, c: 1, v: 32),
    (b: 42, c: 2, v: 11),
    (b: 49, c: 2, v: 14),
  ],
  <_RawRef>[(b: 23, c: 25, v: 8), (b: 46, c: 15, v: 54), (b: 66, c: 21, v: 4)],
  <_RawRef>[(b: 23, c: 29, v: 13), (b: 40, c: 15, v: 8), (b: 41, c: 7, v: 6)],
  <_RawRef>[
    (b: 23, c: 35, v: 5),
    (b: 23, c: 35, v: 6),
    (b: 23, c: 33, v: 24),
    (b: 40, c: 11, v: 5),
  ],
  <_RawRef>[
    (b: 23, c: 40, v: 3),
    (b: 40, c: 3, v: 3),
    (b: 41, c: 1, v: 3),
    (b: 42, c: 3, v: 4),
    (b: 43, c: 1, v: 23),
  ],
  <_RawRef>[
    (b: 23, c: 53, v: 4),
    (b: 23, c: 53, v: 5),
    (b: 40, c: 8, v: 17),
    (b: 60, c: 2, v: 24),
  ],
  <_RawRef>[(b: 23, c: 53, v: 7), (b: 44, c: 8, v: 32), (b: 60, c: 2, v: 23)],
  <_RawRef>[
    (b: 23, c: 61, v: 1),
    (b: 23, c: 61, v: 2),
    (b: 42, c: 4, v: 18),
    (b: 42, c: 4, v: 19),
  ],
  <_RawRef>[(b: 23, c: 65, v: 17), (b: 61, c: 3, v: 13), (b: 66, c: 21, v: 1)],
  <_RawRef>[
    (b: 24, c: 31, v: 31),
    (b: 24, c: 31, v: 33),
    (b: 42, c: 22, v: 20),
    (b: 58, c: 8, v: 8),
    (b: 58, c: 10, v: 16),
  ],
  <_RawRef>[
    (b: 27, c: 2, v: 44),
    (b: 27, c: 7, v: 14),
    (b: 42, c: 1, v: 33),
    (b: 66, c: 11, v: 15),
  ],
  <_RawRef>[
    (b: 27, c: 12, v: 2),
    (b: 18, c: 14, v: 14),
    (b: 43, c: 5, v: 28),
    (b: 43, c: 5, v: 29),
    (b: 44, c: 24, v: 15),
  ],
  <_RawRef>[
    (b: 29, c: 2, v: 28),
    (b: 29, c: 2, v: 32),
    (b: 44, c: 2, v: 17),
    (b: 44, c: 2, v: 21),
    (b: 45, c: 10, v: 13),
  ],
  <_RawRef>[(b: 33, c: 5, v: 2), (b: 40, c: 2, v: 6), (b: 43, c: 7, v: 42)],
  <_RawRef>[
    (b: 35, c: 2, v: 4),
    (b: 45, c: 1, v: 17),
    (b: 48, c: 3, v: 11),
    (b: 58, c: 10, v: 38),
  ],
  <_RawRef>[(b: 38, c: 9, v: 9), (b: 40, c: 21, v: 5), (b: 43, c: 12, v: 15)],
  <_RawRef>[
    (b: 39, c: 3, v: 1),
    (b: 40, c: 11, v: 10),
    (b: 41, c: 1, v: 2),
    (b: 42, c: 7, v: 27),
  ],

  // Synoptic Gospels & Teachings
  <_RawRef>[
    (b: 40, c: 3, v: 16),
    (b: 40, c: 3, v: 17),
    (b: 41, c: 1, v: 10),
    (b: 41, c: 1, v: 11),
    (b: 42, c: 3, v: 21),
    (b: 42, c: 3, v: 22),
  ],
  <_RawRef>[(b: 40, c: 5, v: 3), (b: 42, c: 6, v: 20)],
  <_RawRef>[
    (b: 40, c: 6, v: 9),
    (b: 40, c: 6, v: 10),
    (b: 42, c: 11, v: 2),
    (b: 27, c: 2, v: 44),
    (b: 66, c: 11, v: 15),
  ],
  <_RawRef>[
    (b: 40, c: 6, v: 11),
    (b: 40, c: 6, v: 12),
    (b: 42, c: 11, v: 3),
    (b: 42, c: 11, v: 4),
  ],
  <_RawRef>[(b: 40, c: 6, v: 33), (b: 42, c: 12, v: 31)],
  <_RawRef>[(b: 40, c: 7, v: 7), (b: 42, c: 11, v: 9), (b: 52, c: 5, v: 17)],
  <_RawRef>[(b: 40, c: 7, v: 12), (b: 42, c: 6, v: 31)],
  <_RawRef>[
    (b: 40, c: 16, v: 16),
    (b: 41, c: 8, v: 29),
    (b: 42, c: 9, v: 20),
    (b: 43, c: 6, v: 69),
  ],
  <_RawRef>[
    (b: 40, c: 24, v: 3),
    (b: 41, c: 13, v: 4),
    (b: 42, c: 21, v: 7),
    (b: 55, c: 3, v: 1),
  ],
  <_RawRef>[
    (b: 40, c: 24, v: 7),
    (b: 41, c: 13, v: 8),
    (b: 42, c: 21, v: 10),
    (b: 42, c: 21, v: 11),
  ],
  <_RawRef>[
    (b: 40, c: 24, v: 14),
    (b: 41, c: 13, v: 10),
    (b: 40, c: 28, v: 19),
    (b: 44, c: 1, v: 8),
  ],
  <_RawRef>[
    (b: 40, c: 26, v: 26),
    (b: 41, c: 14, v: 22),
    (b: 42, c: 22, v: 19),
    (b: 46, c: 11, v: 24),
  ],
  <_RawRef>[
    (b: 40, c: 26, v: 28),
    (b: 41, c: 14, v: 24),
    (b: 42, c: 22, v: 20),
    (b: 46, c: 11, v: 25),
  ],
  <_RawRef>[
    (b: 40, c: 28, v: 19),
    (b: 40, c: 28, v: 20),
    (b: 41, c: 16, v: 15),
    (b: 42, c: 24, v: 47),
    (b: 44, c: 1, v: 8),
  ],

  // John, Epistles & Key Doctrines
  <_RawRef>[
    (b: 43, c: 3, v: 16),
    (b: 45, c: 5, v: 8),
    (b: 62, c: 4, v: 9),
    (b: 62, c: 4, v: 10),
  ],
  <_RawRef>[
    (b: 43, c: 13, v: 34),
    (b: 43, c: 13, v: 35),
    (b: 62, c: 4, v: 7),
    (b: 62, c: 4, v: 8),
  ],
  <_RawRef>[(b: 43, c: 14, v: 6), (b: 44, c: 4, v: 12), (b: 54, c: 2, v: 5)],
  <_RawRef>[(b: 43, c: 14, v: 28), (b: 46, c: 11, v: 3), (b: 46, c: 15, v: 28)],
  <_RawRef>[(b: 43, c: 17, v: 3), (b: 62, c: 5, v: 20)],
  <_RawRef>[
    (b: 45, c: 5, v: 12),
    (b: 1, c: 2, v: 17),
    (b: 46, c: 15, v: 21),
    (b: 46, c: 15, v: 22),
  ],
  <_RawRef>[(b: 45, c: 6, v: 23), (b: 43, c: 3, v: 16), (b: 62, c: 5, v: 11)],
  <_RawRef>[
    (b: 48, c: 5, v: 22),
    (b: 48, c: 5, v: 23),
    (b: 46, c: 13, v: 4),
    (b: 46, c: 13, v: 13),
  ],
  <_RawRef>[
    (b: 49, c: 5, v: 33),
    (b: 51, c: 3, v: 18),
    (b: 51, c: 3, v: 19),
    (b: 60, c: 3, v: 7),
  ],
  <_RawRef>[
    (b: 49, c: 6, v: 1),
    (b: 49, c: 6, v: 2),
    (b: 2, c: 20, v: 12),
    (b: 20, c: 1, v: 8),
    (b: 51, c: 3, v: 20),
  ],
  <_RawRef>[
    (b: 50, c: 4, v: 6),
    (b: 50, c: 4, v: 7),
    (b: 19, c: 55, v: 22),
    (b: 60, c: 5, v: 7),
  ],
  <_RawRef>[
    (b: 55, c: 3, v: 16),
    (b: 55, c: 3, v: 17),
    (b: 19, c: 119, v: 105),
    (b: 45, c: 15, v: 4),
    (b: 61, c: 1, v: 20),
    (b: 61, c: 1, v: 21),
  ],
  <_RawRef>[
    (b: 58, c: 10, v: 24),
    (b: 58, c: 10, v: 25),
    (b: 20, c: 27, v: 17),
  ],
  <_RawRef>[(b: 58, c: 11, v: 1), (b: 47, c: 5, v: 7), (b: 45, c: 8, v: 24)],
  <_RawRef>[(b: 58, c: 13, v: 4), (b: 40, c: 19, v: 6), (b: 39, c: 2, v: 16)],
  <_RawRef>[(b: 59, c: 2, v: 17), (b: 59, c: 2, v: 26), (b: 48, c: 5, v: 6)],
  <_RawRef>[
    (b: 62, c: 5, v: 19),
    (b: 42, c: 4, v: 5),
    (b: 42, c: 4, v: 6),
    (b: 43, c: 12, v: 31),
  ],
  <_RawRef>[(b: 66, c: 1, v: 8), (b: 23, c: 44, v: 6), (b: 19, c: 90, v: 2)],
  <_RawRef>[
    (b: 66, c: 21, v: 3),
    (b: 66, c: 21, v: 4),
    (b: 23, c: 25, v: 8),
    (b: 23, c: 65, v: 17),
  ],

  // Encouragement, Guidance & Family
  <_RawRef>[
    (b: 6, c: 1, v: 8),
    (b: 19, c: 1, v: 1),
    (b: 19, c: 1, v: 2),
    (b: 24, c: 17, v: 8),
  ],
  <_RawRef>[(b: 6, c: 1, v: 9), (b: 23, c: 41, v: 10), (b: 50, c: 4, v: 13)],
  <_RawRef>[
    (b: 19, c: 34, v: 18),
    (b: 19, c: 147, v: 3),
    (b: 47, c: 1, v: 3),
    (b: 47, c: 1, v: 4),
  ],
  <_RawRef>[
    (b: 19, c: 37, v: 5),
    (b: 20, c: 3, v: 5),
    (b: 20, c: 3, v: 6),
    (b: 24, c: 17, v: 7),
  ],
  <_RawRef>[
    (b: 19, c: 139, v: 14),
    (b: 19, c: 139, v: 16),
    (b: 24, c: 1, v: 5),
  ],
  <_RawRef>[
    (b: 20, c: 22, v: 6),
    (b: 5, c: 6, v: 6),
    (b: 5, c: 6, v: 7),
    (b: 49, c: 6, v: 4),
  ],
  <_RawRef>[
    (b: 40, c: 11, v: 28),
    (b: 40, c: 11, v: 29),
    (b: 40, c: 11, v: 30),
    (b: 62, c: 5, v: 3),
  ],
];

Map<VerseRef, List<VerseRef>> _buildIndex() {
  final index = <VerseRef, List<VerseRef>>{};
  for (final group in _parallelGroups) {
    for (final item in group) {
      final source = _toRef(item);
      final targets = index.putIfAbsent(source, () => <VerseRef>[]);
      for (final other in group) {
        final target = _toRef(other);
        if (target != source && !targets.contains(target)) {
          targets.add(target);
        }
      }
    }
  }
  return <VerseRef, List<VerseRef>>{
    for (final entry in index.entries)
      entry.key: List<VerseRef>.unmodifiable(entry.value),
  };
}

final Map<VerseRef, List<VerseRef>> _parallelIndex = _buildIndex();

/// Returns parallel / cross-referenced passages for [ref] mapped from/to the
/// active [translation], excluding [ref] itself.
List<VerseRef> findParallelPassages(
  VerseRef ref, {
  BibleTranslation translation = BibleTranslation.nwt,
}) {
  final canonicalSource = convertVerseReference(
    ref,
    from: translation,
    to: BibleTranslation.nwt,
  );
  final rawTargets = _parallelIndex[canonicalSource];
  if (rawTargets == null || rawTargets.isEmpty) {
    return const <VerseRef>[];
  }
  final result = <VerseRef>[];
  for (final target in rawTargets) {
    final localized = convertVerseReference(
      target,
      from: BibleTranslation.nwt,
      to: translation,
    );
    if (localized != ref && !result.contains(localized)) {
      result.add(localized);
    }
  }
  return List<VerseRef>.unmodifiable(result);
}
