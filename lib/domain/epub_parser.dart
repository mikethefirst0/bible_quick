import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;

import 'epub_import_models.dart';
import 'models/book.dart';
import 'models/verse.dart';
import 'text_normalizer.dart';

final RegExp _selfClosingXmlTagPattern = RegExp(
  r'<([a-zA-Z][\w:-]*)([^>]*?)\s*/>',
);
final RegExp _chapterAnchorPattern = RegExp(r'^chapter(\d+)$');
final RegExp _verseAnchorPattern = RegExp(r'^chapter(\d+)_verse(\d+)$');
final RegExp _posAnchorPattern = RegExp(r'^pos\d+$');
final RegExp _footnoteSourcePattern = RegExp(r'^footnotesource\d+$');
final RegExp _lineTrimPattern = RegExp(
  r'^[\s\u00A0\u202F]+|[\s\u00A0\u202F]+$',
);

/// Parsed books, verses, and validation metadata extracted from an EPUB.
class ParsedEpub {
  /// Creates a [ParsedEpub].
  const ParsedEpub({
    required this.books,
    required this.verses,
    required this.chaptersCount,
    required this.missingVerses,
  });

  /// Validated list of all 66 books.
  final List<Book> books;

  /// Extracted verses across all chapters.
  final List<Verse> verses;

  /// Total number of parsed chapters.
  final int chaptersCount;

  /// Verse numbers missing from chapters, logged without inventing text.
  final List<MissingVerseEntry> missingVerses;
}

class _ManifestItem {
  const _ManifestItem({
    required this.id,
    required this.href,
    required this.properties,
  });

  final String id;
  final String href;
  final String properties;
}

class _ChapterRef {
  const _ChapterRef({required this.chapterNumber, required this.path});

  final int chapterNumber;
  final String path;
}

