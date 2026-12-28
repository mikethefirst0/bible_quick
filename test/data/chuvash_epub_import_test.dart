import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/data/epub_importer.dart';
import 'package:bib_go/domain/book_catalog_translation.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/chuvash_bible_epub_parser.dart';
import 'package:bib_go/domain/custom_bible_epub_parser.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/heading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

List<Book> _referenceBooks() =>
    parseBooksCsv(File('assets/books.csv').readAsStringSync());

String _verse(String label, String text) =>
    '<p class="p"><span class="verse"><span class="label">'
    '<a>$label</a></span></span>$text</p>';

String _chapter(int n, String inner) =>
    '<div class="chapter"><h1 class="label">'
    '<a id="chapter_${n}_0">Гл $n</a></h1>$inner</div>';

/// Minimal synthetic book in the Chuvash layout described in
/// `docs/EPUB_SPEC.md`: one verse per chapter plus targeted edge cases in
/// GEN 1 (footnote + merged range), PSA 1 (superscription) and DAN 3 (Greek
/// addition between verses 24 and 90).
String _bookXhtml(Book book) {
  final chapters = <String>[];
  for (var c = 1; c <= book.chapters; c++) {
    if (book.id == 1 && c == 1) {
      chapters.add(
        _chapter(
          c,
          '<p class="p"><span class="verse"><span class="label"><a>1</a>'
              '</span></span>Пултарни&nbsp;пĕрремĕш'
              '<a class="note_link f" id="notelink_1" '
              'href="#notetarget_1">#</a>.</p>'
              '${_verse('2-3', 'Иккĕмĕш тата виççĕмĕш.')}',
        ),
      );
    } else if (book.id == 19 && c == 1) {
      chapters.add(
        _chapter(
          c,
          '<p class="p">Давид псаломĕ.</p>${_verse('1', 'Псалом пĕрремĕш.')}',
        ),
      );
    } else if (book.id == 27 && c == 3) {
      chapters.add(
        _chapter(
          c,
          '${_verse('1', 'Дан виççĕмĕш пĕрремĕш.')}'
              '${_verse('24', 'Грекла вставка.')}'
              '${_verse('91', 'Дан виççĕмĕш тăхăрвун пĕрремĕш.')}',
        ),
      );
    } else {
      chapters.add(_chapter(c, _verse('1', 'С${book.id}-$c.')));
    }
  }
  final notes = book.id == 1
      ? '<p class="note_body f" id="notetarget_1">'
            '<a href="#notelink_1"><span class="fr">1:1</span> '
            '<span class="ft">Пĕрремĕш сноска.</span></a></p>'
      : '';
  return '<html><body><h1 class="book_title">Книга ${book.id}</h1>'
      '${chapters.join()}$notes</body></html>';
}

