import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/epub_import_models.dart';
import 'package:bib_go/domain/epub_parser.dart';
import 'package:bib_go/domain/models/footnote.dart';
import 'package:bib_go/domain/models/heading.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseChapterXhtml', () {
    test('extracts multi-verse sb, strips pageNum, noteref, and w_ch', () {
      const xhtml = '''
<?xml version="1.0" encoding="utf-8" ?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<body>
<p class="w_navigation w_biblebookname"><a href="biblebooknav.xhtml">Book</a></p>
<header><h1 id="p1" data-pid="1"><span id="page1" class="pageNum" aria-hidden="true" data-before-text="1"></span><strong>BOOK</strong></h1></header>
<p id="p2" data-pid="2" class="p2 sb"><span id="pos10"></span><span id="chapter1"></span><span id="chapter1_verse1"></span><span class="w_ch"><strong>1</strong> </span>Synthetic line<span id="footnotesource1"></span><a epub:type="noteref" href="#footnote1">*</a> <span id="page2" class="pageNum" aria-hidden="true" data-before-text="2"></span>one. <span id="chapter1_verse2"></span><strong><sup>2</sup></strong>\u202FSynthetic line two.</p>
<div class="groupFootnote"><aside epub:type="footnote"><div epub:type="footnote" id="footnote1"><p id="p99"><a href="#footnotesource1">^ <span class="footnoteref">Bk 1:1</span></a> Note text.</p></div></aside></div>
</body>
</html>''';

      final verses = parseChapterXhtml(xhtml, bookId: 1, expectedChapter: 1);
      expect(verses, hasLength(2));
      expect(verses[0].verse, 1);
      expect(verses[0].text, 'Synthetic line one.');
      expect(verses[1].verse, 2);
      expect(verses[1].text, 'Synthetic line two.');
    });

    test('handles multi-paragraph sb, sz, and sl continuations', () {
      const xhtml = '''
<html xmlns="http://www.w3.org/1999/xhtml">
<body>
<p id="p1" class="p1 sb"><span id="chapter2"></span><span id="chapter2_verse1"></span><span class="w_ch"><strong>2</strong> </span>Prose start:</p>
<p id="p2" class="p2 sz">Poetic line A</p>
<p id="p3" class="p3 sl">— Continuation sl</p>
<p id="p4" class="p4 sb">Prose continuation.</p>
</body>
</html>''';

      final verses = parseChapterXhtml(xhtml, bookId: 1, expectedChapter: 2);
      expect(verses, hasLength(1));
      expect(
        verses.first.text,
        'Prose start:\nPoetic line A\n— Continuation sl\nProse continuation.',
      );
    });

    test('preserves em inside verses and excludes sw, ss, and sd blocks', () {
      const xhtml = '''
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<body>
<p id="p1" class="p1 sw">Synthetic superscription<span id="footnotesource1"></span><a epub:type="noteref" href="#footnote1">*</a>.</p>
<p id="p2" class="p2 sl"><span id="chapter111"></span><span id="chapter111_verse1"></span><span class="w_ch"><strong>111</strong> </span>First verse. <em>(Sela.)</em></p>
<p id="p3" class="p3 ss">A [<em>aleph</em>]</p>
<p id="p4" class="p4 sl"><span id="chapter111_verse2"></span>\u00A0<strong><sup>2</sup></strong>\u202FPart one,</p>
<p class="p4 ss">B [<em>bet</em>]</p>
<p class="p4 sz">Part two.</p>
<p id="p5" class="p5 ss">Postscript ignored.</p>
<p id="p6" class="p6 sd">(Editorial note ignored.)</p>
</body>
</html>''';

      final verses = parseChapterXhtml(xhtml, bookId: 19, expectedChapter: 111);
      expect(verses, hasLength(2));
      expect(verses[0].text, 'First verse. (Sela.)');
      expect(verses[1].text, 'Part one,\nPart two.');
    });

    test(
      'preserves omitted dash verse and single-chapter book without w_ch',
      () {
        const singleChapterXhtml = '''
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<body>
<p id="p2" class="p2 sb"><span id="chapter1"></span><span id="chapter1_verse1"></span><strong><sup>1</sup></strong>\u202FSingle chapter start.</p>
<p id="p3" class="p3 sb"><span id="chapter1_verse2"></span><strong><sup>2</sup></strong>\u202F——<span id="footnotesource1"></span><a epub:type="noteref" href="#footnote1">*</a></p>
</body>
</html>''';

        final verses = parseChapterXhtml(
          singleChapterXhtml,
          bookId: 31,
          expectedChapter: 1,
        );
        expect(verses, hasLength(2));
        expect(verses[0].text, 'Single chapter start.');
        expect(verses[1].text, '——');
      },
    );

    test('logs missing verses without inventing text (John 8 case)', () {
      const xhtml = '''
<html xmlns="http://www.w3.org/1999/xhtml">
<body>
<p id="p58" class="p58 sb"><span id="chapter8"></span><span id="chapter8_verse12"></span><span class="w_ch"><strong>8</strong> </span><strong><sup>12</sup></strong>\u202FSynthetic twelve. <span id="chapter8_verse13"></span><strong><sup>13</sup></strong>\u202FSynthetic thirteen.</p>
</body>
</html>''';

      final missing = <MissingVerseEntry>[];
      final verses = parseChapterXhtml(
        xhtml,
        bookId: 43,
        expectedChapter: 8,
        missingVersesOut: missing,
      );

      expect(verses.map((v) => v.verse).toList(), <int>[12, 13]);
      expect(verses[0].text, 'Synthetic twelve.');
      expect(verses[1].text, 'Synthetic thirteen.');
      expect(
        missing.map((m) => m.verse).toList(),
        List<int>.generate(11, (i) => i + 1),
      );
      expect(missing.every((m) => m.bookId == 43 && m.chapter == 8), isTrue);
    });

    test('throws EpubValidationException on invalid chapter structure', () {
      expect(
        () => parseChapterXhtml(
          '<html><body><p class="sb"><span id="chapter1"></span></p></body></html>',
          bookId: 1,
          expectedChapter: 1,
        ),
        throwsA(isA<EpubValidationException>()),
      );

      expect(
        () => parseChapterXhtml(
          '<html><body><p class="sb"><span id="chapter2"></span><span id="chapter2_verse1"></span>Text</p></body></html>',
          bookId: 1,
          expectedChapter: 1,
        ),
        throwsA(isA<EpubValidationException>()),
      );

      expect(
        () => parseChapterXhtml(
          '<html><body><p class="sb"><span id="chapter1"></span><span id="chapter1_verse1"></span><strong><sup>1</sup></strong>\u202F</p></body></html>',
          bookId: 1,
          expectedChapter: 1,
        ),
        throwsA(isA<EpubValidationException>()),
      );
    });
  });

  group('parseChapterXhtml footnotes', () {
    test('extracts inline footnotes with UTF-16 offsets and marker order', () {
      const xhtml = '''
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<body>
<p id="p1" class="p1 sb"><span id="chapter5"></span><span id="chapter5_verse1"></span><span class="w_ch"><strong>5</strong> </span>First line<span id="footnotesource7"></span><a epub:type="noteref" href="#footnote7">*</a> end.<a epub:type="noteref" href="#footnote99">*</a>
<span id="chapter5_verse2"></span><strong><sup>2</sup></strong>\u202FSecond line<span id="footnotesource2"></span><a epub:type="noteref" href="#footnote2">*</a> tail<span id="footnotesource3"></span><a epub:type="noteref" href="#footnote3">*</a>.</p>
<p id="p2" class="p2 sl">Continuation with emoji \u{1D11E}<span id="footnotesource4"></span><a epub:type="noteref" href="#footnote4">*</a>.</p>
<div class="groupFootnote"></div>
<div class="groupFootnote"><aside epub:type="footnote">
<div epub:type="footnote" id="footnote7"><p id="p90"><a href="x.xhtml#footnotesource7">^ <span class="footnoteref">Bk. 5:1</span></a> Note <em>seven</em> with <a href="dict.xhtml">link</a>.</p></div>
<div epub:type="footnote" id="footnote2"><p id="p91"><a href="x.xhtml#footnotesource2">^ <span class="footnoteref">Bk. 5:2</span></a>  Note   two. </p></div>
<div epub:type="footnote" id="footnote3"><p id="p92"><a href="x.xhtml#footnotesource3">^ <span class="footnoteref">Bk. 5:2</span></a> Note three.</p></div>
<div epub:type="footnote" id="footnote4"><p id="p93"><a href="x.xhtml#footnotesource4">^ <span class="footnoteref">Bk. 5:2</span></a> Note four.</p></div>
</aside></div>
</body>
</html>''';

      final footnotes = <Footnote>[];
      final verses = parseChapterXhtml(
        xhtml,
        bookId: 1,
        expectedChapter: 5,
        footnotesOut: footnotes,
      );

      expect(verses[0].text, 'First line end.');
      expect(
        verses[1].text,
        'Second line tail.\nContinuation with emoji \u{1D11E}.',
      );
      expect(footnotes, hasLength(4));
      expect(footnotes.map((f) => f.noteNumber).toList(), <int>[7, 2, 3, 4]);

      final note7 = footnotes[0];
      expect(note7.bookId, 1);
      expect(note7.chapter, 5);
      expect(note7.verse, 1);
      expect(note7.offset, 10);
      expect(note7.label, 'Bk. 5:1');
      expect(note7.text, 'Note seven with link.');
      expect(note7.hasInlineMarker, isTrue);

      final note2 = footnotes[1];
      expect(note2.verse, 2);
      expect(note2.offset, 11);
      expect(note2.label, 'Bk. 5:2');
      expect(note2.text, 'Note two.');

      final note3 = footnotes[2];
      expect(note3.verse, 2);
      expect(note3.offset, 16);
      expect(note3.text, 'Note three.');

      final note4 = footnotes[3];
      expect(note4.verse, 2);
      expect(note4.offset, 44);
      expect(note4.text, 'Note four.');
      expect(verses[1].text.length, 45);
    });

    test('attaches heading and unreferenced footnotes by label without offset', () {
      const xhtml = '''
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<body>
<p id="p1" class="p1 sw">Synthetic title<span id="footnotesource1"></span><a epub:type="noteref" href="#footnote1">*</a>.</p>
<p id="p2" class="p2 sl"><span id="chapter3"></span><span id="chapter3_verse2"></span><span class="w_ch"><strong>3</strong> </span>Verse two.</p>
<p id="p3" class="p3 ss">A [<em>aleph</em>]<span id="footnotesource5"></span><a epub:type="noteref" href="#footnote5">*</a></p>
<div class="groupFootnote"><aside epub:type="footnote">
<div epub:type="footnote" id="footnote1"><p id="p90"><a href="x.xhtml#footnotesource1">^ <span class="footnoteref">Bk. 3:2</span></a> Heading note for verse two.</p></div>
<div epub:type="footnote" id="footnote5"><p id="p91"><a href="x.xhtml#footnotesource5">^ <span class="footnoteref">Bk. 3</span></a> Acrostic note.</p></div>
<div epub:type="footnote" id="footnote9"><p id="p92"><a href="x.xhtml#footnotesource9">^ <span class="footnoteref">Bk. 9:1</span></a> Orphan note.</p></div>
</aside></div>
</body>
</html>''';

      final footnotes = <Footnote>[];
      final verses = parseChapterXhtml(
        xhtml,
        bookId: 19,
        expectedChapter: 3,
        footnotesOut: footnotes,
      );

      expect(verses.map((v) => v.verse).toList(), <int>[2]);
      expect(footnotes.map((f) => f.noteNumber).toList(), <int>[1, 5, 9]);
      expect(footnotes.every((f) => f.verse == 2), isTrue);
      expect(footnotes.every((f) => f.offset == null), isTrue);
      expect(footnotes[0].label, 'Bk. 3:2');
      expect(footnotes[0].text, 'Heading note for verse two.');
      expect(footnotes[1].label, 'Bk. 3');
      expect(footnotes[1].text, 'Acrostic note.');
      expect(footnotes[2].label, 'Bk. 9:1');
      expect(footnotes[2].text, 'Orphan note.');
    });
  });

  group('parseChapterXhtml headings', () {
    test('extracts sw/ss/sd headings with anchors, order, and kind', () {
      const xhtml = '''
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<body>
<p class="w_navigation w_biblebookname"><a href="biblebooknav.xhtml">Book</a></p>
<header><h1 id="p1" data-pid="1"><strong>PSALMS</strong></h1></header>
<p id="p3" data-pid="3" class="p3 sw"><span id="pos50"></span>Синтетическое надписание псалма<span id="footnotesource1"></span><a epub:type="noteref" href="#footnote1">*</a>.</p>
<p id="p4" class="p4 ss">РАЗДЕЛ ПЕРВЫЙ</p>
<p id="p5" class="p5 sl"><span id="chapter1"></span><span id="chapter1_verse1"></span><span class="w_ch"><strong>1</strong> </span>Первый стих.</p>
<p id="p6" class="p6 ss">א [<em>а́леф</em>]</p>
<p id="p7" class="p7 sl"><span id="chapter1_verse2"></span><strong><sup>2</sup></strong>\u202FВторой стих. <span id="page9" class="pageNum" aria-hidden="true"></span></p>
<p id="p8" class="p8 ss">Подпись<span id="footnotesource5"></span><a epub:type="noteref" href="#footnote5">*</a></p>
<p id="p9" class="p9 sd">(Редакционная пометка.)</p>
</body>
</html>''';

      final headings = <Heading>[];
      final verses = parseChapterXhtml(
        xhtml,
        bookId: 19,
        expectedChapter: 1,
        headingsOut: headings,
      );

      expect(verses.map((v) => v.text).toList(), <String>[
        'Первый стих.',
        'Второй стих.',
      ]);
      expect(headings, hasLength(5));
      expect(
        headings
            .map((h) => (h.kind, h.afterVerse, h.order, h.text))
            .toList(),
        <(HeadingKind, int, int, String)>[
          (
            HeadingKind.superscription,
            0,
            0,
            'Синтетическое надписание псалма.',
          ),
          (HeadingKind.section, 0, 1, 'РАЗДЕЛ ПЕРВЫЙ'),
          (HeadingKind.section, 1, 0, 'א [а́леф]'),
          (HeadingKind.section, 2, 0, 'Подпись'),
          (HeadingKind.note, 2, 1, '(Редакционная пометка.)'),
        ],
      );
      expect(headings.every((h) => h.bookId == 19 && h.chapter == 1), isTrue);
    });

    test('omits headings when headingsOut is not provided', () {
      const xhtml = '''
<html xmlns="http://www.w3.org/1999/xhtml">
<body>
<p class="p1 sw">Надписание.</p>
<p class="p2 sb"><span id="chapter4"></span><span id="chapter4_verse1"></span><span class="w_ch"><strong>4</strong> </span>Стих.</p>
<p class="p3 ss">Послесловие.</p>
</body>
</html>''';

      final verses = parseChapterXhtml(xhtml, bookId: 39, expectedChapter: 4);
      expect(verses, hasLength(1));
      expect(verses.single.text, 'Стих.');
    });
  });

  test('parseEpubBytes rejects invalid UTF-8 with EpubValidationException', () {
    final allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
    final archive = Archive()
      ..addFile(ArchiveFile('META-INF/container.xml', 2, <int>[0xFF, 0xFE]));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    expect(
      () => parseEpubBytes(bytes, expectedBooks: allBooks),
      throwsA(isA<EpubValidationException>()),
    );
  });
}