/// Parses and validates EPUB bytes according to `docs/EPUB_SPEC.md`.
ParsedEpub parseEpubBytes(
  Uint8List epubBytes, {
  required List<Book> expectedBooks,
  bool allowPartialBooks = false,
  void Function(EpubImportProgress)? onProgress,
}) {
  if (expectedBooks.length != 66) {
    throw EpubValidationException(
      'Expected 66 reference books from books.csv, got ${expectedBooks.length}.',
    );
  }

  onProgress?.call(
    const EpubImportProgress(
      stage: EpubImportStage.readingArchive,
      current: 0,
      total: 1,
      message: 'Reading EPUB archive...',
    ),
  );

  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(epubBytes);
  } catch (e) {
    throw EpubValidationException('Failed to decode EPUB ZIP archive: $e');
  }

  final filesByPath = <String, ArchiveFile>{};
  for (final file in archive.files) {
    if (file.isFile) {
      filesByPath[p.posix.normalize(file.name)] = file;
    }
  }

  String readUtf8(String archivePath) {
    final normalized = p.posix.normalize(archivePath);
    final file = filesByPath[normalized];
    if (file == null) {
      throw EpubValidationException('Missing required EPUB entry: $normalized');
    }
    final bytes = file.readBytes() ?? file.content;
    return utf8.decode(bytes);
  }

  onProgress?.call(
    const EpubImportProgress(
      stage: EpubImportStage.readingArchive,
      current: 1,
      total: 1,
      message: 'EPUB archive opened.',
    ),
  );

  // 1. META-INF/container.xml -> content.opf path
  final containerXml = _expandSelfClosingXmlTags(
    readUtf8('META-INF/container.xml'),
  );
  final containerDoc = html_parser.parse(containerXml);
  final rootfile = containerDoc.querySelector('rootfile');
  final opfPathRaw = rootfile?.attributes['full-path']?.trim();
  if (opfPathRaw == null || opfPathRaw.isEmpty) {
    throw const EpubValidationException(
      'META-INF/container.xml does not specify a rootfile full-path.',
    );
  }
  final opfPath = p.posix.normalize(opfPathRaw);
  final opfDir = p.posix.dirname(opfPath);

  onProgress?.call(
    const EpubImportProgress(
      stage: EpubImportStage.parsingSpine,
      current: 0,
      total: 1,
      message: 'Parsing OPF manifest and spine...',
    ),
  );

  // 2. content.opf -> manifest & spine
  final opfXml = _expandSelfClosingXmlTags(readUtf8(opfPath));
  final opfDoc = html_parser.parse(opfXml);

  final manifest = <String, _ManifestItem>{};
  for (final item in opfDoc.querySelectorAll('manifest item')) {
    final id = item.attributes['id']?.trim();
    final href = item.attributes['href']?.trim();
    if (id == null || id.isEmpty || href == null || href.isEmpty) {
      continue;
    }
    manifest[id] = _ManifestItem(
      id: id,
      href: _resolveHref(opfDir, href),
      properties: item.attributes['properties']?.trim() ?? '',
    );
  }

  final spineRefs = opfDoc.querySelectorAll('spine itemref');
  if (spineRefs.isEmpty) {
    throw const EpubValidationException(
      'OPF spine contains no itemref entries.',
    );
  }

  final linearSpineHrefSet = <String>{};
  for (final itemref in spineRefs) {
    final idref = itemref.attributes['idref']?.trim();
    if (idref == null || idref.isEmpty) {
      throw const EpubValidationException('OPF spine itemref missing idref.');
    }
    final manifestItem = manifest[idref];
    if (manifestItem == null) {
      throw EpubValidationException(
        'OPF spine idref "$idref" not found in manifest.',
      );
    }
    if (itemref.attributes['linear']?.trim().toLowerCase() != 'no') {
      linearSpineHrefSet.add(manifestItem.href);
    }
  }

  // 3. Locate biblebooknav.xhtml
  String? bookNavPath;
  for (final item in manifest.values) {
    if (p.posix.basename(item.href) == 'biblebooknav.xhtml') {
      bookNavPath = item.href;
      break;
    }
  }
  if (bookNavPath == null) {
    for (final item in manifest.values) {
      final props = item.properties.split(RegExp(r'\s+'));
      if (props.contains('nav')) {
        final tocDoc = html_parser.parse(readUtf8(item.href));
        final firstNavLink = tocDoc.querySelector('nav#toc ol > li > a');
        final href = firstNavLink?.attributes['href']?.trim();
        if (href != null && href.isNotEmpty) {
          bookNavPath = _resolveHref(p.posix.dirname(item.href), href);
        }
        break;
      }
    }
  }
  if (bookNavPath == null) {
    throw const EpubValidationException(
      'Unable to locate biblebooknav.xhtml in EPUB.',
    );
  }

  // 4. Parse biblebooknav.xhtml -> 66 books (or subset when allowPartialBooks)
  final bookNavDoc = html_parser.parse(readUtf8(bookNavPath));
  final bookLinks = _selectNavTableLinks(
    bookNavDoc,
    tableClass: 'w_bibleBook',
    directTdOnly: true,
  );
  if (!allowPartialBooks && bookLinks.length != 66) {
    throw EpubValidationException(
      'Expected 66 books in biblebooknav.xhtml, found ${bookLinks.length}.',
    );
  }
  if (bookLinks.isEmpty) {
    throw const EpubValidationException(
      'No books found in biblebooknav.xhtml.',
    );
  }

  // 5. Resolve chapter files for every book and validate chapter counts + spine
  final chaptersByBook = <Book, List<_ChapterRef>>{};
  var totalChapters = 0;

  final chapterNavPattern = RegExp(r'biblechapternav(\d+)\.xhtml$');
  final allBookCells = bookNavDoc.querySelectorAll(
    'table.w_bibleBook td.w_bibleBook',
  );

  for (var i = 0; i < bookLinks.length; i++) {
    final link = bookLinks[i];
    final rawBookHref = link.attributes['href']?.trim();
    if (rawBookHref == null || rawBookHref.isEmpty) {
      throw EpubValidationException(
        'Missing href for book entry #$i in biblebooknav.xhtml.',
      );
    }
    final resolvedBookHref = _resolveHref(
      p.posix.dirname(bookNavPath),
      rawBookHref,
    );

    var bookNumber = i + 1;
    if (allowPartialBooks && bookLinks.length != 66) {
      final navMatch = chapterNavPattern.firstMatch(
        p.posix.basename(resolvedBookHref),
      );
      if (navMatch != null) {
        bookNumber = int.parse(navMatch.group(1)!);
      } else if (allBookCells.length == 66) {
        final td = link.parent;
        final cellIndex = td == null ? -1 : allBookCells.indexOf(td);
        if (cellIndex >= 0) {
          bookNumber = cellIndex + 1;
        }
      }
    }
    if (bookNumber < 1 || bookNumber > expectedBooks.length) {
      if (allowPartialBooks) {
        continue;
      }
      throw EpubValidationException(
        'Invalid book number $bookNumber in biblebooknav.xhtml.',
      );
    }
    final expectedBook = expectedBooks[bookNumber - 1];
    if (expectedBook.id != bookNumber) {
      throw EpubValidationException(
        'Reference book order mismatch for book $bookNumber: got ${expectedBook.id}.',
      );
    }

    final chapters = <_ChapterRef>[];
    if (p.posix.basename(resolvedBookHref).startsWith('biblechapternav')) {
      final chapterNavDoc = html_parser.parse(readUtf8(resolvedBookHref));
      final chapterLinks = _selectNavTableLinks(
        chapterNavDoc,
        tableClass: 'w_bibleChapter',
        directTdOnly: true,
      );
      for (var c = 0; c < chapterLinks.length; c++) {
        final expectedChapterNum = c + 1;
        final linkText = chapterLinks[c].text.trim();
        final parsedNum = int.tryParse(linkText);
        if (parsedNum != expectedChapterNum) {
          throw EpubValidationException(
            'Chapter numbering mismatch in ${expectedBook.code}: expected $expectedChapterNum, found "$linkText".',
          );
        }
        final chHref = chapterLinks[c].attributes['href']?.trim();
        if (chHref == null || chHref.isEmpty) {
          throw EpubValidationException(
            'Missing href for ${expectedBook.code} chapter $expectedChapterNum.',
          );
        }
        chapters.add(
          _ChapterRef(
            chapterNumber: expectedChapterNum,
            path: _resolveHref(p.posix.dirname(resolvedBookHref), chHref),
          ),
        );
      }
    } else {
      chapters.add(_ChapterRef(chapterNumber: 1, path: resolvedBookHref));
    }

    if (!allowPartialBooks && chapters.length != expectedBook.chapters) {
      throw EpubValidationException(
        'Chapter count mismatch for book ${expectedBook.id} (${expectedBook.code}, ${expectedBook.name}): '
        'expected ${expectedBook.chapters}, found ${chapters.length}.',
      );
    }

    for (final ch in chapters) {
      if (!linearSpineHrefSet.contains(ch.path)) {
        throw EpubValidationException(
          'Chapter ${expectedBook.code} ${ch.chapterNumber} (${ch.path}) is missing from linear OPF spine.',
        );
      }
      if (!filesByPath.containsKey(ch.path)) {
        throw EpubValidationException(
          'Chapter file missing in EPUB archive: ${ch.path}',
        );
      }
    }

    chaptersByBook[expectedBook] = chapters;
    totalChapters += chapters.length;
  }

  onProgress?.call(
    const EpubImportProgress(
      stage: EpubImportStage.parsingSpine,
      current: 1,
      total: 1,
      message: 'Validated 66 books and chapter spine.',
    ),
  );

  // 6. Parse every chapter and cross-check bibleversenav if present
  final allVerses = <Verse>[];
  final missingVerses = <MissingVerseEntry>[];
  var parsedChapters = 0;

  for (final entry in chaptersByBook.entries) {
    final book = entry.key;
    for (final ch in entry.value) {
      final chapterXhtml = readUtf8(ch.path);
      final chapterVerses = parseChapterXhtml(
        chapterXhtml,
        bookId: book.id,
        expectedChapter: ch.chapterNumber,
        missingVersesOut: missingVerses,
      );

      final verseNavPath = _resolveHref(
        opfDir,
        'bibleversenav${book.id}_${ch.chapterNumber}.xhtml',
      );
      if (filesByPath.containsKey(verseNavPath)) {
        _validateVerseNav(
          verseNavXhtml: readUtf8(verseNavPath),
          verseNavDir: p.posix.dirname(verseNavPath),
          expectedChapterPath: ch.path,
          extractedVerses: chapterVerses,
          book: book,
          chapter: ch.chapterNumber,
        );
      }

      allVerses.addAll(chapterVerses);
      parsedChapters++;
      onProgress?.call(
        EpubImportProgress(
          stage: EpubImportStage.parsingChapters,
          current: parsedChapters,
          total: totalChapters,
          message: 'Parsed ${book.name} ${ch.chapterNumber}',
        ),
      );
    }
  }

  return ParsedEpub(
    books: List<Book>.unmodifiable(expectedBooks),
    verses: List<Verse>.unmodifiable(allVerses),
    chaptersCount: totalChapters,
    missingVerses: List<MissingVerseEntry>.unmodifiable(missingVerses),
  );
}

