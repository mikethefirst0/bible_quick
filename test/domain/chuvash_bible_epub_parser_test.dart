import 'package:bib_go/domain/chuvash_bible_epub_parser.dart';
import 'package:bib_go/domain/epub_import_models.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/heading.dart';
import 'package:flutter_test/flutter_test.dart';

List<Book> _books() => [
  for (var i = 1; i <= 66; i++)
    Book(
      id: i,
      code: 'B$i',
      name: 'Book $i',
      chapters: switch (i) {
        1 => 2,
        17 => 10,
        19 => 2,
        27 => 2,
        _ => 1,
      },
      abbr: 'b$i',
    ),
];

String _chapter(int n, String inner) =>
    '<div class="chapter"><h1 class="label">'
    '<a id="chapter_${n}_0">Гл $n</a></h1>$inner</div>';

String _simpleBook(int id, {int chapters = 1}) =>
    '<html><body><h1 class="book_title">Book $id</h1>'
    '${[for (var c = 1; c <= chapters; c++) _chapter(c, '<p class="p"><span class="verse"><span class="label">'
      '<a href="#chapter_${c}_0">1</a></span></span>T$id-$c.</p>')].join()}'
    '</body></html>';

String _genBook() {
  const genCh1 =
      '<p class="p"><span class="verse"><span class="label">'
      '<a href="#chapter_1_0">1</a></span></span>Адам&nbsp; тата Ева'
      '<a class="note_link f" id="notelink_1" href="#notetarget_1">#</a>'
      ' ятлӑ хуралнӑ. <span class="verse"><span class="label">'
      '<a href="#chapter_1_0">2-3</a></span></span>'
      'Иккӗмӗш тата виҫҫӗмӗш стих.</p>'
      '<p class="p">Продолжение второго.</p>'
      '<a id="GBS.0001"></a>'
      '<p class="q">Поэзия строка 1'
      '<a class="note_link f" id="notelink_2" href="#notetarget_2">#</a>.</p>'
      '<p class="q">Поэзия строка 2.</p>'
      '<p class="pmr">Мухтав:</p>'
      '<p class="b"></p>';
  const note1 =
      '<p class="note_body f" id="notetarget_1"><a href="#notelink_1">'
      '<span class="fr">1:1</span> <span class="ft">Йӑху.</span></a></p>';
  const note2 =
      '<p class="note_body f" id="notetarget_2"><a href="#notelink_2">'
      '<span class="fr">1:2-3</span> <span class="ft">Вторая сноска.</span>'
      '</a></p>';
  return '<html><body><h1 class="book_title">Пултарни</h1>'
      '${_chapter(1, genCh1)}${_chapter(2, '<p class="p">'
      '<span class="verse"><span class="label"><a>1</a></span></span>'
      'Глава два.</p>')}'
      '$note1$note2</body></html>';
}

String _estBook() {
  final chapters = <String>[];
  chapters.add(
    _chapter(
      1,
      '<p class="p">[Аслӑ Артаксеркс тӗлӗк курнӑ.]</p>'
      '<p class="p"><span class="verse"><span class="label">'
      '<a>1</a></span></span>Первый стих Есфири.</p>',
    ),
  );
  for (var c = 2; c <= 9; c++) {
    chapters.add(
      _chapter(
        c,
        '<p class="p"><span class="verse"><span class="label">'
        '<a>1</a></span></span>Есф $c.</p>',
      ),
    );
  }
  chapters.add(
    _chapter(
      10,
      '<p class="p"><span class="verse"><span class="label"><a>1</a>'
      '</span></span>Первый. <span class="verse"><span class="label">'
      '<a>2</a></span></span>Второй. <span class="verse">'
      '<span class="label"><a>3</a></span></span>Третий. '
      '[Мардохей ҫапла каланӑ: ку ӗҫ Турӑран пулчӗ]<a id="GBS.1"></a>'
      ' ещё добавление.]</p>',
    ),
  );
  return '<html><body>${chapters.join()}</body></html>';
}

