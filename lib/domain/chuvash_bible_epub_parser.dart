import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import 'epub_import_models.dart';
import 'epub_parser.dart' show ParsedEpub;
import 'models/book.dart';
import 'models/footnote.dart';
import 'models/heading.dart';
import 'models/verse.dart';
import 'verse_label.dart';

/// USFM book codes used as file names in the Chuvash Bible EPUB, mapped to
/// `books.csv` ids.
const Map<String, int> chuvashBookCodeToId = <String, int>{
  'GEN': 1,
  'EXO': 2,
  'LEV': 3,
  'NUM': 4,
  'DEU': 5,
  'JOS': 6,
  'JDG': 7,
  'RUT': 8,
  '1SA': 9,
  '2SA': 10,
  '1KI': 11,
  '2KI': 12,
  '1CH': 13,
  '2CH': 14,
  'EZR': 15,
  'NEH': 16,
  'EST': 17,
  'JOB': 18,
  'PSA': 19,
  'PRO': 20,
  'ECC': 21,
  'SNG': 22,
  'ISA': 23,
  'JER': 24,
  'LAM': 25,
  'EZK': 26,
  'DAN': 27,
  'HOS': 28,
  'JOL': 29,
  'AMO': 30,
  'OBA': 31,
  'JON': 32,
  'MIC': 33,
  'NAM': 34,
  'HAB': 35,
  'ZEP': 36,
  'HAG': 37,
  'ZEC': 38,
  'MAL': 39,
  'MAT': 40,
  'MRK': 41,
  'LUK': 42,
  'JHN': 43,
  'ACT': 44,
  'ROM': 45,
  '1CO': 46,
  '2CO': 47,
  'GAL': 48,
  'EPH': 49,
  'PHP': 50,
  'COL': 51,
  '1TH': 52,
  '2TH': 53,
  '1TI': 54,
  '2TI': 55,
  'TIT': 56,
  'PHM': 57,
  'HEB': 58,
  'JAS': 59,
  '1PE': 60,
  '2PE': 61,
  '1JN': 62,
  '2JN': 63,
  '3JN': 64,
  'JUD': 65,
  'REV': 66,
};

/// Deuterocanonical/apocryphal book files present in the Chuvash EPUB but
/// excluded from the 66-book Synodal canon.
const Set<String> chuvashDeuterocanonicalCodes = <String>{
  '1ES',
  '2ES',
  'TOB',
  'JDT',
  'WIS',
  'SIR',
  'BAR',
  'LJE',
  '1MA',
  '2MA',
  '3MA',
};

final RegExp _whitespace = RegExp(r'[\s\u00A0\u202F]+');
final RegExp _chapterIdPattern = RegExp(r'^chapter_(\d+)_0$');
final RegExp _noteIdPattern = RegExp(r'^notelink_(\d+)$');
final RegExp _noteHrefPattern = RegExp(r'^#notetarget_(\d+)$');
final RegExp _noteTargetPattern = RegExp(r'^notetarget_(\d+)$');
final RegExp _estAdditionStart = RegExp(r'\[\s*Мардохей');

const int _footnoteSentinelRune = 0xFFFC;

class _NoteDefinition {
  const _NoteDefinition(this.label, this.text);

  final String label;
  final String text;
}

class _RawLine {
  final StringBuffer buffer = StringBuffer();
  final List<int> noteNumbers = <int>[];
}

class _VerseBuffer {
  final List<_RawLine> lines = <_RawLine>[];
}

class _PendingMarker {
  const _PendingMarker(this.noteNumber, this.offset);

  final int noteNumber;
  final int offset;
}

class _BuiltVerse {
  const _BuiltVerse(this.text, this.markers);

  final String text;
  final List<_PendingMarker> markers;
}

String _normalizeText(String value) =>
    value.replaceAll(_whitespace, ' ').trim();

bool _isSkippedChapter(int bookId, int chapter) =>
    (bookId == 27 && (chapter == 13 || chapter == 14)) ||
    (bookId == 19 && chapter == 151);

