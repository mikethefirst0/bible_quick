import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/footnote.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const matthew = Book(
    id: 40,
    code: 'МФ',
    name: 'Матфея',
    chapters: 28,
    abbr: 'Мф',
  );
  const verses = <Verse>[
    Verse(bookId: 40, chapter: 6, verse: 32, text: 'Синтетический стих 32.'),
    Verse(bookId: 40, chapter: 6, verse: 33, text: 'Синтетический стих 33.'),
  ];
  const inlineNote = Footnote(
    bookId: 40,
    chapter: 6,
    verse: 33,
    noteNumber: 1,
    text: 'Синтетическая сноска 33.',
    label: 'Мф 6:33',
    offset: 21,
  );
  const headingNote = Footnote(
    bookId: 40,
    chapter: 6,
    verse: 33,
    noteNumber: 2,
    text: 'Сноска к надписанию.',
    label: 'Мф 6:33',
  );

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

  group('ReaderScreen footnotes', () {
    testWidgets(
      'renders inline marker, opens footnote sheet, and lists chapter notes',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        await tester.pumpWidget(
          const MaterialApp(
            home: ReaderScreen(
              book: matthew,
              chapter: 6,
              verses: verses,
              footnotes: <Footnote>[inlineNote, headingNote],
            ),
          ),
        );
        await tester.pumpAndSettle();

        final marker = find.byKey(const Key('footnote_marker_1'));
        expect(marker, findsOneWidget);
        // Notes without an inline offset are not rendered inside verse text.
        expect(find.byKey(const Key('footnote_marker_2')), findsNothing);
        expect(find.byKey(const Key('reader_footnotes_button')), findsOneWidget);

        await tester.tap(marker);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('footnote_sheet_1')), findsOneWidget);
        expect(find.text('Сноска'), findsOneWidget);
        expect(find.text('Матфея 6:33 · Мф 6:33'), findsOneWidget);
        expect(
          find.byKey(const Key('footnote_text_1')),
          findsOneWidget,
        );
        expect(find.text('Синтетическая сноска 33.'), findsOneWidget);
        // Tapping the marker must not enter verse selection mode.
        expect(find.byKey(const Key('clear_selection_button')), findsNothing);

        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('footnote_sheet_1')), findsNothing);

        await tester.tap(find.byKey(const Key('reader_footnotes_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('chapter_footnotes_sheet')), findsOneWidget);
        expect(find.text('Сноски главы'), findsOneWidget);
        expect(find.byKey(const Key('chapter_footnote_1')), findsOneWidget);
        expect(find.byKey(const Key('chapter_footnote_2')), findsOneWidget);
        expect(find.text('Синтетическая сноска 33.'), findsOneWidget);
        expect(find.text('Сноска к надписанию.'), findsOneWidget);

        await tester.tap(find.byKey(const Key('chapter_footnote_2')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('chapter_footnotes_sheet')), findsNothing);
        expect(find.byKey(const Key('footnote_sheet_2')), findsOneWidget);
        expect(find.text('Сноска к надписанию.'), findsOneWidget);
      },
    );

    testWidgets('hides footnotes button and markers when chapter has no notes', (
      WidgetTester tester,
    ) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: ReaderScreen(book: matthew, chapter: 6, verses: verses),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reader_footnotes_button')), findsNothing);
      expect(find.byKey(const Key('footnote_marker_1')), findsNothing);
    });

    testWidgets('shows footnotes button but no markers for heading-only notes', (
      WidgetTester tester,
    ) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        const MaterialApp(
          home: ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: verses,
            footnotes: <Footnote>[headingNote],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('reader_footnotes_button')), findsOneWidget);
      expect(find.byKey(const Key('footnote_marker_2')), findsNothing);

      await tester.tap(find.byKey(const Key('reader_footnotes_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('chapter_footnote_2')), findsOneWidget);
    });
  });

  group('BibleReaderPage footnotes', () {
    late Database db;
    late BibleRepository repository;

    setUp(() async {
      db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      repository = BibleRepository(db);
      await repository.loadBooksFromAssets();

      await db.transaction((txn) async {
        await txn.insert(
          BibleDatabase.versesTable,
          const Verse(
            bookId: 40,
            chapter: 6,
            verse: 33,
            text: 'Синтетический стих 33.',
          ).toMap(),
        );
        await txn.insert(BibleDatabase.footnotesTable, <String, Object?>{
          ...inlineNote.toMap(),
          'translation': 'nwt',
        });
        await txn.insert(BibleDatabase.footnotesTable, <String, Object?>{
          ...headingNote.toMap(),
          'translation': 'nwt',
        });
        await txn.insert(BibleDatabase.footnotesTable, <String, Object?>{
          ...const Footnote(
            bookId: 40,
            chapter: 6,
            verse: 33,
            noteNumber: 3,
            text: 'Чужая сноска СРП.',
            label: 'Мф 6:33',
            offset: 0,
          ).toMap(),
          'translation': 'srp',
        });
      });
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets(
      'loads translation footnotes for the chapter and opens them from the UI',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        await tester.pumpWidget(
          MaterialApp(
            home: BibleReaderPage(
              repository: repository,
              book: matthew,
              initialChapter: 6,
            ),
          ),
        );
        await flushFfiAndSettle(tester);

        expect(find.byType(ReaderScreen), findsOneWidget);
        final marker = find.byKey(const Key('footnote_marker_1'));
        expect(marker, findsOneWidget);
        // Other translations' footnotes must not leak into the reader.
        expect(find.byKey(const Key('footnote_marker_3')), findsNothing);

        await tester.tap(marker);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('footnote_sheet_1')), findsOneWidget);
        expect(find.text('Синтетическая сноска 33.'), findsOneWidget);

        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('reader_footnotes_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('chapter_footnotes_sheet')), findsOneWidget);
        expect(find.byKey(const Key('chapter_footnote_1')), findsOneWidget);
        expect(find.byKey(const Key('chapter_footnote_2')), findsOneWidget);
        expect(find.byKey(const Key('chapter_footnote_3')), findsNothing);
      },
    );
  });
}
