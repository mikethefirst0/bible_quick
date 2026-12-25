import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/domain/recent_marks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const recents = <RecentPassage>[
    RecentPassage(bookId: 19, chapter: 83, verse: 18, openedAt: 3),
    RecentPassage(bookId: 19, chapter: 23, verse: 1, openedAt: 2),
    RecentPassage(bookId: 43, chapter: 3, verse: 16, openedAt: 1),
  ];

  test('groups recent chapters by book in NWT numbering', () {
    final marks = recentChaptersByBook(recents, BibleTranslation.nwt);
    expect(marks.keys, unorderedEquals(<int>[19, 43]));
    expect(marks[19], <int>{83, 23});
    expect(marks[43], <int>{3});
  });

  test('converts chapters to Synodal numbering', () {
    final marks = recentChaptersByBook(recents, BibleTranslation.synodal);
    expect(marks[19], contains(82), reason: 'NWT Пс 83 = Synodal Пс 82');
    expect(marks[19], isNot(contains(83)));
    expect(marks[43], <int>{3});
  });

  test('no recents, no marks', () {
    expect(
      recentChaptersByBook(const <RecentPassage>[], BibleTranslation.nwt),
      isEmpty,
    );
  });
}
