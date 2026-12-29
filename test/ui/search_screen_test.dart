import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/search_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Database db;
  late BibleRepository repository;
  late List<Book> allBooks;

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
    await repository.loadBooksFromAssets();
    allBooks = await repository.getAllBooks();

    await db.transaction((txn) async {
      await txn.insert(
        BibleDatabase.versesTable,
        const Verse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Синтетическое Царство и всё доброе.',
        ).toMap(),
      );
      await txn.insert(
        BibleDatabase.versesTable,
        const Verse(
          bookId: 43,
          chapter: 3,
          verse: 16,
          text: 'Второй синтетический текст с ёлкой.',
        ).toMap(),
      );
      for (var v = 1; v <= 14; v++) {
        await txn.insert(
          BibleDatabase.versesTable,
          Verse(
            bookId: 19,
            chapter: 1,
            verse: v,
            text: 'Псалом строка номер $v со словом царствие.',
          ).toMap(),
        );
      }
    });
  });

  tearDown(() async {
    await db.close();
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<void> flushFfiAndSettle(WidgetTester tester) async {
    // Several short real-time waits: one fixed 50 ms wait is flaky under load.
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('typing reference "Мф 6:33" opens ReaderScreen on Matthew 6:33', (
    WidgetTester tester,
  ) async {
    setPhoneViewport(tester);

    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(
          repository: repository,
          books: allBooks,
          debounceDuration: Duration.zero,
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('search_input_field')),
      'Мф 6:33',
    );
    await tester.pumpAndSettle();

    final refTile = find.byKey(const Key('search_reference_tile'));
    expect(refTile, findsOneWidget);
    expect(find.text('Мф 6:33'), findsWidgets);

    await tester.tap(refTile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await flushFfiAndSettle(tester);

    expect(find.byType(ReaderScreen), findsOneWidget);
    expect(find.text('Матфея 6'), findsOneWidget);
    expect(find.byKey(const Key('verse_tile_33')), findsOneWidget);
  });

  testWidgets(
    'full-text prefix search highlights match and opens ReaderScreen on tap',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        MaterialApp(
          home: SearchScreen(
            repository: repository,
            books: allBooks,
            debounceDuration: Duration.zero,
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('search_input_field')),
        'царств',
      );
      await flushFfiAndSettle(tester);

      final matHit = find.byKey(const Key('search_hit_40_6_33'));
      await tester.scrollUntilVisible(
        matHit,
        250,
        scrollable: find.descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        ),
      );
      expect(matHit, findsOneWidget);
      expect(find.text('Мф 6:33'), findsOneWidget);

      await tester.tap(matHit);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await flushFfiAndSettle(tester);

      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.text('Матфея 6'), findsOneWidget);
      expect(
        find.textContaining('Синтетическое Царство и всё доброе.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'word-form search ranks, counts, highlights and carries query to reader',
    (WidgetTester tester) async {
      setPhoneViewport(tester);
      await tester.runAsync(() async {
        await repository.replaceTranslationVerses(
          BibleTranslation.nwt,
          const <Verse>[
            Verse(bookId: 62, chapter: 4, verse: 8, text: 'Бог есть любовь.'),
            Verse(
              bookId: 43,
              chapter: 15,
              verse: 13,
              text: 'Нет больше той любви, как если кто положит душу.',
            ),
            Verse(bookId: 1, chapter: 1, verse: 1, text: 'В начале Бог.'),
          ],
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: SearchScreen(
            repository: repository,
            books: allBooks,
            debounceDuration: Duration.zero,
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const Key('search_input_field')),
        'любовь',
      );
      await flushFfiAndSettle(tester);

      expect(find.text('Найдено стихов: 2'), findsOneWidget);
      expect(find.byKey(const Key('search_hit_62_4_8')), findsOneWidget);
      expect(find.byKey(const Key('search_hit_43_15_13')), findsOneWidget);

      bool hasHighlightedSpan(String word) {
        return tester.widgetList<RichText>(find.byType(RichText)).any((rt) {
          var found = false;
          rt.text.visitChildren((span) {
            if (span is TextSpan &&
                span.text == word &&
                span.style?.fontWeight == FontWeight.w700) {
              found = true;
              return false;
            }
            return true;
          });
          return found;
        });
      }

      expect(hasHighlightedSpan('любви'), isTrue);

      await tester.tap(find.byKey(const Key('search_filters_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search_word_forms_chip')), findsOneWidget);
      expect(find.byKey(const Key('search_scope_all')), findsOneWidget);

      await tester.tap(find.byKey(const Key('search_word_forms_chip')));
      await flushFfiAndSettle(tester);
      expect(find.text('Найдено стихов: 1'), findsOneWidget);
      await tester.tap(find.byKey(const Key('search_word_forms_chip')));
      await flushFfiAndSettle(tester);
      await tester.tap(find.byKey(const Key('search_filters_done')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('search_hit_43_15_13')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await flushFfiAndSettle(tester);
      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(hasHighlightedSpan('любви'), isTrue);
    },
  );

  testWidgets('mode chips switch between Text and Reference interpretation', (
    WidgetTester tester,
  ) async {
    setPhoneViewport(tester);

    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(
          repository: repository,
          books: allBooks,
          debounceDuration: Duration.zero,
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('search_input_field')),
      'Мф 6:33',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('search_reference_tile')), findsOneWidget);

    // Switch to Text mode -> "Мф 6:33" searched as text tokens (not reference tile)
    await tester.tap(find.byKey(const Key('search_mode_text')));
    await flushFfiAndSettle(tester);
    expect(find.byKey(const Key('search_reference_tile')), findsNothing);
    expect(find.byKey(const Key('search_empty_results')), findsOneWidget);

    // Enter plain word in Reference mode -> shows invalid-reference hint
    await tester.tap(find.byKey(const Key('search_mode_reference')));
    await tester.enterText(
      find.byKey(const Key('search_input_field')),
      'царство',
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('search_invalid_reference_text')),
      findsOneWidget,
    );
  });

  testWidgets('paginates search results dynamically when scrolling', (
    WidgetTester tester,
  ) async {
    setPhoneViewport(tester);

    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(
          repository: repository,
          books: allBooks,
          debounceDuration: Duration.zero,
          pageSize: 12,
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('search_input_field')),
      'царств',
    );
    await flushFfiAndSettle(tester);

    // Ranked: shorter Matthew 6:33 first, then Psalms 1:1..11 on page one.
    expect(find.byKey(const Key('search_hit_40_6_33')), findsOneWidget);
    expect(find.byKey(const Key('search_hit_19_1_14')), findsNothing);

    // Scroll down to trigger loadMore() -> loads remaining hits including Matthew 6:33
    await tester.drag(find.byType(ListView).last, const Offset(0, -1200));
    await flushFfiAndSettle(tester);
    await tester.drag(find.byType(ListView).last, const Offset(0, -800));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('search_hit_19_1_14')), findsOneWidget);
  });

  testWidgets('garbage punctuation input shows prompt without errors', (
    WidgetTester tester,
  ) async {
    setPhoneViewport(tester);

    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(
          repository: repository,
          books: allBooks,
          debounceDuration: Duration.zero,
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('search_input_field')),
      '!!! --- ***',
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('search_prompt_text')), findsOneWidget);
    expect(find.byKey(const Key('search_empty_results')), findsNothing);
  });
}