String _psaBook() =>
    '<html><body>'
    '${_chapter(1, '<p class="p">Давид псаломӗ.</p>'
    '<p class="p"><span class="verse"><span class="label">'
    '<a>1</a></span></span>Первый псалом. '
    '<span class="verse"><span class="label"><a>2-3</a></span></span>'
    'Объединённый псалом.</p>')}'
    '${_chapter(2, '<p class="p"><span class="verse"><span class="label">'
    '<a>1</a></span></span>Второй псалом.</p>')}'
    '${_chapter(151, '<p class="p"><span class="verse"><span class="label">'
    '<a>1</a></span></span>Неканонический псалом.</p>'
    '<p class="note_body f" id="notetarget_1"><a href="#notelink_1">'
    '<span class="fr">151:1</span> <span class="ft">Лишнее.</span>'
    '</a></p>')}'
    '</body></html>';

String _danBook() =>
    '<html><body>'
    '${_chapter(1, '<p class="p"><span class="verse"><span class="label">'
    '<a>1</a></span></span>Дан первый.</p>')}'
    '${_chapter(3, '<p class="p"><span class="verse"><span class="label">'
    '<a>1</a></span></span>Дан третий первый. '
    '<span class="verse"><span class="label"><a>24</a></span></span>'
    'Песнь трёх отроков'
    '<a class="note_link f" id="notelink_1" href="#notetarget_1">#</a>. '
    '<span class="verse"><span class="label"><a>25</a></span></span>'
    'Ещё добавление. '
    '<span class="verse"><span class="label"><a>91</a></span></span>'
    'Канонический стих девяносто один'
    '<a class="note_link f" id="notelink_2" href="#notetarget_2">#</a>.</p>')}'
    '${_chapter(13, '<p class="p"><span class="verse"><span class="label">'
    '<a>1</a></span></span>Сусанна.</p>')}'
    '${_chapter(14, '<p class="p"><span class="verse"><span class="label">'
    '<a>1</a></span></span>Вил и дракон.</p>')}'
    '<p class="note_body f" id="notetarget_1"><a href="#notelink_1">'
    '<span class="fr">3:24</span> <span class="ft">Греческая вставка.</span>'
    '</a></p>'
    '<p class="note_body f" id="notetarget_2"><a href="#notelink_2">'
    '<span class="fr">3:91</span> <span class="ft">Сноска 91.</span>'
    '</a></p>'
    '</body></html>';

String _secondChroniclesBook() =>
    '<html><body>'
    '${_chapter(36, '<p class="p"><span class="verse"><span class="label">'
    '<a>23</a></span></span>Канонический стих двадцать три.</p>'
    '<h2 class="ms">Вавилон тыткӑнӗнче пулнӑ Манассиян кӗлли'
    '<a class="note_link f" id="notelink_1" href="#notetarget_1">#</a>'
    '</h2>'
    '<p class="p">Длинная молитва Манассии, отсутствующая в еврейском '
    'тексте.</p>')}'
    '${_chapter(37, '')}'
    '<p class="note_body f" id="notetarget_1"><a href="#notelink_1">'
    '<span class="fr">36:23</span> <span class="ft">В еврейском тексте '
    'нет.</span></a></p>'
    '</body></html>';

Map<String, String> _docs() {
  final special = <int, String>{
    1: _genBook(),
    14: _secondChroniclesBook(),
    17: _estBook(),
    19: _psaBook(),
    27: _danBook(),
  };
  return <String, String>{
    for (final entry in chuvashBookCodeToId.entries)
      entry.key:
          special[entry.value] ??
          _simpleBook(entry.value, chapters: entry.value == 17 ? 10 : 1),
  };
}