/// Parses a single chapter XHTML file into [Verse] entries per `docs/EPUB_SPEC.md`.
List<Verse> parseChapterXhtml(
  String xhtml, {
  required int bookId,
  required int expectedChapter,
  List<MissingVerseEntry>? missingVersesOut,
}) {
  final doc = html_parser.parse(xhtml);
  final body = doc.body;
  if (body == null) {
    throw EpubValidationException(
      'Chapter XHTML has no <body> (book $bookId, chapter $expectedChapter).',
    );
  }

  final chapterSpans = <int>[];
  for (final pElem in body.children) {
    if (pElem.localName != 'p') continue;
    for (final span in pElem.children) {
      if (span.localName != 'span') continue;
      final id = span.attributes['id'];
      if (id == null) continue;
      final match = _chapterAnchorPattern.firstMatch(id);
      if (match != null) {
        chapterSpans.add(int.parse(match.group(1)!));
      }
    }
  }

  if (chapterSpans.length != 1 || chapterSpans.first != expectedChapter) {
    throw EpubValidationException(
      'Invalid chapter anchor for book $bookId chapter $expectedChapter: found $chapterSpans.',
    );
  }

  final verses = <Verse>[];
  int? currentVerseNum;
  var currentLines = <StringBuffer>[];
  var lastVerseNum = 0;

  void flushCurrentVerse() {
    final verseNum = currentVerseNum;
    if (verseNum == null) return;

    final cleanedLines = <String>[];
    for (final lineBuffer in currentLines) {
      final cleaned = lineBuffer.toString().replaceAll(_lineTrimPattern, '');
      if (cleaned.isNotEmpty) {
        cleanedLines.add(cleaned);
      }
    }

    final text = cleanedLines.join('\n');
    if (text.isEmpty) {
      throw EpubValidationException(
        'Empty verse text at book $bookId chapter $expectedChapter verse $verseNum.',
      );
    }

    verses.add(
      Verse(
        bookId: bookId,
        chapter: expectedChapter,
        verse: verseNum,
        text: text,
        textNorm: normalizeSearchText(text),
      ),
    );
    currentVerseNum = null;
    currentLines = <StringBuffer>[];
  }

  void walkNodes(List<dom.Node> nodes) {
    for (final node in nodes) {
      if (node is dom.Text) {
        if (currentVerseNum != null && currentLines.isNotEmpty) {
          currentLines.last.write(node.data);
        }
        continue;
      }

      if (node is! dom.Element) {
        continue;
      }

      final tag = node.localName;
      if (tag == 'span') {
        final id = node.attributes['id'] ?? '';
        final verseMatch = _verseAnchorPattern.firstMatch(id);
        if (verseMatch != null) {
          final anchorChapter = int.parse(verseMatch.group(1)!);
          final anchorVerse = int.parse(verseMatch.group(2)!);
          if (anchorChapter != expectedChapter) {
            throw EpubValidationException(
              'Verse anchor $id does not match expected chapter $expectedChapter (book $bookId).',
            );
          }
          flushCurrentVerse();
          if (anchorVerse <= lastVerseNum) {
            throw EpubValidationException(
              'Non-increasing verse number $anchorVerse after $lastVerseNum at book $bookId chapter $expectedChapter.',
            );
          }
          lastVerseNum = anchorVerse;
          currentVerseNum = anchorVerse;
          currentLines = <StringBuffer>[StringBuffer()];
          continue;
        }

        if (_chapterAnchorPattern.hasMatch(id) ||
            _posAnchorPattern.hasMatch(id) ||
            _footnoteSourcePattern.hasMatch(id) ||
            node.classes.contains('pageNum') ||
            node.classes.contains('w_ch')) {
          continue;
        }

        walkNodes(node.nodes);
        continue;
      }

      if (tag == 'strong') {
        // Per docs/EPUB_SPEC.md, <strong> in sb/sl/sz only wraps chapter/verse numbers.
        continue;
      }

      if (tag == 'a') {
        final epubType = node.attributes['epub:type'];
        final href = node.attributes['href'] ?? '';
        if (epubType == 'noteref' || href.startsWith('#footnote')) {
          continue;
        }
        walkNodes(node.nodes);
        continue;
      }

      // Preserve inline formatting text such as <em>.
      walkNodes(node.nodes);
    }
  }

  for (final child in body.children) {
    if (child.localName != 'p') {
      continue;
    }
    final classes = child.classes;
    if (classes.contains('w_navigation') ||
        classes.contains('sw') ||
        classes.contains('ss') ||
        classes.contains('sd')) {
      continue;
    }
    if (!classes.contains('sb') &&
        !classes.contains('sl') &&
        !classes.contains('sz')) {
      continue;
    }

    if (currentVerseNum != null) {
      currentLines.add(StringBuffer());
    }
    walkNodes(child.nodes);
  }

  flushCurrentVerse();

  if (verses.isEmpty) {
    throw EpubValidationException(
      'Chapter has no verses: book $bookId chapter $expectedChapter.',
    );
  }

  if (missingVersesOut != null) {
    final present = <int>{for (final v in verses) v.verse};
    final maxVerse = verses.last.verse;
    for (var v = 1; v <= maxVerse; v++) {
      if (!present.contains(v)) {
        missingVersesOut.add(
          MissingVerseEntry(bookId: bookId, chapter: expectedChapter, verse: v),
        );
      }
    }
  }

  return List<Verse>.unmodifiable(verses);
}

