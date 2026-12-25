import 'models/bible_translation.dart';
import 'models/recent_passage.dart';
import 'versification_mapper.dart';

/// Recently opened chapters keyed by canonical book id, expressed in the
/// chapter numbering of [translation].
///
/// Recent passages are stored in New World Translation numbering, so they are
/// converted first (e.g. NWT Пс 83 is Synodal Пс 82).
Map<int, Set<int>> recentChaptersByBook(
  Iterable<RecentPassage> recents,
  BibleTranslation translation,
) {
  final result = <int, Set<int>>{};
  for (final passage in recents) {
    final ref = convertVerseReference(
      VerseRef(
        bookId: passage.bookId,
        chapter: passage.chapter,
        verse: passage.verse,
      ),
      from: BibleTranslation.nwt,
      to: translation,
    );
    result.putIfAbsent(ref.bookId, () => <int>{}).add(ref.chapter);
  }
  return result;
}
