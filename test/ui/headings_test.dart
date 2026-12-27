import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/heading.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/widgets/reader_chrome.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const psalms = Book(
    id: 19,
    code: 'ПС',
    name: 'Псалтирь',
    chapters: 150,
    abbr: 'Пс',
  );
  const verses = <Verse>[
    Verse(bookId: 19, chapter: 3, verse: 1, text: 'Первый стих.'),
    Verse(bookId: 19, chapter: 3, verse: 2, text: 'Второй стих.'),
    Verse(bookId: 19, chapter: 3, verse: 3, text: 'Третий стих.'),
  ];
  const headings = <Heading>[
    Heading(
      bookId: 19,
      chapter: 3,
      afterVerse: 0,
      order: 0,
      kind: HeadingKind.superscription,
      text: 'Надписание псалма.',
    ),
    Heading(
      bookId: 19,
      chapter: 3,
      afterVerse: 0,
      order: 1,
      kind: HeadingKind.section,
      text: 'РАЗДЕЛ ПЕРВЫЙ',
    ),
    Heading(
      bookId: 19,
      chapter: 3,
      afterVerse: 1,
      order: 0,
      kind: HeadingKind.section,
      text: 'א [а́леф]',
    ),
    Heading(
      bookId: 19,
      chapter: 3,
      afterVerse: 3,
      order: 0,
      kind: HeadingKind.note,
      text: '(Редакционная пометка.)',
    ),
  ];

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  /// Lets background sqflite FFI isolate calls settle, then settles UI frames.
  Future<void> flushFfiAndSettle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  group('ReaderScreen headings', () {
    testWidgets('renders headings in document order around verses', (
      WidgetTester tester,
    ) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: ReaderScreen(
            book: psalms,
            chapter: 3,
            verses: verses,
            headings: headings,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final superscription = find.byKey(
        const Key('chapter_heading_superscription_0_0'),
      );
      final divider = find.byKey(const Key('chapter_heading_section_0_1'));
      final acrostic = find.byKey(const Key('chapter_heading_section_1_0'));
      final note = find.byKey(const Key('chapter_heading_note_3_0'));
      expect(superscription, findsOneWidget);
      expect(divider, findsOneWidget);
      expect(acrostic, findsOneWidget);
      expect(note, findsOneWidget);

      expect(find.text('Надписание псалма.'), findsOneWidget);
      expect(find.text('РАЗДЕЛ ПЕРВЫЙ'), findsOneWidget);
      expect(find.text('א [а́леф]'), findsOneWidget);
      expect(find.text('(Редакционная пометка.)'), findsOneWidget);

      final headerY = tester
          .getTopLeft(find.byType(ReaderLargeHeader))
          .dy;
      final superscriptionY = tester.getTopLeft(superscription).dy;
      final dividerY = tester.getTopLeft(divider).dy;
      final verse1Y = tester.getTopLeft(find.byKey(const Key('verse_tile_1'))).dy;
      final acrosticY = tester.getTopLeft(acrostic).dy;
      final verse2Y = tester.getTopLeft(find.byKey(const Key('verse_tile_2'))).dy;
      final verse3Y = tester.getTopLeft(find.byKey(const Key('verse_tile_3'))).dy;
      final noteY = tester.getTopLeft(note).dy;

      expect(headerY, lessThan(superscriptionY));
      expect(superscriptionY, lessThan(dividerY));
      expect(dividerY, lessThan(verse1Y));
      expect(verse1Y, lessThan(acrosticY));
      expect(acrosticY, lessThan(verse2Y));
      expect(verse2Y, lessThan(verse3Y));
      expect(verse3Y, lessThan(noteY));
    });

    testWidgets('renders no heading widgets when chapter has no headings', (
      WidgetTester tester,
    ) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: ReaderScreen(book: psalms, chapter: 1, verses: verses),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byWidgetPredicate((widget) {
          final key = widget.key;
          return key is ValueKey<String> &&
              key.value.startsWith('chapter_heading_');
        }),
        findsNothing,
      );
      expect(find.byKey(const Key('verse_tile_1')), findsOneWidget);
    });
  });

  group('BibleReaderPage headings', () {
    late Database db;
    late BibleRepository repository;

    setUp(() async {
      db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      repository = BibleRepository(db);
      await repository.loadBooksFromAssets();

      await db.transaction((txn) async {
        for (final verse in verses) {
          await txn.insert(
            BibleDatabase.versesTable,
            verse.toMap(),
          );
        }
        for (final heading in headings) {
          await txn.insert(BibleDatabase.headingsTable, <String, Object?>{
            ...heading.toMap(),
            'translation': 'nwt',
          });
        }
        await txn.insert(BibleDatabase.headingsTable, <String, Object?>{
          'translation': 'srp',
          'book_id': 19,
          'chapter': 3,
          'after_verse': 0,
          'ord': 0,
          'kind': 'superscription',
          'text': 'Чужая надпись.',
        });
      });
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('loads translation headings for the chapter from SQLite', (
      WidgetTester tester,
    ) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: BibleReaderPage(
            repository: repository,
            book: psalms,
            initialChapter: 3,
          ),
        ),
      );
      await flushFfiAndSettle(tester);

      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(
        find.byKey(const Key('chapter_heading_superscription_0_0')),
        findsOneWidget,
      );
      expect(find.text('Надписание псалма.'), findsOneWidget);
      expect(find.text('РАЗДЕЛ ПЕРВЫЙ'), findsOneWidget);
      expect(
        find.byKey(const Key('chapter_heading_section_1_0')),
        findsOneWidget,
      );
      expect(find.text('(Редакционная пометка.)'), findsOneWidget);
      // Other translations' headings must not leak into the reader.
      expect(find.text('Чужая надпись.'), findsNothing);
    });
  });
}