/// `DAN 3:24-90` (Song of the Three) is a Greek addition in the Synodal
/// canon; canonical text keeps verse numbers 1-23 and 91-100 as present in
/// the file (no renumbering).
bool _isDroppedDanVerse(int bookId, int chapter, int verse) =>
    bookId == 27 && chapter == 3 && verse >= 24 && verse <= 90;

/// Parses the canonical XHTML files of the Chuvash Bible EPUB (keyed by USFM
/// book code, e.g. `GEN` -> `OEBPS/Text/GEN.xhtml` contents).
ParsedEpub parseChuvashBibleXhtmlDocuments(
  Map<String, String> documentsByCode, {
  required List<Book> expectedBooks,
}) {
  if (expectedBooks.length != 66) {
    throw EpubValidationException(
      'Expected 66 reference books from books.csv, got '
      '${expectedBooks.length}.',
    );
  }

  final codeById = <int, String>{
    for (final entry in chuvashBookCodeToId.entries) entry.value: entry.key,
  };
  final data = <int, Map<int, Map<int, _VerseBuffer>>>{};
  final merged = <int, Map<int, Set<int>>>{};
  final notesByBook = <int, Map<int, _NoteDefinition>>{};
  final headings = <Heading>[];
  final problems = <String>[];
  final foundBookIds = <int>{};

  for (final ref in expectedBooks) {
    final code = codeById[ref.id];
    final xhtml = code == null ? null : documentsByCode[code];
    if (xhtml == null) {
      problems.add('Book ${ref.id} (${ref.name}) not found.');
      continue;
    }
    foundBookIds.add(ref.id);
    data.putIfAbsent(ref.id, () => <int, Map<int, _VerseBuffer>>{});

    final document = html_parser.parse(xhtml);
    final body = document.body;
    if (body == null) {
      problems.add('Book ${ref.id} (${ref.name}) has no body.');
      continue;
    }

    final notes = <int, _NoteDefinition>{};
    for (final paragraph in body.querySelectorAll('p')) {
      if (!paragraph.classes.contains('note_body')) continue;
      final id = paragraph.attributes['id'] ?? '';
      final match = _noteTargetPattern.firstMatch(id.trim());
      if (match == null) continue;
      final fr = paragraph.querySelector('span.fr');
      final ft = paragraph.querySelector('span.ft');
      if (fr == null || ft == null) continue;
      notes[int.parse(match.group(1)!)] = _NoteDefinition(
        _normalizeText(fr.text),
        _normalizeText(ft.text),
      );
    }
    notesByBook[ref.id] = notes;

    for (final chapterElement in body.querySelectorAll('div.chapter')) {
      final headingAnchor = chapterElement.querySelector('h1.label a');
      final anchorId = headingAnchor?.attributes['id']?.trim() ?? '';
      final chapterMatch = _chapterIdPattern.firstMatch(anchorId);
      if (chapterMatch == null) {
        problems.add(
          'Book ${ref.id} (${ref.name}) has a chapter without a '
          'chapter_N_0 heading.',
        );
        continue;
      }
      final chapter = int.parse(chapterMatch.group(1)!);
      if (_isSkippedChapter(ref.id, chapter)) continue;

      var paragraphUnnumbered = StringBuffer();
      int? currentVerse;
      _RawLine? activeLine;
      var skipEstAddition = false;
      var headingOrder = 0;

      void flushUnnumbered() {
        if (paragraphUnnumbered.isEmpty) return;
        final raw = paragraphUnnumbered.toString();
        paragraphUnnumbered = StringBuffer();
        if (ref.id != 19) return;
        final text = _normalizeText(raw);
        if (text.isEmpty) return;
        headings.add(
          Heading(
            bookId: ref.id,
            chapter: chapter,
            afterVerse: 0,
            order: headingOrder++,
            kind: HeadingKind.superscription,
            text: text,
          ),
        );
      }

      _RawLine? lineForActiveVerse() {
        final verse = currentVerse;
        if (verse == null) return null;
        if (_isDroppedDanVerse(ref.id, chapter, verse)) return null;
        final chapterData = data[ref.id]!.putIfAbsent(
          chapter,
          () => <int, _VerseBuffer>{},
        );
        final verseBuffer = chapterData.putIfAbsent(
          verse,
          () => _VerseBuffer(),
        );
        if (activeLine == null) {
          activeLine = _RawLine();
          verseBuffer.lines.add(activeLine!);
        }
        return activeLine;
      }

      void appendText(String raw) {
        if (raw.isEmpty || skipEstAddition) return;
        var text = raw;
        // EST 10:3 carries the unnumbered Greek addition in `[...]` at the
        // end of the same paragraph; drop it (EPUB_SPEC decision 1).
        if (ref.id == 17 && chapter == 10 && currentVerse == 3) {
          final match = _estAdditionStart.firstMatch(text);
          if (match != null) {
            skipEstAddition = true;
            text = text.substring(0, match.start);
            if (text.isEmpty) return;
          }
        }
        if (currentVerse == null) {
          if (ref.id == 19) paragraphUnnumbered.write(text);
          return;
        }
        final line = lineForActiveVerse();
        if (line != null) line.buffer.write(text);
      }

      void appendAnchor(dom.Element anchor) {
        if (skipEstAddition || currentVerse == null) return;
        final id = anchor.attributes['id'] ?? '';
        final href = anchor.attributes['href'] ?? '';
        final idMatch = _noteIdPattern.firstMatch(id.trim());
        final hrefMatch = _noteHrefPattern.firstMatch(href.trim());
        final noteNumber = idMatch != null
            ? int.parse(idMatch.group(1)!)
            : hrefMatch != null
            ? int.parse(hrefMatch.group(1)!)
            : null;
        if (noteNumber == null) return;
        final line = lineForActiveVerse();
        if (line == null) return;
        line.buffer.writeCharCode(_footnoteSentinelRune);
        line.noteNumbers.add(noteNumber);
      }

      void walkParagraph(dom.Node node) {
        if (node is dom.Text) {
          appendText(node.text);
          return;
        }
        if (node is! dom.Element) return;
        final tag = node.localName ?? '';
        final classes = node.classes;
        if (tag == 'span' && classes.contains('verse')) {
          final label = VerseLabel.tryParse(_normalizeText(node.text));
          if (label == null) return;
          flushUnnumbered();
          activeLine = null;
          currentVerse = label.start;
          if (!_isDroppedDanVerse(ref.id, chapter, label.start) &&
              label.end > label.start) {
            final chapterMerged = merged
                .putIfAbsent(ref.id, () => <int, Set<int>>{})
                .putIfAbsent(chapter, () => <int>{});
            for (var v = label.start + 1; v <= label.end; v++) {
              chapterMerged.add(v);
            }
          }
          return;
        }
        if (tag == 'a' && classes.contains('note_link')) {
          appendAnchor(node);
          return;
        }
        if (tag == 'a') return;
        if (tag == 'br') {
          appendText(' ');
          return;
        }
        for (final child in node.nodes) {
          walkParagraph(child);
        }
      }

      for (final child in chapterElement.children) {
        final tag = child.localName ?? '';
        // The Prayer of Manasseh appendix follows canonical 2CH 36 in an
        // `h2.ms` heading plus unnumbered paragraph; stop before it.
        if (tag == 'h2') break;
        if (tag != 'p') continue;
        if (child.classes.contains('b')) continue;
        activeLine = null;
        for (final node in child.nodes) {
          walkParagraph(node);
        }
        flushUnnumbered();
        activeLine = null;
      }
    }
  }

  if (foundBookIds.length != 66) {
    problems.add('Expected 66 books, found ${foundBookIds.length}.');
  }

  final verses = <Verse>[];
  final missing = <MissingVerseEntry>[];
  final footnotes = <Footnote>[];
  var chaptersCount = 0;
  for (final ref in expectedBooks) {
    final bookData = data[ref.id];
    if (bookData == null) continue;
    var bookChapters = 0;
    final chapterNumbers = bookData.keys.toList()..sort();
    for (final chapter in chapterNumbers) {
      final chapterData = bookData[chapter]!;
      final present = <int>{};
      for (final verse in chapterData.keys.toList()..sort()) {
        final built = _buildVerse(chapterData[verse]!);
        if (built.text.isEmpty) continue;
        present.add(verse);
        verses.add(
          Verse(
            bookId: ref.id,
            chapter: chapter,
            verse: verse,
            text: built.text,
          ),
        );
        final bookNotes = notesByBook[ref.id] ?? const <int, _NoteDefinition>{};
        for (final marker in built.markers) {
          final definition = bookNotes[marker.noteNumber];
          if (definition == null) continue;
          footnotes.add(
            Footnote(
              bookId: ref.id,
              chapter: chapter,
              verse: verse,
              noteNumber: marker.noteNumber,
              label: definition.label,
              text: definition.text,
              offset: marker.offset,
            ),
          );
        }
      }
      if (present.isEmpty) continue;
      bookChapters++;
      chaptersCount++;
      var last = present.reduce((a, b) => a > b ? a : b);
      for (final v in merged[ref.id]?[chapter] ?? const <int>{}) {
        if (v > last) last = v;
      }
      for (var v = 1; v <= last; v++) {
        if (!present.contains(v)) {
          missing.add(
            MissingVerseEntry(bookId: ref.id, chapter: chapter, verse: v),
          );
        }
      }
    }
    if (bookChapters != ref.chapters) {
      problems.add(
        'Book ${ref.id} (${ref.name}): expected ${ref.chapters} chapters, '
        'found $bookChapters.',
      );
    }
  }

  if (problems.isNotEmpty) {
    throw EpubValidationException(problems.join('\n'));
  }

  footnotes.sort((a, b) {
    var result = a.bookId.compareTo(b.bookId);
    if (result != 0) return result;
    result = a.chapter.compareTo(b.chapter);
    if (result != 0) return result;
    result = a.verse.compareTo(b.verse);
    if (result != 0) return result;
    final ao = a.offset;
    final bo = b.offset;
    if (ao != null && bo != null) {
      result = ao.compareTo(bo);
    } else if (ao != null) {
      result = -1;
    } else if (bo != null) {
      result = 1;
    }
    if (result != 0) return result;
    return a.noteNumber.compareTo(b.noteNumber);
  });

  return ParsedEpub(
    books: List<Book>.unmodifiable(expectedBooks),
    verses: List<Verse>.unmodifiable(verses),
    chaptersCount: chaptersCount,
    missingVerses: List<MissingVerseEntry>.unmodifiable(missing),
    footnotes: List<Footnote>.unmodifiable(footnotes),
    headings: List<Heading>.unmodifiable(headings),
  );
}

