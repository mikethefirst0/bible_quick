import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

const String _defaultEpubPath =
    r'C:\Users\MikePC\.gemini\antigravity\brain\6e02756d-f67a-442e-a844-3f34217d47fe\scratch\russyn.epub';
const String _defaultOutputPath = 'assets/synodal.tsv.gz';
const String _booksCsvPath = 'assets/books.csv';

const List<String> _usfmBookOrder = <String>[
  'GEN',
  'EXO',
  'LEV',
  'NUM',
  'DEU',
  'JOS',
  'JDG',
  'RUT',
  '1SA',
  '2SA',
  '1KI',
  '2KI',
  '1CH',
  '2CH',
  'EZR',
  'NEH',
  'EST',
  'JOB',
  'PSA',
  'PRO',
  'ECC',
  'SNG',
  'ISA',
  'JER',
  'LAM',
  'EZK',
  'DAN',
  'HOS',
  'JOL',
  'AMO',
  'OBA',
  'JON',
  'MIC',
  'NAM',
  'HAB',
  'ZEP',
  'HAG',
  'ZEC',
  'MAL',
  'MAT',
  'MRK',
  'LUK',
  'JHN',
  'ACT',
  'ROM',
  '1CO',
  '2CO',
  'GAL',
  'EPH',
  'PHP',
  'COL',
  '1TH',
  '2TH',
  '1TI',
  '2TI',
  'TIT',
  'PHM',
  'HEB',
  'JAS',
  '1PE',
  '2PE',
  '1JN',
  '2JN',
  '3JN',
  'JUD',
  'REV',
];

final RegExp _verseIdPattern = RegExp(r'^[A-Z0-9]{2}(\d+)_(\d+)$');
final RegExp _whitespacePattern = RegExp(r'\s+');

void main(List<String> args) {
  final epubPath = args.isNotEmpty ? args[0] : _defaultEpubPath;
  final outPath = args.length > 1 ? args[1] : _defaultOutputPath;

  final epubFile = File(epubPath);
  if (!epubFile.existsSync()) {
    stderr.writeln('Input EPUB not found at: $epubPath');
    exitCode = 1;
    return;
  }

  final expectedChapters = _readExpectedChapters(_booksCsvPath);
  if (expectedChapters.length != 66 || _usfmBookOrder.length != 66) {
    stderr.writeln('Expected 66 canonical books.');
    exitCode = 1;
    return;
  }

  final archive = ZipDecoder().decodeBytes(epubFile.readAsBytesSync());
  final entriesByName = <String, ArchiveFile>{
    for (final file in archive.files)
      if (file.isFile) file.name: file,
  };

  final tsvBuffer = StringBuffer();
  var totalChapters = 0;
  var totalVerses = 0;

  for (var i = 0; i < _usfmBookOrder.length; i++) {
    final bookId = i + 1;
    final usfm = _usfmBookOrder[i];
    final entry = entriesByName['OEBPS/$usfm.xhtml'];
    if (entry == null) {
      stderr.writeln('Missing OEBPS/$usfm.xhtml for book $bookId');
      exitCode = 1;
      return;
    }

    final xhtml = utf8.decode(entry.content as List<int>);
    final parsed = _parseSynodalBookXhtml(bookId, usfm, xhtml);

    final chaptersSeen = <int>{};
    final lastVerseByChapter = <int, int>{};
    for (final row in parsed) {
      chaptersSeen.add(row.chapter);
      final prevVerse = lastVerseByChapter[row.chapter] ?? 0;
      if (row.verse <= prevVerse) {
        stderr.writeln(
          'Non-increasing verse ${row.verse} after $prevVerse in $usfm ch ${row.chapter}',
        );
        exitCode = 1;
        return;
      }
      lastVerseByChapter[row.chapter] = row.verse;
      tsvBuffer
        ..write(row.bookId)
        ..write('\t')
        ..write(row.chapter)
        ..write('\t')
        ..write(row.verse)
        ..write('\t')
        ..write(row.text)
        ..write('\n');
    }

    final expectedChCount = expectedChapters[bookId]!;
    if (chaptersSeen.length != expectedChCount) {
      stderr.writeln(
        'Chapter count mismatch for $usfm ($bookId): expected $expectedChCount, got ${chaptersSeen.length}',
      );
      exitCode = 1;
      return;
    }

    totalChapters += chaptersSeen.length;
    totalVerses += parsed.length;
  }

  final rawUtf8 = utf8.encode(tsvBuffer.toString());
  final gzipped = GZipEncoder().encode(rawUtf8);

  final outFile = File(outPath);
  outFile.parent.createSync(recursive: true);
  outFile.writeAsBytesSync(gzipped);

  stdout.writeln(
    'Synodal asset built: $outPath | books=66 | chapters=$totalChapters | '
    'verses=$totalVerses | raw=${rawUtf8.length} bytes | gzip=${gzipped.length} bytes',
  );
}

