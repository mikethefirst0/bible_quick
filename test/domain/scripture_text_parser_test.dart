import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/scripture_text_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());

  test('normalizes MF 6 33 to Матфея 6:33 with a clickable reference', () {
    final parsed = parseScriptureText('MF 6 33', books);

    expect(parsed.normalizedText, 'Матфея 6:33');
    expect(parsed.referenceCount, 1);
    expect(parsed.tokens, hasLength(1));
    final reference = parsed.tokens.single.reference!;
    expect(reference.book.id, 40);
    expect(reference.book.name, 'Матфея');
    expect(reference.chapter, 6);
    expect(reference.verse, 33);
    expect(parsed.tokens.single.text, 'Матфея 6:33');
  });

  test('normalizes references inside a sentence and keeps punctuation', () {
    final parsed = parseScriptureText(
      'Утром прочитай MF 6 33 и Ин 3:16.',
      books,
    );

    expect(parsed.normalizedText, 'Утром прочитай Матфея 6:33 и Иоанна 3:16.');
    expect(parsed.referenceCount, 2);
    expect(
      parsed.tokens.where((token) => token.isReference).map((t) => t.text),
      <String>['Матфея 6:33', 'Иоанна 3:16'],
    );
    expect(
      parsed.tokens.map((token) => token.text).join(),
      parsed.normalizedText,
    );
  });

  test('supports Russian, Latin and abbreviated reference forms', () {
    const cases = <String, String>{
      'Мф 6:33': 'Матфея 6:33',
      'Мф 6 33': 'Матфея 6:33',
      'Матфея 6:33': 'Матфея 6:33',
      'Матфея 6 33': 'Матфея 6:33',
      'Ин. 3:16': 'Иоанна 3:16',
      '1 Кор 13:4': '1 Коринфянам 13:4',
      '1Кор 13 4': '1 Коринфянам 13:4',
      'MF 6:33': 'Матфея 6:33',
      'mf 6 33': 'Матфея 6:33',
      'Matt 6 33': 'Матфея 6:33',
      'John 3 16': 'Иоанна 3:16',
    };

    for (final entry in cases.entries) {
      expect(
        normalizeScriptureText(entry.key, books),
        entry.value,
        reason: 'input: ${entry.key}',
      );
    }
  });

  test('keeps verse ranges and chapter-only references', () {
    final range = parseScriptureText('MF 6 33-34', books);
    expect(range.normalizedText, 'Матфея 6:33–34');
    final rangeRef = range.tokens.single.reference!;
    expect(rangeRef.verse, 33);
    expect(rangeRef.endVerse, 34);

    final backwards = parseScriptureText('Ин 3:16-2', books);
    expect(backwards.normalizedText, 'Иоанна 3:16');
    expect(backwards.tokens.single.reference!.endVerse, isNull);

    final chapterOnly = parseScriptureText('Пс 23', books);
    expect(chapterOnly.normalizedText, 'Псалмы 23');
    expect(chapterOnly.tokens.single.reference!.verse, isNull);
  });

  test('ignores ordinary numbers and invalid candidates', () {
    expect(
      normalizeScriptureText('Встреча в 18:30, дом 5', books),
      'Встреча в 18:30, дом 5',
    );
    expect(normalizeScriptureText('MF 99 1', books), 'MF 99 1');
    expect(normalizeScriptureText('PDF 6 33', books), 'PDF 6 33');
    expect(normalizeScriptureText('', books), '');
    expect(parseScriptureText('обычный текст', books).referenceCount, 0);
  });

  test('skips a rejected candidate and finds the next valid reference', () {
    expect(
      normalizeScriptureText('дом 5, потом MF 6 33', books),
      'дом 5, потом Матфея 6:33',
    );

    final numbered = parseScriptureText('в 3 Иоанна 1:4 сказано', books);
    expect(numbered.normalizedText, 'в 3 Иоанна 1:4 сказано');
    final reference = numbered.tokens
        .firstWhere((token) => token.isReference)
        .reference!;
    expect(reference.book.id, 64);
    expect(reference.chapter, 1);
    expect(reference.verse, 4);
  });

  test('recognizes common Russian book forms without leftover fragments', () {
    const cases = <String, String>{
      'Псалом 23': 'Псалмы 23',
      'Псалом 23:1': 'Псалмы 23:1',
      'Еф 5:1': 'Эфесянам 5:1',
      'Деян 1:8': 'Деяния 1:8',
      'Откр 21:4': 'Откровение 21:4',
      'Ис Нав 1:9': 'Иисус Навин 1:9',
    };

    for (final entry in cases.entries) {
      final parsed = parseScriptureText(entry.key, books);
      expect(parsed.normalizedText, entry.value, reason: 'input: ${entry.key}');
      expect(parsed.referenceCount, 1, reason: 'input: ${entry.key}');
    }

    final joshua = parseScriptureText('Ис Нав 1:9', books);
    expect(joshua.tokens.first.isReference, isTrue);
    expect(joshua.tokens.first.reference!.book.id, 6);

    expect(
      parseScriptureText('Псалом 23', books).tokens.first.reference!.book.id,
      19,
    );
    expect(
      parseScriptureText('Еф 5:1', books).tokens.first.reference!.book.id,
      49,
    );
    expect(
      parseScriptureText('Деян 1:8', books).tokens.first.reference!.book.id,
      44,
    );
    expect(
      parseScriptureText('Откр 21:4', books).tokens.first.reference!.book.id,
      66,
    );
  });

  test('rejects out-of-range chapters and zero verses', () {
    expect(normalizeScriptureText('Пс 150:1', books), 'Псалмы 150:1');
    expect(normalizeScriptureText('Пс 151', books), 'Пс 151');
    expect(normalizeScriptureText('Пс 151:1', books), 'Пс 151:1');
    expect(normalizeScriptureText('MF 6:0', books), 'MF 6:0');
    expect(normalizeScriptureText('MF 6 0', books), 'MF 6 0');
    expect(parseScriptureText('MF 6:0', books).referenceCount, 0);
  });

  test('keeps en-dash ranges and references split across lines', () {
    final range = parseScriptureText('Пс 23:1–3', books);
    expect(range.normalizedText, 'Псалмы 23:1–3');
    expect(range.tokens.single.reference!.endVerse, 3);

    final multiline = parseScriptureText('Ин 3:16\nMF 6 33', books);
    expect(multiline.normalizedText, 'Иоанна 3:16\nМатфея 6:33');
    expect(multiline.referenceCount, 2);
    expect(
      multiline.tokens.map((token) => token.text).join(),
      multiline.normalizedText,
    );
    expect(
      multiline.tokens.where((token) => token.isReference).map((t) => t.text),
      <String>['Иоанна 3:16', 'Матфея 6:33'],
    );
  });
}
