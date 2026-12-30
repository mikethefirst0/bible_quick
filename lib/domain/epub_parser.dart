import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;

import 'epub_import_models.dart';
import 'models/book.dart';
import 'models/footnote.dart';
import 'models/heading.dart';
import 'models/verse.dart';
import 'text_normalizer.dart';

final RegExp _selfClosingXmlTagPattern = RegExp(
  r'<([a-zA-Z][\w:-]*)([^>]*?)\s*/>',
);
final RegExp _chapterAnchorPattern = RegExp(r'^chapter(\d+)$');
final RegExp _verseAnchorPattern = RegExp(r'^chapter(\d+)_verse(\d+)$');
final RegExp _posAnchorPattern = RegExp(r'^pos\d+$');
final RegExp _footnoteSourcePattern = RegExp(r'^footnotesource\d+$');
final RegExp _footnoteHrefPattern = RegExp(r'^#footnote(\d+)$');
final RegExp _footnoteIdPattern = RegExp(r'^footnote(\d+)$');
final RegExp _lineTrimPattern = RegExp(
  r'^[\s\u00A0\u202F]+|[\s\u00A0\u202F]+$',
);
final RegExp _whitespaceRunPattern = RegExp(r'[\s\u00A0\u202F]+');

/// Placeholder written into a verse text buffer where a footnote `*` marker
/// (a[epub:type="noteref"]) appears. Removed during flush while its offset is
/// recorded in UTF-16 code units.
const int _footnoteMarkerSentinel = 0xFFFC;

/// Parsed books, verses, footnotes, and validation metadata extracted from an
/// EPUB.
class ParsedEpub {
  /// Creates a [ParsedEpub].
  const ParsedEpub({
    required this.books,
    required this.verses,
    required this.chaptersCount,
    required this.missingVerses,
    this.footnotes = const <Footnote>[],
    this.headings = const <Heading>[],
  });

  /// Validated list of all 66 books.
  final List<Book> books;

  /// Extracted verses across all chapters.
  final List<Verse> verses;

  /// Total number of parsed chapters.
  final int chaptersCount;

  /// Verse numbers missing from chapters, logged without inventing text.
  final List<MissingVerseEntry> missingVerses;

  /// Extracted footnotes (currently only produced by the NWT EPUB parser).
  final List<Footnote> footnotes;

  /// Extracted chapter headings (`p.sw`, `p.ss`, `p.sd`), currently only
  /// produced by the NWT EPUB parser.
  final List<Heading> headings;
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

  if (archive.files.length > epubMaxArchiveEntries) {
    throw EpubValidationException(
      'EPUB archive has too many entries (${archive.files.length}).',
    );
  }
  final filesByPath = <String, ArchiveFile>{};
  for (final file in archive.files) {
    if (file.isFile) {
      filesByPath[p.posix.normalize(file.name)] = file;
    }
  }
  final readSizes = <String, int>{};
  var totalReadBytes = 0;

  String readUtf8(String archivePath) {
    final normalized = p.posix.normalize(archivePath);
    final file = filesByPath[normalized];
    if (file == null) {
      throw EpubValidationException('Missing required EPUB entry: $normalized');
    }
    if (file.size > epubMaxEntryUncompressedBytes) {
      throw EpubValidationException(
        'EPUB entry "$normalized" exceeds uncompressed size limit.',
      );
    }
    final bytes = file.readBytes() ?? file.content;
    if (bytes.length > epubMaxEntryUncompressedBytes) {
      throw EpubValidationException(
        'EPUB entry "$normalized" exceeds uncompressed size limit.',
      );
    }
    if (!readSizes.containsKey(normalized)) {
      totalReadBytes += bytes.length;
      if (totalReadBytes > epubMaxTotalUncompressedBytes) {
        throw const EpubValidationException(
          'EPUB archive exceeds cumulative uncompressed size limit.',
        );
      }
      readSizes[normalized] = bytes.length;
    }
    try {
      return utf8.decode(bytes);
    } on FormatException catch (e) {
      throw EpubValidationException(
        'Invalid UTF-8 in EPUB entry "$normalized": ${e.message}',
      );
    }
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
  final allFootnotes = <Footnote>[];
  final allHeadings = <Heading>[];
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
        footnotesOut: allFootnotes,
        headingsOut: allHeadings,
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
    footnotes: List<Footnote>.unmodifiable(allFootnotes),
    headings: List<Heading>.unmodifiable(allHeadings),
  );
}

