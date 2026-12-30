import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// H3: the records header scrolls away with the list, and the record editor
/// takes the full tab height with a fixed header that survives the keyboard.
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
  });

  tearDown(() async {
    await db.close();
  });

  void setViewport(WidgetTester tester, {Size size = const Size(412, 915)}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewInsets();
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

  Future<void> pumpRecords(
    WidgetTester tester, {
    double textScale = 1.0,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: BookmarksScreen(
          repository: repository,
          books: allBooks,
          initialTabIndex: 2,
        ),
      ),
    );
    await flushFfiAndSettle(tester);
  }

  Future<void> seedRecords(WidgetTester tester, int count) async {
    await tester.runAsync(() async {
      for (var i = 1; i <= count; i++) {
        await repository.addBibleRecord(
          title: 'Запись $i',
          text: 'Текст записи $i.',
          createdAt: 1000 + i,
          updatedAt: 1000 + i,
        );
      }
    });
  }

  testWidgets('records header scrolls away with the list and returns on top', (
    WidgetTester tester,
  ) async {
    setViewport(tester);
    await seedRecords(tester, 12);
    await pumpRecords(tester);

    final search = find.byKey(const Key('record_search_input'));
    final addButton = find.byKey(const Key('add_bible_record_button'));
    expect(search.hitTestable(), findsOneWidget);
    expect(addButton.hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('records_header')), findsOneWidget);

    final searchRect = tester.getRect(search);
    expect(searchRect.top, greaterThan(0));
    expect(searchRect.top, lessThan(200));

    // Scroll deep into the list: the search field and «Новая запись» leave
    // the screen instead of staying pinned above the records.
    final scroll = find.byKey(const Key('records_scroll_view'));
    await tester.drag(scroll, const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(search.hitTestable(), findsNothing);
    expect(addButton.hitTestable(), findsNothing);
    final header = find.byKey(const Key('records_header'));
    if (header.evaluate().isNotEmpty) {
      expect(tester.getRect(header).bottom, lessThanOrEqualTo(0.5));
    }

    // A later record is now on screen while the header is gone.
    expect(find.byKey(const Key('records_scroll_view')), findsOneWidget);
    expect(find.byKey(const Key('record_card_12')).hitTestable(), findsNothing);

    // Scrolling back to the top brings the header back.
    await tester.drag(scroll, const Offset(0, 700));
    await tester.pumpAndSettle();
    await tester.drag(scroll, const Offset(0, 700));
    await tester.pumpAndSettle();
    expect(search.hitTestable(), findsOneWidget);
    expect(addButton.hitTestable(), findsOneWidget);
    expect(tester.getRect(search).top, greaterThan(0));
  });

  testWidgets('new record editor fills the tab with a fixed header', (
    WidgetTester tester,
  ) async {
    setViewport(tester);
    await seedRecords(tester, 2);
    await pumpRecords(tester);
    expect(find.byKey(const Key('record_card_2')), findsOneWidget);

    await tester.tap(find.byKey(const Key('add_bible_record_button')));
    await tester.pumpAndSettle();

    // The list and its header are replaced by the editor.
    expect(find.byKey(const Key('bible_record_editor')), findsOneWidget);
    expect(find.byKey(const Key('records_scroll_view')), findsNothing);
    expect(find.byKey(const Key('record_search_input')), findsNothing);
    expect(find.byKey(const Key('record_card_2')), findsNothing);
    // I1: the editor owns the whole screen while it is open, so the list
    // chrome (app bar and tab bar) is hidden.
    expect(find.byKey(const Key('tab_records')), findsNothing);
    expect(find.byKey(const Key('records_tab_bar')), findsNothing);

    final editorRect = tester.getRect(
      find.byKey(const Key('bible_record_editor')),
    );
    expect(editorRect.height, greaterThan(800));
    expect(editorRect.top, closeTo(0, 0.5));
    expect(editorRect.bottom, greaterThan(900));
    expect(editorRect.left, closeTo(0, 0.5));
    expect(editorRect.right, closeTo(412, 0.5));

    // Fixed header: title, close and save are all visible at the top.
    expect(find.text('Новая запись'), findsOneWidget);
    final closeButton = find.byKey(const Key('bible_record_close_button'));
    final saveButton = find.byKey(const Key('bible_record_save_button'));
    expect(closeButton.hitTestable(), findsOneWidget);
    expect(saveButton.hitTestable(), findsOneWidget);
    final headerTop = tester.getRect(closeButton).top;
    expect(headerTop, lessThan(editorRect.top + 30));

    // The editor area is large and sits between the header and the footer.
    final input = find.byKey(const Key('bible_record_input'));
    final inputRect = tester.getRect(input);
    expect(inputRect.height, greaterThan(400));
    expect(inputRect.top, greaterThan(tester.getRect(saveButton).bottom));
    final actions = find.byKey(const Key('bible_record_bottom_actions'));
    expect(actions.hitTestable(), findsOneWidget);
    expect(tester.getRect(actions).top, greaterThan(inputRect.bottom));
    expect(
      tester.getRect(actions).bottom,
      lessThanOrEqualTo(editorRect.bottom + 0.5),
    );
    expect(
      find.byKey(const Key('record_format_bold')).hitTestable(),
      findsOneWidget,
    );

    // Typing and the autosave status change never move the controls.
    final saveBefore = tester.getRect(saveButton);
    final inputBefore = tester.getRect(input);
    final actionsBefore = tester.getRect(actions);
    final longText = List<String>.generate(
      12,
      (index) => 'Строка ${index + 1} длинной записи для проверки прокрутки.',
    ).join('\n');
    await tester.enterText(input, longText);
    await tester.pump();
    expect(tester.getRect(saveButton), saveBefore);
    expect(tester.getRect(input), inputBefore);
    expect(tester.getRect(actions), actionsBefore);

    await tester.pump(const Duration(milliseconds: 600));
    await flushFfiAndSettle(tester);
    expect(find.text('Сохранено'), findsOneWidget);
    expect(tester.getRect(saveButton), saveBefore);
    expect(tester.getRect(input), inputBefore);
    expect(tester.getRect(actions), actionsBefore);

    // The footer sits above the bottom edge and the editor never grew.
    expect(
      tester.getRect(find.byKey(const Key('bible_record_editor'))).bottom,
      editorRect.bottom,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('editing an existing record uses the same full-height editor', (
    WidgetTester tester,
  ) async {
    setViewport(tester);
    await seedRecords(tester, 1);
    await pumpRecords(tester);

    await tester.tap(find.byKey(const Key('record_edit_button_1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('bible_record_editor')), findsOneWidget);
    expect(find.byKey(const Key('records_scroll_view')), findsNothing);
    expect(find.text('Редактировать запись'), findsOneWidget);
    expect(
      find.byKey(const Key('bible_record_delete_button')).hitTestable(),
      findsOneWidget,
    );
    final editorRect = tester.getRect(
      find.byKey(const Key('bible_record_editor')),
    );
    expect(editorRect.height, greaterThan(700));
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard inset shrinks only the editor area, not the header', (
    WidgetTester tester,
  ) async {
    setViewport(tester);
    await pumpRecords(tester);
    await tester.tap(find.byKey(const Key('add_bible_record_button')));
    await tester.pumpAndSettle();

    final editor = find.byKey(const Key('bible_record_editor'));
    final saveButton = find.byKey(const Key('bible_record_save_button'));
    final closeButton = find.byKey(const Key('bible_record_close_button'));
    final input = find.byKey(const Key('bible_record_input'));
    final actions = find.byKey(const Key('bible_record_bottom_actions'));
    final toolbar = find.byKey(const Key('bible_record_format_toolbar'));

    final editorBefore = tester.getRect(editor);
    final saveBefore = tester.getRect(saveButton);
    final closeBefore = tester.getRect(closeButton);
    final inputBefore = tester.getRect(input);

    const keyboard = 320.0;
    const remaining = 915.0 - keyboard;
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
    await tester.pumpAndSettle();

    final editorRect = tester.getRect(editor);
    // The whole editor ends above the keyboard…
    expect(editorRect.bottom, lessThanOrEqualTo(remaining + 0.5));
    expect(editorRect.top, closeTo(editorBefore.top, 0.5));
    // …while the header stays exactly where it was.
    expect(tester.getRect(closeButton).top, closeTo(closeBefore.top, 0.5));
    expect(tester.getRect(saveButton), saveBefore);
    // I1: while typing in the body the footer row collapses, the text area
    // keeps at least half of the remaining viewport and the formatting
    // toolbar sticks right above the keyboard.
    expect(actions, findsNothing);
    expect(find.byKey(const Key('bible_record_folder_input')), findsNothing);
    expect(input.hitTestable(), findsOneWidget);
    final inputRect = tester.getRect(input);
    expect(inputRect.height, greaterThanOrEqualTo(remaining * 0.5));
    expect(inputRect.height, lessThan(inputBefore.height));
    expect(toolbar.hitTestable(), findsOneWidget);
    expect(tester.getRect(toolbar).bottom, lessThanOrEqualTo(remaining + 0.5));
    expect(
      tester.getRect(toolbar).top,
      greaterThanOrEqualTo(inputRect.bottom - 0.5),
    );
    expect(tester.takeException(), isNull);

    // Hiding the keyboard restores the original height and the footer.
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    final restored = tester.getRect(editor);
    expect(restored.bottom, closeTo(editorBefore.bottom, 0.5));
    expect(restored.height, closeTo(editorBefore.height, 0.5));
    expect(actions.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editor is not a draggable sheet: a downward drag keeps it', (
    WidgetTester tester,
  ) async {
    setViewport(tester);
    await pumpRecords(tester);
    await tester.tap(find.byKey(const Key('add_bible_record_button')));
    await tester.pumpAndSettle();

    final editor = find.byKey(const Key('bible_record_editor'));
    expect(editor, findsOneWidget);
    await tester.drag(find.text('Новая запись'), const Offset(0, 400));
    await tester.pumpAndSettle();
    expect(editor, findsOneWidget);
    expect(find.text('Новая запись'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('system back flushes pending text and closes the editor', (
    WidgetTester tester,
  ) async {
    setViewport(tester);
    await pumpRecords(tester);
    await tester.tap(find.byKey(const Key('add_bible_record_button')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('bible_record_input')),
      'Системная кнопка сохраняет',
    );
    await tester.pump();

    await tester.binding.handlePopRoute();
    await flushFfiAndSettle(tester);

    expect(find.byKey(const Key('bible_record_editor')), findsNothing);
    expect(find.byKey(const Key('records_scroll_view')), findsOneWidget);
    final saved = await tester.runAsync(() => repository.listBibleRecords());
    expect(saved, hasLength(1));
    expect(saved!.single.text, 'Системная кнопка сохраняет');
    expect(find.byKey(const Key('record_card_1')), findsOneWidget);
  });

  testWidgets(
    'editor fits 360 dp at text scale 2.0 with and without keyboard',
    (WidgetTester tester) async {
      setViewport(tester, size: const Size(360, 640));
      await pumpRecords(tester, textScale: 2.0);
      await tester.tap(find.byKey(const Key('add_bible_record_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('bible_record_editor')), findsOneWidget);
      expect(
        find.byKey(const Key('bible_record_save_button')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('bible_record_close_button')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('bible_record_input')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      const keyboard = 220.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('bible_record_save_button')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('bible_record_close_button')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('bible_record_input')).hitTestable(),
        findsOneWidget,
      );
      // I1: the footer collapses while typing with the keyboard open, and the
      // formatting toolbar stays above the keyboard.
      expect(
        find.byKey(const Key('bible_record_bottom_actions')),
        findsNothing,
      );
      expect(
        tester
            .getRect(find.byKey(const Key('bible_record_format_toolbar')))
            .bottom,
        lessThanOrEqualTo(640 - keyboard + 0.5),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
