import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;

import 'chuvash_bible_epub_parser.dart';
import 'epub_import_models.dart';
import 'epub_parser.dart' show ParsedEpub;
import 'models/book.dart';
import 'models/verse.dart';
import 'verse_label.dart';

export 'verse_label.dart';

/// EPUB layouts of non-JW editions described in `docs/EPUB_SPEC.md`.
enum CustomEpubFormat {
  /// «Восточный перевод» (CARS, Biblica, 2013), see EPUB_SPEC section 7.
  vostochniy,

  /// «Современный русский перевод» (РБО, 2011), see EPUB_SPEC section 8.
  srp,

  /// Chuvash Bible (Synodal canon, 66 books), see EPUB_SPEC section
  /// "Chuvash Bible EPUB".
  chuvash,
}

/// Book headings of «Восточный перевод» mapped to `books.csv` ids.
const Map<String, int> vostochniyBookIds = <String, int>{
  'Начало': 1,
  'Исход': 2,
  'Левит': 3,
  'Числа': 4,
  'Второзаконие': 5,
  'Иешуа': 6,
  'Судьи': 7,
  'Руфь': 8,
  '1 Царств': 9,
  '2 Царств': 10,
  '3 Царств': 11,
  '4 Царств': 12,
  '1 Летопись': 13,
  '2 Летопись': 14,
  'Узайр': 15,
  'Неемия': 16,
  'Есфирь': 17,
  'Аюб': 18,
  'Забур': 19,
  'Мудрые изречения': 20,
  'Размышления': 21,
  'Песнь Сулеймана': 22,
  'Исаия': 23,
  'Иеремия': 24,
  'Плач': 25,
  'Езекиил': 26,
  'Даниял': 27,
  'Осия': 28,
  'Иоиль': 29,
  'Амос': 30,
  'Авдий': 31,
  'Юнус': 32,
  'Михей': 33,
  'Наум': 34,
  'Аввакум': 35,
  'Софония': 36,
  'Аггей': 37,
  'Закария': 38,
  'Малахия': 39,
  'Матай': 40,
  'Марк': 41,
  'Лука': 42,
  'Иохан': 43,
  'Деяния': 44,
  'Римлянам': 45,
  '1 Коринфянам': 46,
  '2 Коринфянам': 47,
  'Галатам': 48,
  'Эфесянам': 49,
  'Филиппийцам': 50,
  'Колоссянам': 51,
  '1 Фессалоникийцам': 52,
  '2 Фессалоникийцам': 53,
  '1 Тиметею': 54,
  '2 Тиметею': 55,
  'Титу': 56,
  'Филимону': 57,
  'Евреям': 58,
  'Якуб': 59,
  '1 Петира': 60,
  '2 Петира': 61,
  '1 Иохана': 62,
  '2 Иохана': 63,
  '3 Иохана': 64,
  'Иуда': 65,
  'Откровение': 66,
};

