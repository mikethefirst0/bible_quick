import 'dart:io';

import 'package:bib_go/domain/book_catalog_translation.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/clipboard_reference.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());

  String? found(String text) {
    final ref = findReferenceInText(
      text,
      books,
      maxVersesByChapter: const <({int bookId, int chapter}), int>{
        (bookId: 43, chapter: 3): 36,
      },
    );
    if (ref == null) return null;
    final verse = ref.verse == null ? '' : ':${ref.verse}';
    final end = ref.endVerse == null ? '' : '-${ref.endVerse}';
    return '${ref.book.id} ${ref.chapter}$verse$end';
  }

  test('finds a reference by abbreviation, code or full name', () {
    expect(found('Ин 3:16'), '43 3:16');
    expect(found('ин. 3:16'), '43 3:16');
    expect(found('Иоанна 3:16'), '43 3:16');
    expect(found('Римлянам 5:8'), '45 5:8');
    expect(found('Пс 23'), '19 23');
  });

  test('finds it inside a sentence and keeps ranges', () {
    expect(
      found('Привет! Прочитай, пожалуйста, Иоанна 3:16 сегодня.'),
      '43 3:16',
    );
    expect(found('см. Ин 3:16–18 и далее'), '43 3:16-18');
    expect(found('(Ин 3 : 16 - 18)'), '43 3:16-18');
  });

  test('numbered books keep their number', () {
    expect(found('1 Коринфянам 13:4-7'), '46 13:4-7');
    expect(found('2 Тимофею 3:16'), '55 3:16');
    expect(found('в 3 Иоанна 1:4 сказано'), '64 1:4');
  });

  test('skips things that only look like references', () {
    expect(found(''), isNull);
    expect(found('Встреча в 18:30, дом 5'), isNull);
    expect(found('Иоанна 99:1'), isNull, reason: 'no such chapter');
    expect(found('Ин 3:99'), isNull, reason: 'no such verse');
    // A broken first candidate does not hide a valid one after it.
    expect(found('дом 5, потом Ин 3:16'), '43 3:16');
    // A backwards range falls back to the first verse.
    expect(found('Ин 3:16-2'), '43 3:16');
  });

  test('uses the names of the active translation', () {
    final english = localizeBooksForTranslation(books, BibleTranslation.nwtEn);
    final ref = findReferenceInText('Read John 3:16 today', english);
    expect(ref?.book.id, 43);
    expect(ref?.verse, 16);
    final numbered = findReferenceInText('1 Corinthians 13:4', english);
    expect(numbered?.book.id, 46);
  });
}