_BuiltVerse _buildVerse(_VerseBuffer buffer) {
  final out = StringBuffer();
  final markers = <_PendingMarker>[];
  var hasText = false;
  for (final rawLine in buffer.lines) {
    final finalized = _finalizeRawLine(rawLine.buffer.toString());
    if (finalized.text.isEmpty) continue;
    if (hasText) out.write('\n');
    final lineStart = out.length;
    out.write(finalized.text);
    hasText = true;
    final count = finalized.offsets.length < rawLine.noteNumbers.length
        ? finalized.offsets.length
        : rawLine.noteNumbers.length;
    for (var i = 0; i < count; i++) {
      markers.add(
        _PendingMarker(
          rawLine.noteNumbers[i],
          lineStart + finalized.offsets[i],
        ),
      );
    }
  }
  return _BuiltVerse(out.toString(), markers);
}

({String text, List<int> offsets}) _finalizeRawLine(String raw) {
  final collapsed = raw.replaceAll(_whitespace, ' ').trim();
  final withoutMarkers = StringBuffer();
  final rawIndices = <int>[];
  for (final rune in collapsed.runes) {
    if (rune == _footnoteSentinelRune) {
      rawIndices.add(withoutMarkers.length);
    } else {
      withoutMarkers.writeCharCode(rune);
    }
  }
  final markedText = withoutMarkers.toString();
  final trimmed = markedText.trim();
  if (trimmed.isEmpty) {
    return (text: '', offsets: const <int>[]);
  }
  final leading = markedText.indexOf(trimmed);
  final offsets = <int>[
    for (final index in rawIndices)
      if (index - leading < 0)
        0
      else if (index - leading > trimmed.length)
        trimmed.length
      else
        index - leading,
  ];
  return (text: trimmed, offsets: offsets);
}
