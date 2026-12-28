import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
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
      await txn.insert(
        BibleDatabase.versesTable,
        const Verse(
          bookId: 43,
          chapter: 3,
          verse: 16,
          text: 'Синтетический стих Иоанна 3:16.',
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

  testWidgets(
    'Bible records normalize MF 6 33 and open the verse on link tap',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(repository: repository, books: allBooks),
        ),
      );
      await flushFfiAndSettle(tester);

      await tester.tap(find.byKey(const Key('tab_records')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bible_records_empty_text')), findsOneWidget);
      expect(find.byKey(const Key('add_bible_record_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('add_bible_record_button')));
      await tester.pumpAndSettle();
      expect(find.text('Новая запись'), findsWidgets);

      await tester.enterText(
        find.byKey(const Key('bible_record_input')),
        'Утром прочитай MF 6 33.',
      );
      await tester.pump();
      expect(
        find.byKey(const Key('bible_record_preview_text')),
        findsOneWidget,
      );
      expect(find.text('Утром прочитай Матфея 6:33.'), findsOneWidget);

      await tester.tap(find.byKey(const Key('bible_record_save_button')));
      await flushFfiAndSettle(tester);

      expect(find.text('Запись сохранена'), findsOneWidget);
      expect(find.byKey(const Key('record_card_1')), findsOneWidget);
      expect(find.text('Матфея 6:33'), findsOneWidget);
      expect(find.textContaining('MF 6 33'), findsNothing);

      final saved = await tester.runAsync(() => repository.listBibleRecords());
      expect(saved, hasLength(1));
      expect(saved!.single.text, 'Утром прочитай Матфея 6:33.');

      final link = find.byKey(const Key('record_ref_1_40_6_33_0'));
      expect(link, findsOneWidget);
      await tester.tap(link);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await flushFfiAndSettle(tester);

      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.byKey(const Key('verse_tile_33')), findsOneWidget);
      expect(
        find.textContaining('Синтетический стих Матфея 6:33.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('Bible records edit, validate and delete persisted records', (
    WidgetTester tester,
  ) async {
    setPhoneViewport(tester);

    await tester.runAsync(() async {
      await repository.addBibleRecord(
        text: 'Старая запись MF 6 33',
        createdAt: 1000,
        updatedAt: 1000,
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: BookmarksScreen(repository: repository, books: allBooks),
      ),
    );
    await flushFfiAndSettle(tester);

    await tester.tap(find.byKey(const Key('tab_records')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('record_card_1')), findsOneWidget);
    expect(find.text('Матфея 6:33'), findsOneWidget);

    await tester.tap(find.byKey(const Key('record_edit_button_1')));
    await tester.pumpAndSettle();
    expect(find.text('Редактировать запись'), findsOneWidget);
    expect(find.text('Старая запись Матфея 6:33'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('bible_record_input')),
      'См. Ин 3 16',
    );
    await tester.pump();
    expect(find.text('См. Иоанна 3:16'), findsOneWidget);

    await tester.tap(find.byKey(const Key('bible_record_save_button')));
    await flushFfiAndSettle(tester);

    expect(find.text('Запись сохранена'), findsOneWidget);
    expect(find.text('Иоанна 3:16'), findsOneWidget);
    final updated = await tester.runAsync(() => repository.listBibleRecords());
    expect(updated!.single.text, 'См. Иоанна 3:16');

    await tester.tap(find.byKey(const Key('record_edit_button_1')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('bible_record_input')), '   ');
    await tester.tap(find.byKey(const Key('bible_record_save_button')));
    await tester.pumpAndSettle();
    expect(find.text('Введите текст записи'), findsOneWidget);
    expect(find.byKey(const Key('bible_record_input')), findsOneWidget);

    await tester.tap(find.byKey(const Key('bible_record_delete_button')));
    await flushFfiAndSettle(tester);

    expect(find.text('Запись удалена'), findsOneWidget);
    expect(find.byKey(const Key('bible_records_empty_text')), findsOneWidget);
    final remaining = await tester.runAsync(
      () => repository.listBibleRecords(),
    );
    expect(remaining, isEmpty);
  });

  testWidgets('Bible records reject empty input and cancel without saving', (
    WidgetTester tester,
  ) async {
    setPhoneViewport(tester);

    await tester.pumpWidget(
      MaterialApp(
        home: BookmarksScreen(repository: repository, books: allBooks),
      ),
    );
    await flushFfiAndSettle(tester);

    await tester.tap(find.byKey(const Key('tab_records')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add_bible_record_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('bible_record_save_button')));
    await tester.pumpAndSettle();
    expect(find.text('Введите текст записи'), findsOneWidget);
    expect(find.byKey(const Key('bible_record_input')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('bible_record_input')),
      '   \n  ',
    );
    await tester.tap(find.byKey(const Key('bible_record_save_button')));
    await tester.pumpAndSettle();
    expect(find.text('Введите текст записи'), findsOneWidget);
    expect(find.text('Запись сохранена'), findsNothing);

    await tester.tap(find.byKey(const Key('bible_record_cancel_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bible_record_input')), findsNothing);
    expect(find.byKey(const Key('bible_records_empty_text')), findsOneWidget);

    final saved = await tester.runAsync(() => repository.listBibleRecords());
    expect(saved, isEmpty);
  });

  testWidgets(
    'Bible records pin, filter, search and sort persisted notes',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      await tester.runAsync(() async {
        await repository.addBibleRecord(
          text: 'Текст про яблоко',
          title: 'Яблоко',
          folder: 'Личное',
          tags: const <String>['молитва'],
          createdAt: 1000,
          updatedAt: 3000,
        );
        await repository.addBibleRecord(
          text: 'Текст про букву',
          title: 'Буква',
          folder: 'Учёба',
          tags: const <String>['молитва', 'план'],
          createdAt: 2000,
          updatedAt: 2000,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(repository: repository, books: allBooks),
        ),
      );
      await flushFfiAndSettle(tester);

      await tester.tap(find.byKey(const Key('tab_records')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('record_card_1')), findsOneWidget);
      expect(find.byKey(const Key('record_card_2')), findsOneWidget);
      expect(find.text('Яблоко'), findsOneWidget);
      expect(find.text('Буква'), findsOneWidget);
      expect(find.byKey(const Key('record_folder_1')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('record_card_2')),
          matching: find.text('#план'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.byKey(const Key('record_card_1'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const Key('record_card_2'))).dy),
      );

      await tester.tap(find.byKey(const Key('record_pin_button_1')));
      await flushFfiAndSettle(tester);
      var stored = await tester.runAsync(() => repository.listBibleRecords());
      expect(stored!.firstWhere((r) => r.id == 1).pinned, isTrue);

      await tester.ensureVisible(find.byKey(const Key('record_filter_tag_план')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('record_filter_tag_план')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('record_card_2')), findsOneWidget);
      expect(find.byKey(const Key('record_card_1')), findsNothing);

      await tester.ensureVisible(
        find.byKey(const Key('record_filter_folder_Личное')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('record_filter_folder_Личное')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('record_card_1')), findsOneWidget);
      expect(find.byKey(const Key('record_card_2')), findsNothing);

      await tester.ensureVisible(
        find.byKey(const Key('record_filter_folder_Учёба')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('record_filter_folder_Учёба')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('record_card_2')), findsOneWidget);
      expect(find.byKey(const Key('record_card_1')), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('record_filter_all')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('record_filter_all')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('record_card_1')), findsOneWidget);
      expect(find.byKey(const Key('record_card_2')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('record_search_input')),
        'буква',
      );
      await flushFfiAndSettle(tester);
      expect(find.byKey(const Key('record_card_2')), findsOneWidget);
      expect(find.byKey(const Key('record_card_1')), findsNothing);

      await tester.enterText(
        find.byKey(const Key('record_search_input')),
        'неттакого',
      );
      await flushFfiAndSettle(tester);
      expect(find.byKey(const Key('records_search_empty_text')), findsOneWidget);

      await tester.tap(find.byKey(const Key('record_search_clear_button')));
      await flushFfiAndSettle(tester);
      expect(find.byKey(const Key('record_card_1')), findsOneWidget);
      expect(find.byKey(const Key('record_card_2')), findsOneWidget);

      await tester.tap(find.byKey(const Key('record_pin_button_1')));
      await flushFfiAndSettle(tester);
      stored = await tester.runAsync(() => repository.listBibleRecords());
      expect(stored!.firstWhere((r) => r.id == 1).pinned, isFalse);

      await tester.tap(find.byKey(const Key('record_sort_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('record_sort_title')));
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byKey(const Key('record_card_2'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const Key('record_card_1'))).dy),
      );
    },
  );

  testWidgets('Bible records dialog saves metadata and formatting toolbar', (
    WidgetTester tester,
  ) async {
    setPhoneViewport(tester);

    await tester.pumpWidget(
      MaterialApp(
        home: BookmarksScreen(repository: repository, books: allBooks),
      ),
    );
    await flushFfiAndSettle(tester);

    await tester.tap(find.byKey(const Key('tab_records')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add_bible_record_button')));
    await tester.pumpAndSettle();

    for (final key in <String>[
      'record_format_heading',
      'record_format_bold',
      'record_format_italic',
      'record_format_list',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget);
      final size = tester.getSize(find.byKey(Key(key)));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }

    await tester.enterText(
      find.byKey(const Key('bible_record_title_input')),
      'Утреннее',
    );
    await tester.enterText(
      find.byKey(const Key('bible_record_folder_input')),
      'Личное',
    );
    await tester.enterText(
      find.byKey(const Key('bible_record_tags_input')),
      'молитва, план, молитва',
    );
    await tester.enterText(
      find.byKey(const Key('bible_record_input')),
      'Молитва MF 6 33',
    );
    await tester.pump();

    final bodyField = tester.widget<TextField>(
      find.byKey(const Key('bible_record_input')),
    );
    bodyField.controller!.selection = const TextSelection(
      baseOffset: 0,
      extentOffset: 7,
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('record_format_bold')));
    await tester.pump();
    expect(bodyField.controller!.text, '**Молитва** MF 6 33');

    await tester.tap(find.byKey(const Key('record_format_heading')));
    await tester.pump();
    expect(bodyField.controller!.text, '# **Молитва** MF 6 33');
    await tester.tap(find.byKey(const Key('record_format_heading')));
    await tester.pump();
    expect(bodyField.controller!.text, '**Молитва** MF 6 33');

    expect(find.byKey(const Key('bible_record_preview_text')), findsOneWidget);
    expect(
      find.textContaining('Матфея 6:33', findRichText: true),
      findsWidgets,
    );

    await tester.tap(find.byKey(const Key('bible_record_save_button')));
    await flushFfiAndSettle(tester);

    expect(find.text('Запись сохранена'), findsOneWidget);
    expect(find.byKey(const Key('record_title_1')), findsOneWidget);
    expect(find.text('Утреннее'), findsOneWidget);
    expect(find.byKey(const Key('record_folder_1')), findsOneWidget);
    expect(find.text('Папка: Личное'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('record_card_1')),
        matching: find.text('#молитва'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('record_card_1')),
        matching: find.text('#план'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('record_ref_1_40_6_33_0')), findsOneWidget);

    final stored = await tester.runAsync(() => repository.listBibleRecords());
    expect(stored!.single.title, 'Утреннее');
    expect(stored.single.folder, 'Личное');
    expect(stored.single.tags, <String>['молитва', 'план']);
    expect(stored.single.text, '**Молитва** Матфея 6:33');
  });
}
