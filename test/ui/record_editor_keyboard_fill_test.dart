import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// I1: with the system keyboard open the record editor fills the whole screen
/// between the top safe area and the keyboard. List chrome (app bar, tabs) is
/// hidden, the folder/tags/actions row collapses while typing in the body and
/// the formatting toolbar sticks right above the keyboard.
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

  void setViewport(WidgetTester tester, Size size) {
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

  Future<void> openNewRecord(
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
    await tester.tap(find.byKey(const Key('add_bible_record_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bible_record_editor')), findsOneWidget);
  }

  Future<void> setKeyboard(WidgetTester tester, double height) async {
    if (height <= 0) {
      tester.view.resetViewInsets();
    } else {
      tester.view.viewInsets = FakeViewPadding(bottom: height);
    }
    await tester.pumpAndSettle();
  }

  testWidgets(
    '360x640 with a 300 dp keyboard: editor fills the screen, text area >= 50%',
    (WidgetTester tester) async {
      const viewport = Size(360, 640);
      const keyboard = 300.0;
      const remaining = 640.0 - keyboard;
      setViewport(tester, viewport);
      await openNewRecord(tester);

      // List chrome is gone: the editor owns the whole route.
      expect(find.byKey(const Key('records_tab_bar')), findsNothing);
      expect(find.byKey(const Key('tab_records')), findsNothing);
      expect(find.text('Закладки и заметки'), findsNothing);
      final editor = find.byKey(const Key('bible_record_editor'));
      expect(tester.getRect(editor).top, closeTo(0, 0.5));
      expect(tester.getRect(editor).bottom, closeTo(640, 0.5));

      final inputBefore = tester.getRect(
        find.byKey(const Key('bible_record_input')),
      );
      expect(
        find.byKey(const Key('bible_record_bottom_actions')).hitTestable(),
        findsOneWidget,
      );

      await setKeyboard(tester, keyboard);

      // Everything sits between the top of the screen and the keyboard.
      final editorRect = tester.getRect(editor);
      expect(editorRect.top, closeTo(0, 0.5));
      expect(editorRect.bottom, lessThanOrEqualTo(remaining + 0.5));
      expect(editorRect.height, greaterThanOrEqualTo(remaining * 0.5));
      expect(editorRect.height, closeTo(remaining, 0.5));

      // The text area takes at least half of the remaining viewport.
      final input = find.byKey(const Key('bible_record_input'));
      expect(input.hitTestable(), findsOneWidget);
      final inputRect = tester.getRect(input);
      expect(inputRect.height, greaterThanOrEqualTo(remaining * 0.5));

      // The folder/tags/actions row and tag chips are collapsed while typing.
      expect(
        find.byKey(const Key('bible_record_bottom_actions')),
        findsNothing,
      );
      expect(find.byKey(const Key('bible_record_folder_input')), findsNothing);
      expect(find.byKey(const Key('bible_record_tags_input')), findsNothing);
      expect(find.byKey(const Key('bible_record_tag_chips')), findsNothing);

      // The formatting toolbar sticks right above the keyboard.
      final toolbar = find.byKey(const Key('bible_record_format_toolbar'));
      expect(toolbar.hitTestable(), findsOneWidget);
      final toolbarRect = tester.getRect(toolbar);
      expect(toolbarRect.bottom, lessThanOrEqualTo(remaining + 0.5));
      expect(toolbarRect.top, greaterThanOrEqualTo(inputRect.bottom - 0.5));
      expect(
        find.byKey(const Key('record_format_bold')).hitTestable(),
        findsOneWidget,
      );

      // Header controls stay reachable at the top.
      final closeButton = find.byKey(const Key('bible_record_close_button'));
      final saveButton = find.byKey(const Key('bible_record_save_button'));
      expect(closeButton.hitTestable(), findsOneWidget);
      expect(saveButton.hitTestable(), findsOneWidget);
      expect(tester.getRect(closeButton).top, lessThan(editorRect.top + 30));
      expect(
        tester.getRect(saveButton).bottom,
        lessThanOrEqualTo(editorRect.top + 80),
      );
      expect(tester.takeException(), isNull);

      // Hiding the keyboard brings the footer back and restores the layout.
      await setKeyboard(tester, 0);
      expect(
        find.byKey(const Key('bible_record_bottom_actions')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('bible_record_folder_input')),
        findsOneWidget,
      );
      expect(tester.getRect(editor).bottom, closeTo(640, 0.5));
      expect(tester.getRect(input).height, closeTo(inputBefore.height, 0.5));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '412x915 with a 320 dp keyboard: editor fills the remaining viewport',
    (WidgetTester tester) async {
      const viewport = Size(412, 915);
      const keyboard = 320.0;
      const remaining = 915.0 - keyboard;
      setViewport(tester, viewport);
      await openNewRecord(tester);
      await setKeyboard(tester, keyboard);

      final editor = find.byKey(const Key('bible_record_editor'));
      final editorRect = tester.getRect(editor);
      expect(editorRect.top, closeTo(0, 0.5));
      expect(editorRect.bottom, lessThanOrEqualTo(remaining + 0.5));
      expect(editorRect.height, greaterThanOrEqualTo(remaining * 0.5));

      final input = find.byKey(const Key('bible_record_input'));
      final inputRect = tester.getRect(input);
      expect(input.hitTestable(), findsOneWidget);
      expect(inputRect.height, greaterThanOrEqualTo(remaining * 0.5));
      expect(
        find.byKey(const Key('bible_record_bottom_actions')),
        findsNothing,
      );

      final toolbar = find.byKey(const Key('bible_record_format_toolbar'));
      expect(
        tester.getRect(toolbar).bottom,
        lessThanOrEqualTo(remaining + 0.5),
      );
      expect(
        tester.getRect(toolbar).top,
        greaterThanOrEqualTo(inputRect.bottom - 0.5),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'focus in the folder field keeps the footer visible above the keyboard',
    (WidgetTester tester) async {
      const viewport = Size(360, 640);
      const keyboard = 300.0;
      const remaining = 640.0 - keyboard;
      setViewport(tester, viewport);
      await openNewRecord(tester);

      // Typing into the body with the keyboard open collapses the footer…
      await setKeyboard(tester, keyboard);
      expect(
        find.byKey(const Key('bible_record_bottom_actions')),
        findsNothing,
      );

      // …hiding the keyboard shows it again, and the folder field can be
      // focused.
      await setKeyboard(tester, 0);
      final folder = find.byKey(const Key('bible_record_folder_input'));
      expect(folder.hitTestable(), findsOneWidget);
      await tester.tap(folder);
      await tester.pumpAndSettle();

      // Opening the keyboard for the folder field keeps the row on screen
      // above the keyboard instead of collapsing it.
      await setKeyboard(tester, keyboard);
      expect(
        find.byKey(const Key('bible_record_bottom_actions')).hitTestable(),
        findsOneWidget,
      );
      expect(folder.hitTestable(), findsOneWidget);
      expect(tester.getRect(folder).bottom, lessThanOrEqualTo(remaining + 0.5));
      expect(
        tester.getRect(find.byKey(const Key('bible_record_tags_input'))).bottom,
        lessThanOrEqualTo(remaining + 0.5),
      );
      expect(
        find.byKey(const Key('bible_record_input')).hitTestable(),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // Moving the cursor back into the body collapses the footer again.
      await tester.tap(find.byKey(const Key('bible_record_input')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('bible_record_bottom_actions')),
        findsNothing,
      );
      expect(
        tester
            .getRect(find.byKey(const Key('bible_record_format_toolbar')))
            .bottom,
        lessThanOrEqualTo(remaining + 0.5),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '360 dp at text scale 2.0 with keyboard: no overflow, text area usable',
    (WidgetTester tester) async {
      const viewport = Size(360, 640);
      const keyboard = 300.0;
      const remaining = 640.0 - keyboard;
      setViewport(tester, viewport);
      await openNewRecord(tester, textScale: 2.0);
      await setKeyboard(tester, keyboard);

      expect(find.byKey(const Key('bible_record_editor')), findsOneWidget);
      expect(
        find.byKey(const Key('bible_record_save_button')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('bible_record_close_button')).hitTestable(),
        findsOneWidget,
      );
      final input = find.byKey(const Key('bible_record_input'));
      expect(input.hitTestable(), findsOneWidget);
      expect(
        find.byKey(const Key('bible_record_bottom_actions')),
        findsNothing,
      );
      expect(
        tester
            .getRect(find.byKey(const Key('bible_record_format_toolbar')))
            .bottom,
        lessThanOrEqualTo(remaining + 0.5),
      );
      expect(tester.getRect(input).height, greaterThan(remaining * 0.5));
      expect(tester.takeException(), isNull);
    },
  );
}
