import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';

/// Builds a 100% synthetic EPUB 3.0 archive conforming to `docs/EPUB_SPEC.md`
/// with zero real Bible text, plus optional fault-injection flags for tests.
Uint8List buildSyntheticMiniEpub({
  List<Book>? books,
  bool omitLastBook = false,
  bool dropChapterInBook1 = false,
  bool emptyChapterBook1Ch1 = false,
  bool omitBook1Ch1FromSpine = false,
  bool mismatchVerseNav = false,
}) {
  final referenceBooks =
      books ?? parseBooksCsv(File('assets/books.csv').readAsStringSync());
  final navBooks = omitLastBook
      ? referenceBooks.take(referenceBooks.length - 1).toList()
      : referenceBooks;

  final archive = Archive();
  final manifestItems = <String>[];
  final spineRefs = <String>[];
  var itemCounter = 1;

  void addFile(
    String path,
    String content, {
    bool inManifest = false,
    String mediaType = 'application/xhtml+xml',
    String? properties,
    bool inSpine = false,
    bool linear = true,
    String? fixedId,
  }) {
    final file = ArchiveFile.string(path, content);
    if (path == 'mimetype') {
      file.compression = CompressionType.none;
    }
    archive.addFile(file);

    if (inManifest) {
      final id = fixedId ?? 'item${itemCounter++}';
      final opfHref = path.startsWith('OEBPS/') ? path.substring(6) : path;
      final propsAttr = properties != null ? ' properties="$properties"' : '';
      manifestItems.add(
        '<item id="$id"$propsAttr href="$opfHref" media-type="$mediaType" />',
      );
      if (inSpine) {
        final linearAttr = linear ? '' : ' linear="no"';
        spineRefs.add('<itemref idref="$id"$linearAttr />');
      }
    }
  }

  addFile('mimetype', 'application/epub+zip');
  addFile('META-INF/container.xml', '''<?xml version="1.0" encoding="utf-8" ?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
<rootfiles>
<rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
</rootfiles>
</container>''');

  addFile(
    'OEBPS/toc.xhtml',
    '''<?xml version="1.0" encoding="utf-8" ?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
<head><title>Synthetic Bible</title></head>
<body>
<nav epub:type="toc" id="toc">
<ol>
<li id="chapter1"><a href="biblebooknav.xhtml">Guide</a></li>
</ol>
</nav>
</body>
</html>''',
    inManifest: true,
    fixedId: 'toc',
    properties: 'nav',
    inSpine: true,
    linear: false,
  );

  // Build biblebooknav.xhtml
  final bookRows = StringBuffer();
  bookRows.writeln('<tr><td colspan="5"><strong>Old</strong></td></tr>');
  for (var i = 0; i < navBooks.length; i++) {
    final book = navBooks[i];
    if (i == 39) {
      bookRows.writeln('<tr><td colspan="5"><strong>New</strong></td></tr>');
    }
    if (i % 5 == 0 || i == 39) {
      if (i > 0 && i != 39) bookRows.writeln('</tr>');
      bookRows.write('<tr>');
    }
    final docId = 1001061104 + book.id;
    final href = book.chapters > 1
        ? 'biblechapternav${book.id}.xhtml'
        : '$docId.xhtml';
    bookRows.write(
      '<td class="w_navigation w_bibleBook"><a href="$href">${book.code}</a></td>',
    );
  }
  bookRows.writeln('</tr>');

  addFile(
    'OEBPS/biblebooknav.xhtml',
    '''<?xml version="1.0" encoding="utf-8" ?>
<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="ru">
<head><meta charset="utf-8" /><title>Guide</title></head>
<body><table class="w_navigation w_bibleBook">$bookRows</table></body>
</html>''',
    inManifest: true,
    inSpine: true,
  );

  // Non-Bible -extracted and -split files matching docs/EPUB_SPEC.md
  addFile(
    'OEBPS/1001061105-extracted.xhtml',
    '''<?xml version="1.0" encoding="utf-8" ?>
<html xmlns="http://www.w3.org/1999/xhtml"><head><title>Ext</title></head>
<body><div class="groupExt"></div></body></html>''',
    inManifest: true,
    inSpine: true,
    linear: false,
  );
  addFile(
    'OEBPS/1001061173-split2.xhtml',
    '''<?xml version="1.0" encoding="utf-8" ?>
<html xmlns="http://www.w3.org/1999/xhtml"><head><title>Index</title></head>
<body><p class="p1 sb">Synthetic index entry.</p></body></html>''',
    inManifest: true,
    inSpine: true,
  );

  final verseNavFiles = <({String path, String content})>[];

  for (final book in referenceBooks) {
    final docId = 1001061104 + book.id;
    final chapterCount = (dropChapterInBook1 && book.id == 1)
        ? book.chapters - 1
        : book.chapters;

    if (book.chapters > 1) {
      final chCells = StringBuffer('<tr>');
      for (var c = 1; c <= chapterCount; c++) {
        if (c > 1 && (c - 1) % 5 == 0) chCells.write('</tr><tr>');
        final href = c == 1 ? '$docId.xhtml' : '$docId-split$c.xhtml';
        chCells.write(
          '<td class="w_navigation w_bibleChapter"><a href="$href">$c</a></td>',
        );
      }
      chCells.write('</tr>');
      addFile(
        'OEBPS/biblechapternav${book.id}.xhtml',
        '''<?xml version="1.0" encoding="utf-8" ?>
<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="ru">
<head><meta charset="utf-8" /><title>${book.name}</title></head>
<body><h2 class="w_navigation w_bibleChapter"><a href="biblebooknav.xhtml">${book.name}</a></h2>
<table class="w_navigation w_bibleChapter">$chCells</table></body>
</html>''',
        inManifest: true,
        inSpine: true,
      );
    }

    for (var c = 1; c <= chapterCount; c++) {
      final fileName = c == 1 ? '$docId.xhtml' : '$docId-split$c.xhtml';
      final built = _buildSyntheticChapter(
        book: book,
        chapter: c,
        docId: docId,
        fileName: fileName,
        emptyChapter: emptyChapterBook1Ch1 && book.id == 1 && c == 1,
      );

      final includeInSpine = !(omitBook1Ch1FromSpine && book.id == 1 && c == 1);
      addFile(
        'OEBPS/$fileName',
        built.xhtml,
        inManifest: true,
        inSpine: includeInSpine,
      );

      final navVerses = (mismatchVerseNav && book.id == 1 && c == 1)
          ? <int>[...built.verses, 99]
          : built.verses;
      final vLinks = navVerses
          .map(
            (v) =>
                '<td class="w_navigation w_bibleVerse"><a href="$fileName#chapter${c}_verse$v">$v</a></td>',
          )
          .join(' ');
      verseNavFiles.add((
        path: 'OEBPS/bibleversenav${book.id}_$c.xhtml',
        content:
            '''<?xml version="1.0" encoding="utf-8" ?>
<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="ru">
<head><meta charset="utf-8" /><title>${book.name}</title></head>
<body><table class="w_navigation w_bibleVerse"><tr>$vLinks</tr></table></body>
</html>''',
      ));
    }
  }

  for (final vn in verseNavFiles) {
    addFile(vn.path, vn.content, inManifest: true, inSpine: true);
  }

  addFile('OEBPS/content.opf', '''<?xml version="1.0" encoding="utf-8" ?>
<package version="3.0" xmlns="http://www.idpf.org/2007/opf" unique-identifier="BookId">
<metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
<dc:title>Synthetic Test Bible</dc:title>
<dc:language>ru</dc:language>
<dc:identifier id="BookId">urn:uuid:00000000-0000-0000-0000-000000000001</dc:identifier>
</metadata>
<manifest>
${manifestItems.join('\n')}
</manifest>
<spine toc="ncx" page-progression-direction="ltr">
${spineRefs.join('\n')}
</spine>
</package>''');

  return ZipEncoder().encodeBytes(archive);
}