/// Book headings of «Современный русский перевод» mapped to `books.csv` ids.
const Map<String, int> srpBookIds = <String, int>{
  'Бытие': 1,
  'Исход': 2,
  'Левит': 3,
  'Числа': 4,
  'Второзаконие': 5,
  'Книга Иисуса Навина': 6,
  'Книга Судей Израилевых': 7,
  'Книга Руфи': 8,
  '1-я книга Царств': 9,
  '2-я книга Царств': 10,
  '3-я книга Царств': 11,
  '4-я книга Царств': 12,
  '1-я книга Паралипоменон, или летопись': 13,
  '2-я книга Паралипоменон, или летопись': 14,
  'Книга Ездры': 15,
  'Книга Неемии': 16,
  'Книга Эсфири': 17,
  'Книга Иова': 18,
  'Псалмы': 19,
  'Книга Притчей Соломоновых': 20,
  'Книга Экклезиаста, или проповедника': 21,
  'Песнь Песней': 22,
  'Книга Исайи': 23,
  'Книга Иеремии': 24,
  'Книга плача Иеремии': 25,
  'Книга Иезекииля': 26,
  'Книга Даниила': 27,
  'Книга Осии': 28,
  'Книга Иоиля': 29,
  'Книга Амоса': 30,
  'Книга Авдия': 31,
  'Книга Ионы': 32,
  'Книга Михея': 33,
  'Книга Наума': 34,
  'Книга Аввакума': 35,
  'Книга Софонии': 36,
  'Книга Аггея': 37,
  'Книга Захарии': 38,
  'Книга Малахии': 39,
  'Матфей рассказывает об Иисусе': 40,
  'Марк рассказывает об Иисусе': 41,
  'Лука рассказывает об Иисусе': 42,
  'Иоанн рассказывает об Иисусе': 43,
  'Деяния апостолов': 44,
  'Христианам в Риме': 45,
  '1-е христианам в Коринфе': 46,
  '2-е христианам в Коринфе': 47,
  'Христианам в Галатии': 48,
  'Христианам в Эфесе': 49,
  'Христианам в Филиппах': 50,
  'Христианам в Колоссах': 51,
  '1-е христианам в Фессалонике': 52,
  '2-е христианам в Фессалонике': 53,
  '1-е Тимофею': 54,
  '2-е Тимофею': 55,
  'Титу': 56,
  'Филимону': 57,
  'Евреям': 58,
  'Иакова': 59,
  '1-е Петра': 60,
  '2-е Петра': 61,
  '1-е Иоанна': 62,
  '2-е Иоанна': 63,
  '3-е Иоанна': 64,
  'Иуды': 65,
  'Откровение': 66,
};

final RegExp _containerRootfile = RegExp(r'full-path="([^"]+)"');
final RegExp _manifestItem = RegExp(r'<item\b[^>]*>');
final RegExp _itemId = RegExp(r'\bid="([^"]+)"');
final RegExp _itemHref = RegExp(r'\bhref="([^"]+)"');
final RegExp _spineRef = RegExp(r'<itemref\b[^>]*\bidref="([^"]+)"');
final RegExp _selfClosing = RegExp(r'<([A-Za-z][\w-]*)(\s[^<>]*?)?/>');
final RegExp _whitespace = RegExp(r'\s+');
final RegExp _vostChapterHeading = RegExp(r'^(?:Глава|Песнь|Иохан) (\d+)\b');
final RegExp _srpChapterHeading = RegExp(r'^Глава (\d+)$');
final RegExp _digitsOnly = RegExp(r'^\d+$');
final RegExp _leadingNumber = RegExp(r'^\s*(\d+)\s*');
const Set<String> _voidTags = {'br', 'hr', 'img', 'meta', 'link', 'input'};

sealed class _Token {
  const _Token();
}

class _BookToken extends _Token {
  const _BookToken(this.bookId);
  final int bookId;
}

class _ChapterToken extends _Token {
  const _ChapterToken(this.chapter);
  final int chapter;
}

/// Ends collection until the next chapter heading (intros, footnotes).
class _SkipToken extends _Token {
  const _SkipToken();
}

class _ParaToken extends _Token {
  const _ParaToken();
}

class _VerseToken extends _Token {
  const _VerseToken(this.label);
  final VerseLabel label;
}

class _TextToken extends _Token {
  _TextToken(this.text);
  String text;
}

