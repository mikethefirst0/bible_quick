import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Records which app bar / overflow callbacks fired.
class _Recorder {
  int search = 0;
  int notebook = 0;
  int bookmarks = 0;
  int translation = 0;
  int verseList = 0;
  int memorization = 0;
  int settings = 0;
  int reimport = 0;
  int updates = 0;
  int about = 0;
  final List<ScriptureReference> bookmarked = <ScriptureReference>[];
}

void main() {
  late List<Book> books;

  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  Widget buildScreen(_Recorder recorder) {
    return MaterialApp(
      home: QuickInputScreen(
        books: books,
        onOpenSearch: () => recorder.search++,
        onOpenNotebook: () => recorder.notebook++,
        onOpenBookmarks: () => recorder.bookmarks++,
        onToggleTranslation: () => recorder.translation++,
        onOpenVerseList: () => recorder.verseList++,
        onOpenMemorization: () => recorder.memorization++,
        onOpenSettings: () => recorder.settings++,
        onImportEpub: () => recorder.reimport++,
        onCheckUpdates: () => recorder.updates++,
        onOpenAbout: () => recorder.about++,
        onAddBookmark: (ref) async => recorder.bookmarked.add(ref),
      ),
    );
  }

  Future<void> pumpAt(
    WidgetTester tester,
    _Recorder recorder, {
    Size size = const Size(412, 915),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    if (textScale != 1.0) {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
    }
    addTearDown(tester.view.reset);
    await tester.pumpWidget(buildScreen(recorder));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Finder appBarIconButtons() => find.descendant(
    of: find.byType(AppBar),
    matching: find.byType(IconButton),
  );

  testWidgets('D4: phone app bar shows only search and records', (
    tester,
  ) async {
    final recorder = _Recorder();
    await pumpAt(tester, recorder);

    final appBar = find.byType(AppBar);
    expect(appBar, findsOneWidget);

    // Visible: search, records (notebook) and the overflow trigger.
    expect(find.byKey(const Key('open_search_button')), findsOneWidget);
    expect(find.byKey(const Key('open_notebook_button')), findsOneWidget);
    expect(find.byKey(const Key('app_more_menu')), findsOneWidget);

    // Moved into the overflow menu: bookmark actions and import fallback.
    expect(find.byKey(const Key('open_bookmarks_button')), findsNothing);
    expect(find.byKey(const Key('quick_add_bookmark_button')), findsNothing);
    expect(find.byKey(const Key('reimport_epub_button')), findsNothing);

    // Exactly three icons: search, records and the popup trigger. None of
    // them is disabled.
    final buttons = tester.widgetList<IconButton>(appBarIconButtons());
    expect(buttons.length, 3);
    expect(buttons.where((b) => b.onPressed == null), isEmpty);

    // Tooltips name the two destinations (records opens the records tab).
    expect(find.byTooltip('Поиск'), findsOneWidget);
    expect(find.byTooltip('Записи'), findsOneWidget);

    // Both are comfortable touch targets.
    for (final key in const <Key>[
      Key('open_search_button'),
      Key('open_notebook_button'),
      Key('app_more_menu'),
    ]) {
      final size = tester.getSize(find.byKey(key));
      expect(size.width, greaterThanOrEqualTo(48.0), reason: '$key width');
      expect(size.height, greaterThanOrEqualTo(48.0), reason: '$key height');
    }

    await tester.tap(find.byKey(const Key('open_search_button')));
    await tester.pump();
    expect(recorder.search, 1);

    await tester.tap(find.byKey(const Key('open_notebook_button')));
    await tester.pump();
    expect(recorder.notebook, 1);
    expect(recorder.bookmarks, 0);
  });

  testWidgets('D4: overflow menu holds the rest and never a disabled entry', (
    tester,
  ) async {
    final recorder = _Recorder();
    await pumpAt(tester, recorder);

    await tester.tap(find.byKey(const Key('app_more_menu')));
    await tester.pumpAndSettle();

    // Idle: no chapter typed yet, so "add bookmark" is absent entirely
    // instead of being rendered as a greyed-out row.
    expect(find.byKey(const Key('menu_item_add_bookmark')), findsNothing);
    expect(find.byKey(const Key('menu_item_bookmarks')), findsOneWidget);
    expect(find.byKey(const Key('menu_item_translation')), findsOneWidget);
    expect(find.byKey(const Key('menu_item_verse_list')), findsOneWidget);
    expect(find.byKey(const Key('menu_item_memorization')), findsOneWidget);
    expect(find.byKey(const Key('menu_item_settings')), findsOneWidget);
    expect(find.byKey(const Key('menu_item_reimport')), findsOneWidget);
    expect(find.byKey(const Key('menu_item_check_updates')), findsOneWidget);
    expect(find.byKey(const Key('menu_item_about')), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is PopupMenuItem && !w.enabled),
      findsNothing,
      reason: 'The overflow menu must not contain disabled entries',
    );

    await tester.tap(find.byKey(const Key('menu_item_bookmarks')));
    await tester.pumpAndSettle();
    expect(recorder.bookmarks, 1);

    // Type М Ф 6 : 3 3 -> bookmark entry appears in the overflow menu.
    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('code_key_Ф')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('num_key_6')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('num_colon_key')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('num_key_3')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('num_key_3')));
    await tester.pump();

    // Still only search, records and the overflow trigger in the bar.
    expect(tester.widgetList<IconButton>(appBarIconButtons()).length, 3);

    await tester.tap(find.byKey(const Key('app_more_menu')));
    await tester.pumpAndSettle();
    final addBookmark = find.byKey(const Key('menu_item_add_bookmark'));
    expect(addBookmark, findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is PopupMenuItem && !w.enabled),
      findsNothing,
    );

    await tester.tap(addBookmark);
    await tester.pumpAndSettle();

    expect(recorder.bookmarked.length, 1);
    expect(recorder.bookmarked.single.book.id, 40);
    expect(recorder.bookmarked.single.chapter, 6);
    expect(recorder.bookmarked.single.verse, 33);
    expect(find.text('Закладка добавлена: Мф 6:33'), findsOneWidget);
  });

  testWidgets('D4: every overflow entry still triggers its action', (
    tester,
  ) async {
    final recorder = _Recorder();
    await pumpAt(tester, recorder);

    Future<void> tapMenu(Key key) async {
      await tester.tap(find.byKey(const Key('app_more_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
    }

    await tapMenu(const Key('menu_item_translation'));
    expect(recorder.translation, 1);

    await tapMenu(const Key('menu_item_verse_list'));
    expect(recorder.verseList, 1);

    await tapMenu(const Key('menu_item_memorization'));
    expect(recorder.memorization, 1);

    await tapMenu(const Key('menu_item_settings'));
    expect(recorder.settings, 1);

    await tapMenu(const Key('menu_item_reimport'));
    expect(recorder.reimport, 1);

    await tapMenu(const Key('menu_item_check_updates'));
    expect(recorder.updates, 1);

    await tapMenu(const Key('menu_item_about'));
    expect(recorder.about, 1);
  });

  testWidgets('D4: compact phone at 2x text scale keeps the bar clean', (
    tester,
  ) async {
    final recorder = _Recorder();
    await pumpAt(tester, recorder, size: const Size(360, 640), textScale: 2.0);
    expect(tester.takeException(), isNull);

    final appBar = tester.getRect(find.byType(AppBar));
    expect(appBar.height, greaterThanOrEqualTo(48));
    expect(find.byKey(const Key('open_search_button')), findsOneWidget);
    expect(find.byKey(const Key('open_notebook_button')), findsOneWidget);
    expect(find.byKey(const Key('app_more_menu')), findsOneWidget);
    final buttons = tester.widgetList<IconButton>(appBarIconButtons());
    expect(buttons.length, 3);
    expect(buttons.where((b) => b.onPressed == null), isEmpty);

    // The bar leaves the title room: it stays inside the bar's bounds.
    final title = tester.getRect(
      find.byKey(const Key('app_title_translation')),
    );
    expect(title.right, lessThanOrEqualTo(appBar.right));
    expect(title.left, greaterThanOrEqualTo(appBar.left));

    await tester.tap(find.byKey(const Key('app_more_menu')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('D4: desktop app bar hides bookmark until a chapter is typed', (
    tester,
  ) async {
    final recorder = _Recorder();
    await pumpAt(tester, recorder, size: const Size(1280, 900));

    // Desktop workspace is active: the bar must not carry a disabled icon.
    expect(find.byKey(const Key('desktop_navigation_rail')), findsOneWidget);
    expect(find.byKey(const Key('quick_add_bookmark_button')), findsNothing);
    for (final button in tester.widgetList<IconButton>(appBarIconButtons())) {
      expect(button.onPressed, isNotNull);
    }

    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('code_key_Ф')));
    await tester.pump();
    // Book picked, chapter not typed yet: still no disabled bookmark icon.
    expect(find.byKey(const Key('quick_add_bookmark_button')), findsNothing);

    await tester.tap(find.byKey(const Key('num_key_6')));
    await tester.pump();

    final add = find.byKey(const Key('quick_add_bookmark_button'));
    expect(add, findsOneWidget);
    expect(
      tester.widget<IconButton>(add).onPressed,
      isNotNull,
      reason: 'The bookmark action is only shown when it can run',
    );
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(recorder.bookmarked.length, 1);
    expect(recorder.bookmarked.single.book.id, 40);
    expect(recorder.bookmarked.single.chapter, 6);
    expect(tester.takeException(), isNull);
  });
}