({String xhtml, List<int> verses}) _buildSyntheticChapter({
  required Book book,
  required int chapter,
  required int docId,
  required String fileName,
  required bool emptyChapter,
}) {
  final headerBlock = chapter == 1
      ? '<header><h1 id="p1" data-pid="1"><span id="page1" class="pageNum" aria-hidden="true" data-no="1" data-before-text="1"></span><strong>${book.name.toUpperCase()}</strong></h1></header>\n'
      : '';
  final navLine = book.chapters > 1
      ? '<p class="w_navigation w_biblebookname"><a href="biblebooknav.xhtml">${book.name}</a> <a href="biblechapternav${book.id}.xhtml">$chapter</a> : <a href="bibleversenav${book.id}_$chapter.xhtml">1 - 2</a></p>'
      : '<p class="w_navigation w_biblebookname"><a href="biblebooknav.xhtml">${book.name}</a> <a href="bibleversenav${book.id}_1.xhtml">1 - 2</a></p>';

  String bodyContent;
  List<int> verses;

  if (emptyChapter) {
    bodyContent =
        '<p id="p2" data-pid="2" class="p2 sb"><span id="chapter$chapter"></span></p>';
    verses = const <int>[];
  } else if (book.id == 1 && chapter == 1) {
    // Multi-verse sb, pageNum, pos anchor, footnote
    bodyContent =
        '''<p id="p2" data-pid="2" class="p2 sb"><span id="pos44"></span><span id="chapter1"></span><span id="chapter1_verse1"></span><span class="w_ch"><strong>1</strong> </span>Synthetic gen one<span id="footnotesource1"></span><a epub:type="noteref" href="#footnote1">*</a> <span id="page43" class="pageNum" aria-hidden="true" data-no="43" data-before-text="43"></span>alpha. <span id="chapter1_verse2"></span><strong><sup>2</sup></strong>\u202FSynthetic gen two.</p>
<div class="groupFootnote"><aside epub:type="footnote"><div epub:type="footnote" id="footnote1"><p id="p900" data-pid="900"><a href="$fileName#footnotesource1">^ <span class="footnoteref">Synth 1:1</span></a> Synthetic note one.</p></div></aside></div>''';
    verses = const <int>[1, 2];
  } else if (book.id == 1 && chapter == 2) {
    // Multi-paragraph continuation sb -> sz
    bodyContent = '''<p id="p10" data-pid="10" class="p10 sb"><span id="chapter2"></span><span id="chapter2_verse1"></span><span class="w_ch"><strong>2</strong> </span>Synthetic line one:</p>
<p id="p11" data-pid="11" class="p11 sz">Synthetic line two.</p>''';
    verses = const <int>[1];
  } else if (book.id == 9 && chapter == 2) {
    // Rare sl continuation without verse anchor
    bodyContent = '''<p id="p10" data-pid="10" class="p10 sb"><span id="chapter2"></span><span id="chapter2_verse1"></span><span class="w_ch"><strong>2</strong> </span>Synthetic intro:</p>
<p id="p11" data-pid="11" class="p11 sl">— Synthetic continuation sl.</p>''';
    verses = const <int>[1];
  } else if (book.id == 19 && chapter == 1) {
    // p.ss book divider + poetic sl/sz with U+00A0 before <strong><sup>
    bodyContent = '''<p id="p2" data-pid="2" class="p2 ss">BOOK ONE</p>
<p id="p3" data-pid="3" class="p3 sl"><span id="chapter1"></span><span id="chapter1_verse1"></span><span class="w_ch"><strong>1</strong> </span>Synthetic psalm one line a,</p><p data-pid="3" class="p3 sz">Synthetic psalm one line b.</p>
<p id="p4" data-pid="4" class="p4 sl"><span id="chapter1_verse2"></span>\u00A0<strong><sup>2</sup></strong>\u202FSynthetic psalm two.</p>''';
    verses = const <int>[1, 2];
  } else if (book.id == 19 && chapter == 3) {
    // p.sw superscription with footnote + <em> inside verse
    bodyContent =
        '''<p id="p25" data-pid="25" class="p25 sw">Synthetic psalm title<span id="footnotesource11"></span><a epub:type="noteref" href="#footnote11">*</a>.</p>
<p id="p26" data-pid="26" class="p26 sl"><span id="chapter3"></span><span id="chapter3_verse1"></span><span class="w_ch"><strong>3</strong> </span>Synthetic psalm three verse one. <em>(Sela.)</em></p>
<div class="groupFootnote"><aside epub:type="footnote"><div epub:type="footnote" id="footnote11"><p id="p901" data-pid="901"><a href="$fileName#footnotesource11">^ <span class="footnoteref">Synth 3:1</span></a> Synthetic title note.</p></div></aside></div>''';
    verses = const <int>[1];
  } else if (book.id == 19 && chapter == 111) {
    // Acrostic p.ss splitting a verse between sl and sz + footnote in p.ss
    bodyContent =
        '''<p id="p50" data-pid="50" class="p50 sl"><span id="chapter111"></span><span id="chapter111_verse1"></span><span class="w_ch"><strong>111</strong> </span>Synthetic acrostic head.</p>
<p id="p51" data-pid="51" class="p51 ss">A [<em>aleph</em>]<span id="footnotesource50"></span><a epub:type="noteref" href="#footnote50">*</a></p>
<p id="p52" data-pid="52" class="p52 sl"><span id="chapter111_verse2"></span>\u00A0<strong><sup>2</sup></strong>\u202FSynthetic verse two part a,</p><p data-pid="52" class="p52 ss">B [<em>bet</em>]</p><p data-pid="52" class="p52 sz">Synthetic verse two part b.</p>
<div class="groupFootnote"><aside epub:type="footnote"><div epub:type="footnote" id="footnote50"><p id="p902" data-pid="902"><a href="$fileName#footnotesource50">^ <span class="footnoteref">Synth 111:1</span></a> Synthetic acrostic note.</p></div></aside></div>''';
    verses = const <int>[1, 2];
  } else if (book.chapters == 1) {
    // Single-chapter book: no span.w_ch, <strong><sup>1</sup></strong>, duplicate empty + non-empty groupFootnote
    bodyContent =
        '''<p id="p2" data-pid="2" class="p2 sb"><span id="chapter1"></span><span id="chapter1_verse1"></span><strong><sup>1</sup></strong>\u202FSynthetic single chapter verse one.</p>
<div class="groupFootnote"></div>
<div class="groupFootnote"><aside epub:type="footnote"><div epub:type="footnote" id="footnote1"><p id="p903" data-pid="903"><a href="$fileName#footnotesource1">^ <span class="footnoteref">${book.code} 1</span></a> Synthetic single note.</p></div></aside></div>''';
    verses = const <int>[1];
  } else if (book.id == 35 && chapter == 3) {
    // p.ss postscript after last verse
    bodyContent = '''<p id="p76" data-pid="76" class="p76 sl"><span id="chapter3"></span><span id="chapter3_verse1"></span><span class="w_ch"><strong>3</strong> </span>Synthetic prayer verse.</p>
<p id="p77" data-pid="77" class="p77 ss">Synthetic musical postscript.</p>''';
    verses = const <int>[1];
  } else if (book.id == 39 && chapter == 4) {
    // p.sd editorial note after last verse
    bodyContent = '''<p id="p41" data-pid="41" class="p41 sb"><span id="chapter4"></span><span id="chapter4_verse1"></span><span class="w_ch"><strong>4</strong> </span>Synthetic last OT verse.</p>
<p id="p42" data-pid="42" class="p42 sd">(Synthetic editorial divider.)</p>''';
    verses = const <int>[1];
  } else if (book.id == 40 && chapter == 17) {
    // Omitted verse with —— and footnote
    bodyContent =
        '''<p id="p2" data-pid="2" class="p2 sb"><span id="chapter17"></span><span id="chapter17_verse1"></span><span class="w_ch"><strong>17</strong> </span>Synthetic normal verse. <span id="chapter17_verse2"></span><strong><sup>2</sup></strong>\u202F——<span id="footnotesource2"></span><a epub:type="noteref" href="#footnote2">*</a></p>
<div class="groupFootnote"><aside epub:type="footnote"><div epub:type="footnote" id="footnote2"><p id="p904" data-pid="904"><a href="$fileName#footnotesource2">^ <span class="footnoteref">Synth 17:2</span></a> Synthetic omitted note.</p></div></aside></div>''';
    verses = const <int>[1, 2];
  } else if (book.id == 43 && chapter == 8) {
    // John 8 style: starts at verse 12 with BOTH span.w_ch and <strong><sup>12</sup></strong>
    bodyContent = '''<p id="p58" data-pid="58" class="p58 sb"><span id="chapter8"></span><span id="chapter8_verse12"></span><span class="w_ch"><strong>8</strong> </span><strong><sup>12</sup></strong>\u202FSynthetic verse twelve. <span id="chapter8_verse13"></span><strong><sup>13</sup></strong>\u202FSynthetic verse thirteen.</p>''';
    verses = const <int>[12, 13];
  } else if (book.id == 47 && chapter == 13) {
    // Single empty groupFootnote
    bodyContent = '''<p id="p2" data-pid="2" class="p2 sb"><span id="chapter13"></span><span id="chapter13_verse1"></span><span class="w_ch"><strong>13</strong> </span>Synthetic last chapter without footnotes.</p>
<div class="groupFootnote"></div>''';
    verses = const <int>[1];
  } else if (book.id == 66 && chapter == 22) {
    // Prosaic sb continuation without anchor + duplicate empty groupFootnote
    bodyContent = '''<p id="p2" data-pid="2" class="p2 sb"><span id="chapter22"></span><span id="chapter22_verse1"></span><span class="w_ch"><strong>22</strong> </span>Synthetic final verse line one.</p>
<p id="p3" data-pid="3" class="p3 sb">Synthetic final verse line two.</p>
<div class="groupFootnote"></div>''';
    verses = const <int>[1];
  } else {
    bodyContent =
        '<p id="p2" data-pid="2" class="p2 sb"><span id="chapter$chapter"></span><span id="chapter${chapter}_verse1"></span><span class="w_ch"><strong>$chapter</strong> </span>Synthetic ${book.code} $chapter:1.</p>';
    verses = const <int>[1];
  }

  final xhtml =
      '''<?xml version="1.0" encoding="utf-8" ?>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="ru">
<head><meta charset="utf-8" /><title>${book.name} $chapter</title></head>
<body class="jwac docClass-1 pub-nwt docId-$docId">$navLine
$headerBlock$bodyContent
</body>
</html>''';

  return (xhtml: xhtml, verses: verses);
}
