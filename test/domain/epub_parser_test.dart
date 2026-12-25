import 'package:bib_go/domain/epub_import_models.dart';
import 'package:bib_go/domain/epub_parser.dart';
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
}