Map<int, int> _readExpectedChapters(String csvPath) {
  final lines = File(csvPath).readAsLinesSync();
  final result = <int, int>{};
  for (var i = 1; i < lines.length; i++) {
    final trimmed = lines[i].trim();
    if (trimmed.isEmpty) continue;
    final parts = trimmed.split(',');
    final id = int.parse(parts[0]);
    final chapters = int.parse(parts[3]);
    result[id] = chapters;
  }
  return result;
}

List<({int bookId, int chapter, int verse, String text})> _parseSynodalBookXhtml(
  int bookId,
  String usfm,
  String xhtml,
) {
  final doc = html_parser.parse(xhtml);
  final mains = doc.querySelectorAll('div.main');
  if (mains.isEmpty) {
    throw FormatException('No div.main found in $usfm.xhtml');
  }

  final verses = <({int bookId, int chapter, int verse, String text})>[];
  int? currentChapter;
  int? currentVerse;
  final textFragments = <String>[];

  void flushVerse() {
    final ch = currentChapter;
    final v = currentVerse;
    if (ch == null || v == null) {
      textFragments.clear();
      return;
    }
    final joined = textFragments
        .join(' ')
        .replaceAll('\u00A0', ' ')
        .replaceAll(_whitespacePattern, ' ')
        .trim();
    textFragments.clear();
    if (joined.isEmpty) {
      throw FormatException('Empty verse at $usfm $ch:$v');
    }
    verses.add((bookId: bookId, chapter: ch, verse: v, text: joined));
    currentChapter = null;
    currentVerse = null;
  }

  void walk(dom.Node node) {
    if (node is dom.Text) {
      if (currentChapter != null && currentVerse != null) {
        final normalized = node.text
            .replaceAll('\u00A0', ' ')
            .replaceAll(_whitespacePattern, ' ')
            .trim();
        if (normalized.isNotEmpty) {
          textFragments.add(normalized);
        }
      }
      return;
    }

    if (node is! dom.Element) {
      return;
    }

    final tag = node.localName;
    final classes = node.classes;

    if (tag == 'ul' && classes.contains('tnav')) {
      return;
    }
    if (tag == 'div' &&
        (classes.contains('mt') ||
            classes.contains('footnote') ||
            classes.contains('d'))) {
      return;
    }
    if (tag == 'div' && classes.contains('psalmlabel')) {
      flushVerse();
      return;
    }
    if (tag == 'span' && classes.contains('verse')) {
      final id = node.attributes['id'] ?? '';
      final match = _verseIdPattern.firstMatch(id);
      if (match != null) {
        flushVerse();
        currentChapter = int.parse(match.group(1)!);
        currentVerse = int.parse(match.group(2)!);
      }
      return;
    }

    for (final child in node.nodes) {
      walk(child);
    }
  }

  for (final mainDiv in mains) {
    walk(mainDiv);
  }
  flushVerse();
  return verses;
}