void _validateVerseNav({
  required String verseNavXhtml,
  required String verseNavDir,
  required String expectedChapterPath,
  required List<Verse> extractedVerses,
  required Book book,
  required int chapter,
}) {
  final doc = html_parser.parse(verseNavXhtml);
  final links = _selectNavTableLinks(
    doc,
    tableClass: 'w_bibleVerse',
    directTdOnly: false,
  );
  final navVerses = <int>[];
  for (final link in links) {
    final href = link.attributes['href']?.trim();
    if (href == null || href.isEmpty) {
      throw EpubValidationException(
        'Missing href in bibleversenav for ${book.code} $chapter.',
      );
    }
    final resolvedTarget = _resolveHref(verseNavDir, href);
    if (resolvedTarget != expectedChapterPath) {
      throw EpubValidationException(
        'bibleversenav target mismatch for ${book.code} $chapter: '
        'expected $expectedChapterPath, got $resolvedTarget.',
      );
    }
    final parsedVerse = int.tryParse(link.text.trim());
    if (parsedVerse == null) {
      throw EpubValidationException(
        'Invalid verse number "${link.text}" in bibleversenav for ${book.code} $chapter.',
      );
    }
    navVerses.add(parsedVerse);
  }

  final domVerses = extractedVerses.map((v) => v.verse).toList(growable: false);
  if (navVerses.length != domVerses.length) {
    throw EpubValidationException(
      'Verse count mismatch between DOM (${domVerses.length}) and bibleversenav (${navVerses.length}) '
      'for ${book.code} $chapter.',
    );
  }
  for (var i = 0; i < navVerses.length; i++) {
    if (navVerses[i] != domVerses[i]) {
      throw EpubValidationException(
        'Verse sequence mismatch between DOM and bibleversenav at index $i '
        'for ${book.code} $chapter: DOM=${domVerses[i]}, nav=${navVerses[i]}.',
      );
    }
  }
}

List<dom.Element> _selectNavTableLinks(
  dom.Document doc, {
  required String tableClass,
  required bool directTdOnly,
}) {
  final links = <dom.Element>[];
  for (final table in doc.querySelectorAll('table')) {
    if (!table.classes.contains('w_navigation') ||
        !table.classes.contains(tableClass)) {
      continue;
    }
    if (!directTdOnly) {
      links.addAll(table.querySelectorAll('a'));
      continue;
    }
    for (final td in table.querySelectorAll('td')) {
      if (!td.classes.contains(tableClass)) continue;
      for (final child in td.children) {
        if (child.localName == 'a') {
          links.add(child);
        }
      }
    }
  }
  return links;
}

String _expandSelfClosingXmlTags(String xml) {
  return xml.replaceAllMapped(
    _selfClosingXmlTagPattern,
    (match) => '<${match.group(1)}${match.group(2)}></${match.group(1)}>',
  );
}

String _resolveHref(String baseDir, String href) {
  final withoutFragment = href.split('#').first;
  final decoded = Uri.decodeFull(withoutFragment);
  if (baseDir.isEmpty || baseDir == '.') {
    return p.posix.normalize(decoded);
  }
  return p.posix.normalize(p.posix.join(baseDir, decoded));
}
