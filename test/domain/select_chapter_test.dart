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
}
