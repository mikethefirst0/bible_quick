import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());

  test('selectChapter jumps to verse entry and rejects out-of-range', () {
    final c = InputController(books);
    c.selectBook(books.firstWhere((b) => b.id == 23));
    c.selectChapter(67);
    expect(c.state.phase, InputPhase.enteringChapter);
    expect(c.state.error, InputError.chapterOutOfRange);
    c.selectChapter(53);
    expect(c.state.phase, InputPhase.enteringVerse);
    expect(c.state.chapterInput, '53');
  });

  test('no book code uses the letter Я', () {
    expect(books.where((b) => b.code.contains('Я')), isEmpty);
  });

  test('selectVerse sets the verse and rejects numbers past the chapter', () {
    final c = InputController(
      books,
      maxVersesByChapter: const <({int bookId, int chapter}), int>{
        (bookId: 1, chapter: 3): 24,
      },
    );
    c.selectBook(books.firstWhere((b) => b.id == 1));
    c.selectVerse(2);
    expect(c.state.verseInput, isEmpty, reason: 'no chapter yet');
    c.selectChapter(3);
    c.selectVerse(25);
    expect(c.state.error, InputError.verseOutOfRange);
    expect(c.state.verseInput, isEmpty);
    c.selectVerse(24);
    final ref = c.submit();
    expect(ref?.chapter, 3);
    expect(ref?.verse, 24);
  });
  test('selectVerseRange accepts either order and rejects past the end', () {
    final c = InputController(
      books,
      maxVersesByChapter: const <({int bookId, int chapter}), int>{
        (bookId: 1, chapter: 3): 24,
      },
    );
    c.selectBook(books.firstWhere((b) => b.id == 1));
    c.selectChapter(3);
    c.selectVerseRange(8, 5);
    expect(c.state.formattedDisplay, endsWith('3:5-8'));
    final ref = c.submit();
    expect(ref?.verse, 5);
    expect(ref?.endVerse, 8);

    c.selectVerseRange(20, 25);
    expect(c.state.error, InputError.verseOutOfRange);

    c.selectVerseRange(7, 7);
    final single = c.submit();
    expect(single?.verse, 7);
    expect(single?.endVerse, isNull);
  });
}