/// Parses a single chapter XHTML file into [Verse] entries per `docs/EPUB_SPEC.md`.
///
/// When [footnotesOut] is provided, footnotes defined in `div.groupFootnote`
/// are appended to it: inline notes (noteref inside verse paragraphs) carry the
/// UTF-16 [Footnote.offset] of their `*` marker in the verse text, while notes
/// from `p.sw`/`p.ss` headings and unreferenced definitions are attached to the
/// nearest verse without an inline marker.
///
/// When [headingsOut] is provided, chapter headings (`p.sw` superscriptions,
/// `p.ss` section dividers/acrostics/subscriptions, and `p.sd` editorial notes)
/// are appended in document order, anchored to the last verse seen before them.
List<Verse> parseChapterXhtml(
  String xhtml, {
  required int bookId,
  required int expectedChapter,
  List<MissingVerseEntry>? missingVersesOut,
  List<Footnote>? footnotesOut,
  List<Heading>? headingsOut,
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
  var currentMarkerNumbers = <int>[];
  var lastVerseNum = 0;
  final pendingMarkers = <_PendingFootnoteMarker>[];
  final headingOrders = <int, int>{};

  void flushCurrentVerse() {
    final verseNum = currentVerseNum;
    if (verseNum == null) return;

    final textBuffer = StringBuffer();
    final markerOffsets = <int>[];
    var hasLine = false;
    for (final lineBuffer in currentLines) {
      final cleaned = lineBuffer.toString().replaceAll(_lineTrimPattern, '');
      final lineText = StringBuffer();
      final lineMarkerOffsets = <int>[];
      var codeUnitIndex = 0;
      for (final rune in cleaned.runes) {
        if (rune == _footnoteMarkerSentinel) {
          lineMarkerOffsets.add(codeUnitIndex);
        } else {
          lineText.writeCharCode(rune);
          codeUnitIndex += rune > 0xFFFF ? 2 : 1;
        }
      }

      final cleanedLine = lineText.toString();
      if (cleanedLine.isEmpty) {
        markerOffsets.addAll(
          List<int>.filled(lineMarkerOffsets.length, textBuffer.length),
        );
        continue;
      }
      if (hasLine) {
        textBuffer.write('\n');
      }
      final lineStart = textBuffer.length;
      textBuffer.write(cleanedLine);
      hasLine = true;
      for (final offsetInLine in lineMarkerOffsets) {
        markerOffsets.add(lineStart + offsetInLine);
      }
    }

    final text = textBuffer.toString();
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
    final markerCount = currentMarkerNumbers.length < markerOffsets.length
        ? currentMarkerNumbers.length
        : markerOffsets.length;
    for (var i = 0; i < markerCount; i++) {
      pendingMarkers.add(
        _PendingFootnoteMarker(
          verse: verseNum,
          noteNumber: currentMarkerNumbers[i],
          offset: markerOffsets[i],
        ),
      );
    }
    currentVerseNum = null;
    currentLines = <StringBuffer>[];
    currentMarkerNumbers = <int>[];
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
          currentMarkerNumbers = <int>[];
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
          final noteMatch = _footnoteHrefPattern.firstMatch(href.trim());
          if (noteMatch != null &&
              currentVerseNum != null &&
              currentLines.isNotEmpty) {
            currentLines.last.writeCharCode(_footnoteMarkerSentinel);
            currentMarkerNumbers.add(int.parse(noteMatch.group(1)!));
          }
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
    if (classes.contains('w_navigation')) {
      continue;
    }
    final HeadingKind? headingKind = classes.contains('sw')
        ? HeadingKind.superscription
        : classes.contains('ss')
        ? HeadingKind.section
        : classes.contains('sd')
        ? HeadingKind.note
        : null;
    if (headingKind != null) {
      if (headingsOut != null) {
        final text = _extractHeadingText(child);
        if (text.isNotEmpty) {
          final order = headingOrders[lastVerseNum] ?? 0;
          headingOrders[lastVerseNum] = order + 1;
          headingsOut.add(
            Heading(
              bookId: bookId,
              chapter: expectedChapter,
              afterVerse: lastVerseNum,
              order: order,
              kind: headingKind,
              text: text,
            ),
          );
        }
      }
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

  if (footnotesOut != null) {
    final definitions = _parseFootnoteDefinitions(body);
    if (definitions.isNotEmpty) {
      final chapterFootnotes = <Footnote>[];
      final versesByNumber = <int, Verse>{
        for (final verse in verses) verse.verse: verse,
      };
      final attachedNoteNumbers = <int>{};
      for (final marker in pendingMarkers) {
        if (!attachedNoteNumbers.add(marker.noteNumber)) {
          continue;
        }
        final definition = definitions[marker.noteNumber];
        final targetVerse = versesByNumber[marker.verse];
        if (definition == null || targetVerse == null) {
          continue;
        }
        chapterFootnotes.add(
          Footnote(
            bookId: bookId,
            chapter: expectedChapter,
            verse: marker.verse,
            noteNumber: definition.noteNumber,
            text: definition.text,
            label: definition.label,
            offset: marker.offset.clamp(0, targetVerse.text.length),
          ),
        );
      }

      // Notes without an inline verse marker (e.g. p.sw superscriptions and
      // p.ss acrostic headings) attach to the nearest verse from the
      // footnoteref label, falling back to the first verse of the chapter.
      final firstVerseNumber = verses.first.verse;
      for (final definition in definitions.values) {
        if (attachedNoteNumbers.contains(definition.noteNumber)) {
          continue;
        }
        final labelVerse = _verseNumberFromFootnoteLabel(definition.label);
        final targetVerseNumber =
            labelVerse != null && versesByNumber.containsKey(labelVerse)
            ? labelVerse
            : firstVerseNumber;
        chapterFootnotes.add(
          Footnote(
            bookId: bookId,
            chapter: expectedChapter,
            verse: targetVerseNumber,
            noteNumber: definition.noteNumber,
            text: definition.text,
            label: definition.label,
          ),
        );
      }

      chapterFootnotes.sort(_compareFootnotes);
      footnotesOut.addAll(chapterFootnotes);
    }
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

/// Extracts visible heading text, dropping page/position anchors and footnote
/// reference markers while preserving inline formatting such as `<em>`.
String _extractHeadingText(dom.Element element) {
  final buffer = StringBuffer();

  void walk(List<dom.Node> nodes) {
    for (final node in nodes) {
      if (node is dom.Text) {
        buffer.write(node.data);
        continue;
      }
      if (node is! dom.Element) {
        continue;
      }
      final tag = node.localName;
      if (tag == 'span') {
        final id = node.attributes['id'] ?? '';
        if (_chapterAnchorPattern.hasMatch(id) ||
            _verseAnchorPattern.hasMatch(id) ||
            _posAnchorPattern.hasMatch(id) ||
            _footnoteSourcePattern.hasMatch(id) ||
            node.classes.contains('pageNum')) {
          continue;
        }
      }
      if (tag == 'a') {
        final href = (node.attributes['href'] ?? '').trim();
        if (node.attributes['epub:type'] == 'noteref' ||
            href.startsWith('#footnote')) {
          continue;
        }
      }
      walk(node.nodes);
    }
  }

  walk(element.nodes);
  return buffer.toString().replaceAll(_whitespaceRunPattern, ' ').trim();
}

class _PendingFootnoteMarker {
  const _PendingFootnoteMarker({
    required this.verse,
    required this.noteNumber,
    required this.offset,
  });

  final int verse;
  final int noteNumber;
  final int offset;
}

class _FootnoteDefinition {
  const _FootnoteDefinition({
    required this.noteNumber,
    required this.label,
    required this.text,
  });

  final int noteNumber;
  final String label;
  final String text;
}

Map<int, _FootnoteDefinition> _parseFootnoteDefinitions(dom.Element body) {
  final definitions = <int, _FootnoteDefinition>{};
  for (final group in body.children) {
    if (group.localName != 'div' || !group.classes.contains('groupFootnote')) {
      continue;
    }
    for (final aside in group.children) {
      if (aside.localName != 'aside' ||
          aside.attributes['epub:type'] != 'footnote') {
        continue;
      }
      for (final entry in aside.children) {
        if (entry.localName != 'div' ||
            entry.attributes['epub:type'] != 'footnote') {
          continue;
        }
        final id = entry.attributes['id'] ?? '';
        final match = _footnoteIdPattern.firstMatch(id);
        if (match == null) {
          continue;
        }
        final noteNumber = int.parse(match.group(1)!);
        if (definitions.containsKey(noteNumber)) {
          continue;
        }
        final parsed = _parseFootnoteEntry(entry);
        if (parsed == null) {
          continue;
        }
        definitions[noteNumber] = _FootnoteDefinition(
          noteNumber: noteNumber,
          label: parsed.label,
          text: parsed.text,
        );
      }
    }
  }
  return definitions;
}

({String label, String text})? _parseFootnoteEntry(dom.Element entry) {
  dom.Element? paragraph;
  for (final child in entry.children) {
    if (child.localName == 'p') {
      paragraph = child;
      break;
    }
  }
  if (paragraph == null) {
    return null;
  }

  var label = '';
  for (final span in paragraph.querySelectorAll('span.footnoteref')) {
    label = _collapseFootnoteWhitespace(span.text);
    break;
  }

  final hasBacklink = paragraph.nodes.any(
    (node) => node is dom.Element && node.localName == 'a',
  );
  var backlinkSkipped = !hasBacklink;
  final bodyBuffer = StringBuffer();
  for (final node in paragraph.nodes) {
    if (!backlinkSkipped) {
      if (node is dom.Element && node.localName == 'a') {
        backlinkSkipped = true;
      }
      continue;
    }
    _appendFootnoteText(node, bodyBuffer);
  }

  final text = _collapseFootnoteWhitespace(bodyBuffer.toString());
  if (text.isEmpty) {
    return null;
  }
  return (label: label, text: text);
}

void _appendFootnoteText(dom.Node node, StringBuffer out) {
  if (node is dom.Text) {
    out.write(node.data);
    return;
  }
  if (node is! dom.Element) {
    return;
  }
  if (node.localName == 'span' && node.classes.contains('footnoteref')) {
    return;
  }
  for (final child in node.nodes) {
    _appendFootnoteText(child, out);
  }
}

String _collapseFootnoteWhitespace(String value) {
  return value.replaceAll(_whitespaceRunPattern, ' ').trim();
}

int? _verseNumberFromFootnoteLabel(String label) {
  final colonMatch = RegExp(r':\s*(\d+)').firstMatch(label);
  if (colonMatch != null) {
    return int.tryParse(colonMatch.group(1)!);
  }
  final trailingMatch = RegExp(r'(\d+)\s*$').firstMatch(label);
  if (trailingMatch != null) {
    return int.tryParse(trailingMatch.group(1)!);
  }
  return null;
}

int _compareFootnotes(Footnote a, Footnote b) {
  final verseCompare = a.verse.compareTo(b.verse);
  if (verseCompare != 0) {
    return verseCompare;
  }
  final offsetCompare = (a.offset ?? -1).compareTo(b.offset ?? -1);
  if (offsetCompare != 0) {
    return offsetCompare;
  }
  return a.noteNumber.compareTo(b.noteNumber);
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
  final String decoded;
  try {
    decoded = Uri.decodeFull(withoutFragment);
  } on ArgumentError catch (e) {
    throw EpubValidationException(
      'Invalid percent-encoding in EPUB href "$href": ${e.message}',
    );
  }
  if (baseDir.isEmpty || baseDir == '.') {
    return p.posix.normalize(decoded);
  }
  return p.posix.normalize(p.posix.join(baseDir, decoded));
}
