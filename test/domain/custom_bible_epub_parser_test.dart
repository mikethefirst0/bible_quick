import 'package:bib_go/domain/custom_bible_epub_parser.dart';
import 'package:bib_go/domain/epub_import_models.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:flutter_test/flutter_test.dart';

/// Synthetic catalog: book 1 has 2 chapters, book 2 has 1; others 1 chapter.
List<Book> _books({int firstChapters = 2}) => [
  for (var i = 1; i <= 66; i++)
    Book(
      id: i,
      code: 'B$i',
      name: 'Book $i',
      chapters: i == 1 ? firstChapters : 1,
      abbr: 'b$i',
    ),
];

String _vostBook(String name, String chapters) =>
    '<h2>$name</h2><h3>Введение</h3><div class="paragraph">Интро.</div>'
    '<ul><li>Начало 1:1</li></ul>$chapters';

String _vostDocs() {
  final b = StringBuffer('<html><body><h1>Таурат</h1>');
  vostochniyBookIds.forEach((name, id) {
    if (id == 1) {
      b.write(
        _vostBook(
          name,
          '<h3>Глава 1</h3><div class="paragraph"><sup class="calibre14">1</sup>'
          ' Первый<sup>a</sup> стих.</div><div class="paragraph"><sup>2</sup>'
          ' Второй.</div><h4>Примечания</h4><div class="paragraph"><sup>a</sup>'
          ' <strong>Начало 1:1</strong> сноска.</div>'
          '<h3>Глава 2</h3><div class="paragraph"><sup>1</sup> Глава два.'
          ' <sup>2-3</sup> Объединённый.</div>',
        ),
      );
    } else {
      final heading = id == 19 ? 'Песнь 1 <sup>a</sup>' : 'Глава 1';
      b.write(
        _vostBook(
          name,
          '<h3>$heading</h3><div class="paragraph"><sup>1</sup> Т$id.</div>',
        ),
      );
    }
  });
  b.write('</body></html>');
  return b.toString();
}

String _srpDocs() {
  final b = StringBuffer('<html><body>');
  b.write('<div class="title"><p class="p">Библия</p></div>');
  srpBookIds.forEach((name, id) {
    b.write('<div class="title6"><p class="p">$name</p></div>');
    if (id == 1) {
      b.write(
        '<div class="title4"><p class="p">Глава 1</p></div>'
        '<p class="p1">Без номера. <sup class="sup">2</sup> Два. '
        '<sup class="sup">З</sup> Три.</p>'
        '<p class="p1">2Новая глава. <sup class="sup">2</sup> Дальше.</p>',
      );
    } else if (id == 31) {
      b.write(
        '<p class="p1">Однoглавая книга. <sup class="sup">2</sup> Ещё.</p>',
      );
    } else if (id == 2) {
      b.write('<p class="p1"><strong>1</strong></p><p class="p1">Исход.</p>');
    } else {
      b.write(
        '<div class="title4"><p class="p">Глава 1</p></div><p class="p1">Т$id.</p>',
      );
    }
  });
  b.write('</body></html>');
  return b.toString();
}

void main() {
  group('VerseLabel', () {
    test('parses numbers, ranges, Cyrillic Ze and letter suffixes', () {
      expect(VerseLabel.tryParse('4')!.start, 4);
      final r = VerseLabel.tryParse('4–5')!;
      expect((r.start, r.end), (4, 5));
      expect(VerseLabel.tryParse('З')!.start, 3);
      expect(VerseLabel.tryParse('1 8')!.start, 18);
      final b = VerseLabel.tryParse('6б-11')!;
      expect((b.start, b.end), (6, 11));
      expect(VerseLabel.tryParse('a'), isNull);
      expect(VerseLabel.tryParse('aa'), isNull);
    });
  });

  test('vostochniy: skips intros and footnotes, reports merged verses', () {
    final parsed = parseCustomXhtmlDocuments(
      [_vostDocs()],
      format: CustomEpubFormat.vostochniy,
      expectedBooks: _books(),
    );
    String text(int b, int c, int v) => parsed.verses
        .firstWhere((x) => x.bookId == b && x.chapter == c && x.verse == v)
        .text;
    expect(text(1, 1, 1), 'Первый стих.');
    expect(text(1, 1, 2), 'Второй.');
    expect(text(1, 2, 2), 'Объединённый.');
    expect(text(19, 1, 1), 'Т19.');
    expect(parsed.verses.any((v) => v.text.contains('сноска')), isFalse);
    expect(parsed.verses.any((v) => v.text.contains('Интро')), isFalse);
    expect(parsed.chaptersCount, 67);
    expect(parsed.missingVerses, [
      const MissingVerseEntry(bookId: 1, chapter: 2, verse: 3),
    ]);
  });

  test('srp: implicit verse 1, unheaded chapters and one-chapter books', () {
    final parsed = parseCustomXhtmlDocuments(
      [_srpDocs()],
      format: CustomEpubFormat.srp,
      expectedBooks: _books(),
    );
    String text(int b, int c, int v) => parsed.verses
        .firstWhere((x) => x.bookId == b && x.chapter == c && x.verse == v)
        .text;
    expect(text(1, 1, 1), 'Без номера.');
    expect(text(1, 1, 3), 'Три.');
    expect(text(1, 2, 1), 'Новая глава.');
    expect(text(1, 2, 2), 'Дальше.');
    expect(text(2, 1, 1), 'Исход.');
    expect(text(31, 1, 1), 'Однoглавая книга.');
    expect(parsed.missingVerses, isEmpty);
  });

  test('chapter count mismatch fails validation instead of loosening it', () {
    expect(
      () => parseCustomXhtmlDocuments(
        [_vostDocs()],
        format: CustomEpubFormat.vostochniy,
        expectedBooks: _books(firstChapters: 3),
      ),
      throwsA(isA<EpubValidationException>()),
    );
  });
}