/// Parses a [CustomEpubFormat] EPUB and validates it against [expectedBooks].
ParsedEpub parseCustomBibleEpubBytes(
  Uint8List epubBytes, {
  required CustomEpubFormat format,
  required List<Book> expectedBooks,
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
  final files = <String, ArchiveFile>{
    for (final f in archive.files)
      if (f.isFile) p.posix.normalize(f.name): f,
  };
  final readSizes = <String, int>{};
  var totalReadBytes = 0;
  String readUtf8(String path) {
    final normalized = p.posix.normalize(path);
    final file = files[normalized];
    if (file == null) {
      throw EpubValidationException('Missing required EPUB entry: $path');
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
    return utf8.decode(bytes, allowMalformed: true);
  }

  final rootMatch = _containerRootfile.firstMatch(
    readUtf8('META-INF/container.xml'),
  );
  if (rootMatch == null) {
    throw const EpubValidationException('container.xml has no rootfile.');
  }
  final opfPath = rootMatch.group(1)!;
  final opf = readUtf8(opfPath);
  final baseDir = p.posix.dirname(opfPath);
  final hrefs = <String, String>{};
  for (final m in _manifestItem.allMatches(opf)) {
    final id = _itemId.firstMatch(m.group(0)!)?.group(1);
    final href = _itemHref.firstMatch(m.group(0)!)?.group(1);
    if (id != null && href != null) hrefs[id] = href;
  }
  final spine = [
    for (final m in _spineRef.allMatches(opf))
      if (hrefs[m.group(1)] != null)
        p.posix.join(
          baseDir == '.' ? '' : baseDir,
          Uri.decodeComponent(hrefs[m.group(1)]!),
        ),
  ];
  if (spine.isEmpty) {
    throw const EpubValidationException('OPF spine is empty.');
  }

  if (format == CustomEpubFormat.chuvash) {
    final documentsByCode = <String, String>{};
    for (final path in spine) {
      final code = p.posix.basenameWithoutExtension(path);
      if (!chuvashBookCodeToId.containsKey(code)) continue;
      onProgress?.call(
        EpubImportProgress(
          stage: EpubImportStage.parsingChapters,
          current: documentsByCode.length,
          total: chuvashBookCodeToId.length,
          message: 'Parsing ${p.posix.basename(path)}...',
        ),
      );
      documentsByCode[code] = readUtf8(path);
    }
    return parseChuvashBibleXhtmlDocuments(
      documentsByCode,
      expectedBooks: expectedBooks,
    );
  }

  final tokens = <_Token>[];
  for (var i = 0; i < spine.length; i++) {
    onProgress?.call(
      EpubImportProgress(
        stage: EpubImportStage.parsingChapters,
        current: i,
        total: spine.length,
        message: 'Parsing ${p.posix.basename(spine[i])}...',
      ),
    );
    _tokenize(readUtf8(spine[i]), format, tokens);
  }
  return _buildParsedEpub(
    format == CustomEpubFormat.srp ? _inferSrpChapters(tokens) : tokens,
    expectedBooks,
  );
}

/// Exposed for tests: parses one XHTML document of [format] into verses.
ParsedEpub parseCustomXhtmlDocuments(
  List<String> xhtmlDocuments, {
  required CustomEpubFormat format,
  required List<Book> expectedBooks,
}) {
  if (format == CustomEpubFormat.chuvash) {
    throw ArgumentError.value(
      format,
      'format',
      'Use parseChuvashBibleXhtmlDocuments for the Chuvash EPUB format.',
    );
  }
  final tokens = <_Token>[];
  for (final doc in xhtmlDocuments) {
    _tokenize(doc, format, tokens);
  }
  return _buildParsedEpub(
    format == CustomEpubFormat.srp ? _inferSrpChapters(tokens) : tokens,
    expectedBooks,
  );
}

String _expandSelfClosing(String xhtml) =>
    xhtml.replaceAllMapped(_selfClosing, (m) {
      final tag = m.group(1)!;
      final attrs = m.group(2) ?? '';
      if (_voidTags.contains(tag.toLowerCase())) return m.group(0)!;
      return '<$tag$attrs></$tag>';
    });

String _cleanText(dom.Element element) {
  final buffer = StringBuffer();
  void walk(dom.Node node) {
    if (node is dom.Text) {
      buffer.write(node.text);
    } else if (node is dom.Element) {
      if (node.localName == 'sup') return;
      if (node.localName == 'br') buffer.write(' ');
      node.nodes.forEach(walk);
    }
  }

  element.nodes.forEach(walk);
  return buffer.toString().replaceAll(_whitespace, ' ').trim();
}

/// Appends the tokens of one XHTML document to [sink].
void _tokenize(String xhtml, CustomEpubFormat format, List<_Token> sink) {
  final document = html_parser.parse(_expandSelfClosing(xhtml));
  final body = document.body;
  if (body == null) return;

  void walk(dom.Node node) {
    if (node is dom.Text) {
      if (node.text.isNotEmpty) sink.add(_TextToken(node.text));
      return;
    }
    if (node is! dom.Element) return;
    final tag = node.localName ?? '';
    final classes = node.classes;
    switch (format) {
      case CustomEpubFormat.chuvash:
        return;
      case CustomEpubFormat.vostochniy:
        if (tag == 'h1') return;
        if (tag == 'h2') {
          final id = vostochniyBookIds[_cleanText(node)];
          if (id != null) sink.add(_BookToken(id));
          sink.add(const _SkipToken());
          return;
        }
        if (tag == 'h3') {
          final m = _vostChapterHeading.firstMatch(_cleanText(node));
          sink.add(
            m == null
                ? const _SkipToken()
                : _ChapterToken(int.parse(m.group(1)!)),
          );
          return;
        }
        if (tag == 'h4' || tag == 'h5' || tag == 'h6') {
          if (_cleanText(node) == 'Примечания') sink.add(const _SkipToken());
          return;
        }
        if (tag == 'ul' || tag == 'ol') return;
      case CustomEpubFormat.srp:
        if (tag == 'div' && classes.any((c) => c.startsWith('title'))) {
          final text = _cleanText(node);
          final chapter = _srpChapterHeading.firstMatch(text);
          if (chapter != null) {
            sink.add(_ChapterToken(int.parse(chapter.group(1)!)));
          } else {
            final id = srpBookIds[text];
            if (id != null) sink.add(_BookToken(id));
          }
          return;
        }
        if (tag == 'p' && classes.contains('p1')) {
          final children = node.children;
          final onlyStrong =
              children.length == 1 &&
              children.first.localName == 'strong' &&
              node.text.trim() == children.first.text.trim() &&
              _digitsOnly.hasMatch(children.first.text.trim());
          if (onlyStrong) {
            sink.add(_ChapterToken(int.parse(children.first.text.trim())));
            return;
          }
        }
    }
    if (tag == 'sup') {
      final label = VerseLabel.tryParse(node.text);
      if (label != null) sink.add(_VerseToken(label));
      return;
    }
    final isBlock = const {
      'p',
      'div',
      'li',
      'br',
      'blockquote',
      'tr',
      'table',
    }.contains(tag);
    if (isBlock) sink.add(const _ParaToken());
    node.nodes.forEach(walk);
    if (isBlock) sink.add(const _ParaToken());
  }

  body.nodes.forEach(walk);
}

/// SRP: chapters lacking a heading restart verse numbering at «2»; the
/// paragraph holding that restart begins the next chapter (EPUB_SPEC 8.4).
List<_Token> _inferSrpChapters(List<_Token> tokens) {
  final result = <_Token>[];
  var chapter = 0;
  var maxVerse = 0;
  var lastParaIndex = -1;
  for (final token in tokens) {
    switch (token) {
      case _BookToken():
        chapter = 0;
        maxVerse = 0;
      case _ParaToken():
        lastParaIndex = result.length;
      case _VerseToken(:final label):
        if (label.start == 2 && maxVerse >= 2 && lastParaIndex >= 0) {
          final next = chapter + 1;
          result.insert(lastParaIndex, _ChapterToken(next));
          for (var i = lastParaIndex + 1; i < result.length; i++) {
            final t = result[i];
            if (t is _TextToken && t.text.trim().isNotEmpty) {
              final m = _leadingNumber.firstMatch(t.text);
              if (m != null && int.parse(m.group(1)!) == next) {
                t.text = t.text.substring(m.end);
              }
              break;
            }
          }
          chapter = next;
          maxVerse = 1;
        }
        if (label.end > maxVerse) maxVerse = label.end;
      case _ChapterToken():
      case _TextToken():
      case _SkipToken():
    }
    if (token is _ChapterToken) {
      chapter = token.chapter;
      maxVerse = 0;
    }
    result.add(token);
  }
  return result;
}

ParsedEpub _buildParsedEpub(List<_Token> tokens, List<Book> expectedBooks) {
  // bookId -> chapter -> verse -> lines
  final data = <int, Map<int, Map<int, List<StringBuffer>>>>{};
  final merged = <int, Map<int, Set<int>>>{};
  int? book;
  int? chapter;
  int? verse;
  var collecting = false;
  // True right after a book heading: an unheaded one-chapter book may start.
  var awaitingChapter = false;
  var newLine = true;

  bool ensureChapter() {
    if (book == null) return false;
    if (chapter == null) {
      if (!awaitingChapter) return false;
      // One-chapter books without a chapter heading (EPUB_SPEC 8.4).
      chapter = 1;
      collecting = true;
      awaitingChapter = false;
      data[book]!.putIfAbsent(1, () => {});
    }
    return collecting;
  }

  for (final token in tokens) {
    switch (token) {
      case _BookToken(:final bookId):
        book = bookId;
        chapter = null;
        verse = null;
        collecting = false;
        awaitingChapter = true;
        data.putIfAbsent(bookId, () => {});
      case _ChapterToken(chapter: final n):
        if (book == null) continue;
        chapter = n;
        verse = null;
        collecting = true;
        awaitingChapter = false;
        newLine = true;
        data[book]!.putIfAbsent(n, () => {});
      case _SkipToken():
        collecting = false;
        awaitingChapter = false;
      case _ParaToken():
        newLine = true;
      case _VerseToken(:final label):
        if (!ensureChapter()) continue;
        verse = label.start;
        for (var v = label.start + 1; v <= label.end; v++) {
          merged
              .putIfAbsent(book!, () => {})
              .putIfAbsent(chapter!, () => <int>{})
              .add(v);
        }
        if (data[book]![chapter]![verse]?.isNotEmpty ?? false) newLine = true;
      case _TextToken(:final text):
        if (text.trim().isEmpty || !ensureChapter()) continue;
        final lines = data[book]![chapter]!.putIfAbsent(
          verse ??= 1,
          () => <StringBuffer>[],
        );
        if (newLine || lines.isEmpty) {
          lines.add(StringBuffer());
          newLine = false;
        }
        lines.last.write(text);
    }
  }

  final missing = <MissingVerseEntry>[];
  final verses = <Verse>[];
  var chaptersCount = 0;
  final problems = <String>[];
  if (data.length != 66) {
    problems.add('Expected 66 books, found ${data.length}.');
  }
  for (final ref in expectedBooks) {
    final chapters = data[ref.id];
    if (chapters == null) {
      problems.add('Book ${ref.id} (${ref.name}) not found.');
      continue;
    }
    final present = chapters.values.where((v) => v.isNotEmpty).length;
    if (present != ref.chapters || chapters.length != ref.chapters) {
      problems.add(
        'Book ${ref.id} (${ref.name}): expected ${ref.chapters} chapters, '
        'found $present.',
      );
    }
    final chapterNumbers = chapters.keys.toList()..sort();
    for (final c in chapterNumbers) {
      final versesMap = chapters[c]!;
      if (versesMap.isEmpty) continue;
      chaptersCount++;
      final present = <int>{};
      for (final v in versesMap.keys.toList()..sort()) {
        final text = versesMap[v]!
            .map((b) => b.toString().replaceAll(_whitespace, ' ').trim())
            .where((l) => l.isNotEmpty)
            .join('\n');
        if (text.isEmpty) continue;
        present.add(v);
        verses.add(Verse(bookId: ref.id, chapter: c, verse: v, text: text));
      }
      var last = present.isEmpty ? 0 : present.reduce((a, b) => a > b ? a : b);
      for (final v in merged[ref.id]?[c] ?? const <int>{}) {
        if (v > last) last = v;
      }
      // Gaps and merged-range members are reported, never invented.
      for (var v = 1; v <= last; v++) {
        if (!present.contains(v)) {
          missing.add(MissingVerseEntry(bookId: ref.id, chapter: c, verse: v));
        }
      }
    }
  }
  if (problems.isNotEmpty) {
    throw EpubValidationException(problems.join('\n'));
  }
  return ParsedEpub(
    books: List<Book>.unmodifiable(expectedBooks),
    verses: List<Verse>.unmodifiable(verses),
    chaptersCount: chaptersCount,
    missingVerses: List<MissingVerseEntry>.unmodifiable(missing),
  );
}
