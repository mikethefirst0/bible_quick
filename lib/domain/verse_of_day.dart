import 'versification_mapper.dart';

/// Curated canonical (NWT) coordinates for «стих дня»; numbers only, the text
/// comes from the user's imported translation.
const List<(int, int, int)> _verseOfDayRefs = <(int, int, int)>[
  (19, 83, 18),
  (43, 17, 3),
  (40, 6, 9),
  (40, 6, 33),
  (20, 3, 5),
  (20, 3, 6),
  (23, 41, 10),
  (23, 40, 31),
  (19, 37, 29),
  (19, 37, 11),
  (66, 21, 4),
  (45, 15, 4),
  (58, 11, 6),
  (43, 3, 16),
  (62, 4, 8),
  (5, 6, 5),
  (40, 22, 37),
  (40, 5, 3),
  (40, 24, 14),
  (40, 28, 19),
  (55, 3, 16),
  (58, 4, 12),
  (59, 4, 8),
  (60, 5, 7),
  (50, 4, 6),
  (50, 4, 7),
  (50, 4, 13),
  (19, 55, 22),
  (19, 23, 1),
  (19, 34, 18),
  (19, 46, 1),
  (19, 91, 1),
  (19, 119, 105),
  (19, 145, 18),
  (20, 18, 10),
  (20, 17, 17),
  (20, 27, 11),
  (21, 12, 13),
  (23, 2, 4),
  (23, 11, 9),
  (23, 65, 21),
  (27, 2, 44),
  (33, 4, 3),
  (33, 6, 8),
  (36, 2, 3),
  (39, 3, 10),
  (42, 21, 36),
  (43, 13, 35),
  (43, 14, 6),
  (43, 8, 32),
  (44, 20, 35),
  (45, 12, 2),
  (46, 13, 4),
  (48, 6, 7),
  (49, 4, 32),
  (51, 3, 13),
  (52, 5, 17),
  (54, 6, 6),
  (58, 13, 5),
  (59, 1, 17),
  (61, 3, 9),
  (66, 4, 11),
];

/// Number of curated references.
int get verseOfDayCount => _verseOfDayRefs.length;

/// Canonical NWT reference for [date]; stable for the whole local day.
VerseRef verseOfDayFor(DateTime date) {
  final dayOfYear = date.difference(DateTime(date.year)).inDays;
  final index = (date.year * 367 + dayOfYear) % _verseOfDayRefs.length;
  final (b, c, v) = _verseOfDayRefs[index];
  return VerseRef(bookId: b, chapter: c, verse: v);
}