void main() {
  test('chuvash: books, chapters, ranges, paragraphs and footnotes', () {
    final parsed = parseChuvashBibleXhtmlDocuments(
      _docs(),
      expectedBooks: _books(),
    );

    String text(int b, int c, int v) => parsed.verses
        .firstWhere((x) => x.bookId == b && x.chapter == c && x.verse == v)
        .text;

    expect(parsed.books.length, 66);
    expect(
      parsed.chaptersCount,
      78, // 62 single-chapter books + GEN 2 + EST 10 + PSA 2 + DAN 2
    );
    final gen1 = text(1, 1, 1);
    expect(gen1, 'Адам тата Ева ятлӑ хуралнӑ.');
    expect(gen1.contains('\u00A0'), isFalse);
    final gen2 = text(1, 1, 2);
    expect(
      gen2,
      'Иккӗмӗш тата виҫҫӗмӗш стих.\nПродолжение второго.\n'
      'Поэзия строка 1.\nПоэзия строка 2.\nМухтав:',
    );
    expect(parsed.verses.any((v) => v.text.contains('#')), isFalse);

    final genNotes = parsed.footnotes.where((f) => f.bookId == 1).toList();
    expect(genNotes.length, 2);
    expect(genNotes[0].noteNumber, 1);
    expect(genNotes[0].verse, 1);
    expect(genNotes[0].label, '1:1');
    expect(genNotes[0].text, 'Йӑху.');
    expect(genNotes[0].offset, gen1.indexOf(' ятлӑ'));
    expect(genNotes[1].noteNumber, 2);
    expect(genNotes[1].verse, 2);
    expect(genNotes[1].label, '1:2-3');
    expect(genNotes[1].text, 'Вторая сноска.');
    final lineStart = gen2.indexOf('Поэзия строка 1.');
    expect(genNotes[1].offset, lineStart + 'Поэзия строка 1'.length);
    expect(
      parsed.missingVerses,
      contains(const MissingVerseEntry(bookId: 1, chapter: 1, verse: 3)),
    );
  });

  test('chuvash: drops DAN additions and EST/2CH apocryphal blocks', () {
    final parsed = parseChuvashBibleXhtmlDocuments(
      _docs(),
      expectedBooks: _books(),
    );
    expect(
      parsed.verses.any((v) => v.bookId == 27 && v.chapter == 13),
      isFalse,
    );
    expect(
      parsed.verses.any((v) => v.bookId == 27 && v.chapter == 14),
      isFalse,
    );
    expect(
      parsed.verses.any(
        (v) => v.bookId == 27 && v.chapter == 3 && v.verse == 24,
      ),
      isFalse,
    );
    expect(
      parsed.verses.any(
        (v) => v.bookId == 27 && v.chapter == 3 && v.verse == 25,
      ),
      isFalse,
    );
    final dan91 = parsed.verses.firstWhere(
      (v) => v.bookId == 27 && v.chapter == 3 && v.verse == 91,
    );
    expect(dan91.text, 'Канонический стих девяносто один.');
    expect(
      parsed.missingVerses,
      contains(const MissingVerseEntry(bookId: 27, chapter: 3, verse: 24)),
    );
    expect(
      parsed.missingVerses,
      isNot(
        contains(const MissingVerseEntry(bookId: 27, chapter: 3, verse: 91)),
      ),
    );
    final danNotes = parsed.footnotes.where((f) => f.bookId == 27).toList();
    expect(danNotes.length, 1);
    expect(danNotes.single.verse, 91);
    expect(danNotes.single.noteNumber, 2);
    expect(danNotes.single.label, '3:91');

    final est1 = parsed.verses.firstWhere(
      (v) => v.bookId == 17 && v.chapter == 1 && v.verse == 1,
    );
    expect(est1.text, 'Первый стих Есфири.');
    final est10v3 = parsed.verses.firstWhere(
      (v) => v.bookId == 17 && v.chapter == 10 && v.verse == 3,
    );
    expect(est10v3.text, 'Третий.');
    expect(parsed.verses.any((v) => v.text.contains('Мардохей')), isFalse);

    expect(
      parsed.verses.any((v) => v.bookId == 14 && v.chapter == 37),
      isFalse,
    );
    final twoChron = parsed.verses.firstWhere(
      (v) => v.bookId == 14 && v.chapter == 36 && v.verse == 23,
    );
    expect(twoChron.text, 'Канонический стих двадцать три.');
    expect(parsed.verses.any((v) => v.text.contains('Манассии')), isFalse);
    expect(parsed.footnotes.any((f) => f.bookId == 14), isFalse);
  });

  test('chuvash: PSA headings and Psalm 151 dropped', () {
    final parsed = parseChuvashBibleXhtmlDocuments(
      _docs(),
      expectedBooks: _books(),
    );
    expect(
      parsed.verses.any((v) => v.bookId == 19 && v.chapter == 151),
      isFalse,
    );
    expect(
      parsed.verses.any((v) => v.text.contains('Неканонический')),
      isFalse,
    );
    expect(parsed.headings.length, 1);
    expect(
      parsed.headings.single,
      const Heading(
        bookId: 19,
        chapter: 1,
        afterVerse: 0,
        order: 0,
        kind: HeadingKind.superscription,
        text: 'Давид псаломӗ.',
      ),
    );
    expect(
      parsed.verses
          .firstWhere((v) => v.bookId == 19 && v.chapter == 1 && v.verse == 2)
          .text,
      'Объединённый псалом.',
    );
  });
}
