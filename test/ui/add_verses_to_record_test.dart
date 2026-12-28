import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/reader_screen.dart';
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
          text: 'Синтетический стих Матфея 6:33.',
        ).toMap(),
      );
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
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> pumpUntilFound(
    WidgetTester tester,
    Finder finder, {
    int maxAttempts = 120,
  }) async {
    for (var i = 0; i < maxAttempts; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (finder.evaluate().isNotEmpty) {
        return;
      }
    }
  }

  Future<void> openReaderVerseMenu(WidgetTester tester) async {
    setPhoneViewport(tester);
    final matthew = allBooks.firstWhere((b) => b.id == 40);
    await tester.pumpWidget(
      MaterialApp(
        home: BibleReaderPage(
          repository: repository,
          book: matthew,
          initialChapter: 6,
          highlightedVerse: 33,
        ),
      ),
    );
    await pumpUntilFound(tester, find.byKey(const Key('verse_tile_33')));
    await tester.pumpAndSettle();
    await tester.longPress(find.byKey(const Key('verse_tile_33')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('verse_menu_record')), findsOneWidget);
    await tester.tap(find.byKey(const Key('verse_menu_record')));
    await flushFfiAndSettle(tester);
  }

  testWidgets('Verse action menu appends selected verses to an existing record', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      await repository.addBibleRecord(
        text: 'Существующая запись',
        title: 'Утро',
        createdAt: 1000,
        updatedAt: 1000,
      );
    });

    await openReaderVerseMenu(tester);

    expect(find.text('Добавить стихи в запись'), findsOneWidget);
    expect(find.byKey(const Key('add_to_record_pick_1')), findsOneWidget);
    await tester.tap(find.byKey(const Key('add_to_record_pick_1')));
    await flushFfiAndSettle(tester);

    expect(find.text('Стихи добавлены в запись'), findsOneWidget);
    final records = await tester.runAsync(() => repository.listBibleRecords());
    expect(records, hasLength(1));
    expect(records!.single.title, 'Утро');
    expect(records.single.text, startsWith('Существующая запись'));
    expect(
      records.single.text,
      contains('6:33 «Синтетический стих Матфея 6:33.»'),
    );
  });

  testWidgets('Verse action menu creates a new record from selected verses', (
    WidgetTester tester,
  ) async {
    await openReaderVerseMenu(tester);

    expect(find.byKey(const Key('add_to_record_empty_text')), findsOneWidget);
    await tester.tap(find.byKey(const Key('add_to_record_new_button')));
    await tester.pumpAndSettle();

    expect(find.text('Новая запись'), findsWidgets);
    final bodyField = tester.widget<TextField>(
      find.byKey(const Key('bible_record_input')),
    );
    expect(bodyField.controller!.text, contains('Синтетический стих Матфея 6:33.'));

    await tester.enterText(
      find.byKey(const Key('bible_record_title_input')),
      'Из читалки',
    );
    await tester.tap(find.byKey(const Key('bible_record_save_button')));
    await flushFfiAndSettle(tester);

    expect(find.text('Запись создана'), findsOneWidget);
    final records = await tester.runAsync(() => repository.listBibleRecords());
    expect(records, hasLength(1));
    expect(records!.single.title, 'Из читалки');
    expect(records.single.text, contains('Синтетический стих Матфея 6:33.'));
  });
}