/// Packs the synthetic books into an EPUB container whose spine lists
/// `OEBPS/Text/<USFM_CODE>.xhtml` plus a non-book file that must be skipped.
Uint8List _buildChuvashEpub(List<Book> books) {
  final archive = Archive();
  final manifest = StringBuffer();
  final spine = StringBuffer();

  void addFile(String path, String content) {
    final file = ArchiveFile.string(path, content);
    if (path == 'mimetype') file.compression = CompressionType.none;
    archive.addFile(file);
  }

  addFile('mimetype', 'application/epub+zip');
  addFile(
    'META-INF/container.xml',
    '<?xml version="1.0" encoding="utf-8"?>'
        '<container version="1.0" '
        'xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
        '<rootfiles><rootfile full-path="OEBPS/content.opf" '
        'media-type="application/oebps-package+xml"/></rootfiles>'
        '</container>',
  );
  final codeById = <int, String>{
    for (final entry in chuvashBookCodeToId.entries) entry.value: entry.key,
  };
  var itemIndex = 0;
  for (final book in books) {
    final code = codeById[book.id]!;
    final href = 'Text/$code.xhtml';
    final id = 'item${itemIndex++}';
    manifest.write(
      '<item id="$id" href="$href" media-type="application/xhtml+xml"/>',
    );
    spine.write('<itemref idref="$id"/>');
    addFile('OEBPS/$href', _bookXhtml(book));
  }
  addFile(
    'OEBPS/Text/titlepage.xhtml',
    '<html><body><h1 class="book_title">Титул.</h1></body></html>',
  );
  addFile(
    'OEBPS/content.opf',
    '<?xml version="1.0" encoding="utf-8"?>'
        '<package xmlns="http://www.idpf.org/2007/opf" version="3.0">'
        '<manifest>$manifest</manifest><spine>$spine</spine></package>',
  );
  return ZipEncoder().encodeBytes(archive);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Database db;
  late BibleRepository repository;
  late EpubImporter importer;

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
    await repository.loadBooksFromAssets();
    importer = EpubImporter(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('customEpubFormatFor maps chuvash to the Chuvash layout', () {
    expect(
      customEpubFormatFor(BibleTranslation.chuvash),
      CustomEpubFormat.chuvash,
    );
  });

  test('chuvash translation localizes all 66 catalog books', () {
    final books = _referenceBooks();
    final localized = localizeBooksForTranslation(
      books,
      BibleTranslation.chuvash,
    );

    expect(localized, hasLength(66));
    final genesis = localized.firstWhere((b) => b.id == 1);
    expect(genesis.code, 'ПЛ');
    expect(genesis.name, 'Пултарни');
    expect(genesis.abbr, 'Пулт');
    expect(genesis.chapters, 50);
    var changed = 0;
    for (var i = 0; i < books.length; i++) {
      final expected = localizeBookForTranslation(
        books[i],
        BibleTranslation.nwtCv,
      );
      expect(localized[i], expected);
      expect(localized[i].id, books[i].id);
      expect(localized[i].chapters, books[i].chapters);
      if (localized[i] != books[i]) changed++;
    }
    // 52 of 66 Chuvash titles differ from the canonical Russian catalog; the
    // rest share the same spelling (e.g. «Иисус Навин», «Иов»).
    expect(changed, 52);
  });

  test('parseCustomXhtmlDocuments rejects the chuvash format', () {
    expect(
      () => parseCustomXhtmlDocuments(
        const <String>[],
        format: CustomEpubFormat.chuvash,
        expectedBooks: _referenceBooks(),
      ),
      throwsArgumentError,
    );
  });

  test('importBytes imports a Chuvash EPUB end to end into SQLite', () async {
    final books = _referenceBooks();
    final epub = _buildChuvashEpub(books);

    final report = await importer.importBytes(
      epub,
      translation: BibleTranslation.chuvash,
      expectedBooks: books,
    );

    expect(report.booksCount, 66);
    expect(report.chaptersCount, 1189);
    // 1189 chapters with one verse each, plus GEN 1:2 (merged 2-3) and
    // DAN 3:91 (verses 24-90 dropped).
    expect(report.versesCount, 1191);
    expect(report.footnotesCount, 1);
    expect(report.headingsCount, 1);
    expect(
      report.missingVerses,
      containsAll(<MissingVerseEntry>[
        const MissingVerseEntry(bookId: 1, chapter: 1, verse: 3),
        const MissingVerseEntry(bookId: 27, chapter: 3, verse: 24),
        const MissingVerseEntry(bookId: 27, chapter: 3, verse: 90),
      ]),
    );
    // GEN 1:3 plus DAN 3:2..90.
    expect(report.missingVerses, hasLength(90));

    final imported = await repository.getImportedTranslations();
    expect(imported, <BibleTranslation>{BibleTranslation.chuvash});

    // Other translations are untouched by the Chuvash import.
    expect(await repository.getChapter(1, 1), isEmpty);

    final gen1 = await repository.getChapter(
      1,
      1,
      translation: BibleTranslation.chuvash,
    );
    expect(gen1.map((v) => v.verse).toList(), <int>[1, 2]);
    expect(gen1[0].text, 'Пултарни пĕрремĕш.');
    expect(gen1[0].text, isNot(contains('#')));
    expect(gen1[1].text, 'Иккĕмĕш тата виççĕмĕш.');

    final genNotes = await repository.getChapterFootnotes(
      1,
      1,
      translation: BibleTranslation.chuvash,
    );
    expect(genNotes, hasLength(1));
    expect(genNotes.single.verse, 1);
    expect(genNotes.single.noteNumber, 1);
    expect(genNotes.single.label, '1:1');
    expect(genNotes.single.text, 'Пĕрремĕш сноска.');
    expect(genNotes.single.offset, 'Пултарни пĕрремĕш'.length);

    final psa1 = await repository.getChapter(
      19,
      1,
      translation: BibleTranslation.chuvash,
    );
    expect(psa1.map((v) => v.verse).toList(), <int>[1]);
    expect(psa1.single.text, 'Псалом пĕрремĕш.');
    final psaHeadings = await repository.getChapterHeadings(
      19,
      1,
      translation: BibleTranslation.chuvash,
    );
    expect(psaHeadings, hasLength(1));
    expect(psaHeadings.single.kind, HeadingKind.superscription);
    expect(psaHeadings.single.afterVerse, 0);
    expect(psaHeadings.single.order, 0);
    expect(psaHeadings.single.text, 'Давид псаломĕ.');

    final dan3 = await repository.getChapter(
      27,
      3,
      translation: BibleTranslation.chuvash,
    );
    expect(dan3.map((v) => v.verse).toList(), <int>[1, 91]);
    expect(dan3[1].text, 'Дан виççĕмĕш тăхăрвун пĕрремĕш.');
    expect(
      dan3.map((v) => v.text).join(' '),
      isNot(contains('Грекла вставка')),
    );

    // Re-import replaces the translation's rows instead of duplicating them.
    final secondReport = await importer.importBytes(
      epub,
      translation: BibleTranslation.chuvash,
      expectedBooks: books,
    );
    expect(secondReport.versesCount, report.versesCount);
    expect(
      (await repository.getChapter(
        1,
        1,
        translation: BibleTranslation.chuvash,
      )).map((v) => v.verse).toList(),
      <int>[1, 2],
    );
    expect(
      await repository.getChapterFootnotes(
        1,
        1,
        translation: BibleTranslation.chuvash,
      ),
      hasLength(1),
    );
  });
}
