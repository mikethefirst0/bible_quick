import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/verse_list.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  const john316 = VerseListItem(bookId: 43, chapter: 3, verse: 16);
  const rom5 = VerseListItem(bookId: 45, chapter: 5, verse: 8, span: 2);
  const ps23 = VerseListItem(bookId: 19, chapter: 23);

  test('encode and decode keep order, ranges and whole chapters', () {
    const items = <VerseListItem>[john316, rom5, ps23];
    final raw = encodeVerseList(items);
    expect(raw, '43.3.16.0;45.5.8.2;19.23.0.0');
    expect(decodeVerseList(raw), items);
  });

  test('decode skips malformed entries instead of failing', () {
    expect(decodeVerseList(null), isEmpty);
    expect(decodeVerseList(''), isEmpty);
    expect(decodeVerseList('43.3.16.0;oops;67.1.1.0;45.5.8'), <VerseListItem>[
      john316,
    ]);
  });

  test('add ignores a repeat of the last entry only', () {
    var items = addToVerseList(const <VerseListItem>[], john316);
    final same = addToVerseList(items, john316);
    expect(identical(same, items), isTrue);
    items = addToVerseList(items, rom5);
    items = addToVerseList(items, john316);
    expect(items, <VerseListItem>[john316, rom5, john316]);
  });

  test('move and remove', () {
    const items = <VerseListItem>[john316, rom5, ps23];
    expect(moveInVerseList(items, 0, 2), <VerseListItem>[rom5, ps23, john316]);
    expect(moveInVerseList(items, 2, 0), <VerseListItem>[ps23, john316, rom5]);
    expect(identical(moveInVerseList(items, 1, 1), items), isTrue);
    expect(identical(moveInVerseList(items, 9, 0), items), isTrue);
    expect(removeFromVerseList(items, 1), <VerseListItem>[john316, ps23]);
    expect(identical(removeFromVerseList(items, 9), items), isTrue);
  });

  test('labels use the book of the active translation', () {
    final target = resolveVerseListItem(
      rom5,
      books: books,
      translation: BibleTranslation.nwt,
    )!;
    expect(target.verse, 8);
    expect(target.endVerse, 10);
    expect(verseListLabel(target), endsWith(' 5:8-10'));
    expect(
      verseListLabel(target, fullName: true),
      '${target.book.name} 5:8-10',
    );
    final chapter = resolveVerseListItem(
      ps23,
      books: books,
      translation: BibleTranslation.nwt,
    )!;
    expect(verseListLabel(chapter), endsWith(' 23'));
    expect(
      resolveVerseListItem(
        const VerseListItem(bookId: 70, chapter: 1),
        books: books,
        translation: BibleTranslation.nwt,
      ),
      isNull,
    );
  });

  test('a Synodal psalm is stored canonically and shown back the same', () {
    final psalms = books.firstWhere((b) => b.id == 19);
    // Synodal Ps 82:19 is NWT Ps 83:18.
    final item = verseListItemFromReference(
      ScriptureReference(book: psalms, chapter: 82, verse: 19),
      from: BibleTranslation.synodal,
    );
    expect(item, const VerseListItem(bookId: 19, chapter: 83, verse: 18));
    final back = resolveVerseListItem(
      item,
      books: books,
      translation: BibleTranslation.synodal,
    )!;
    expect(back.chapter, 82);
    expect(back.verse, 19);

    final range = verseListItemFromReference(
      ScriptureReference(book: psalms, chapter: 1, verse: 1, endVerse: 3),
      from: BibleTranslation.nwt,
    );
    expect(range.span, 2);
    final whole = verseListItemFromReference(
      ScriptureReference(book: psalms, chapter: 1),
      from: BibleTranslation.nwt,
    );
    expect(whole.verse, isNull);
  });
}
