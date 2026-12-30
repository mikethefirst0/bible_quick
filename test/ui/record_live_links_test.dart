import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/settings_sheet.dart';
import 'package:bib_go/ui/widgets/scripture_link_editing_controller.dart';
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
      for (var v = 2; v <= 4; v++) {
        await txn.insert(
          BibleDatabase.versesTable,
          Verse(bookId: 40, chapter: 1, verse: v, text: 'Стих $v.').toMap(),
        );
      }
    });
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

  Future<AppSettingsNotifier> pumpRecords(
    WidgetTester tester, {
    Size size = const Size(412, 915),
    double textScale = 1.0,
    AppSettingsNotifier? notifier,
  }) async {
    setViewport(tester, size: size);
    final effective = notifier ?? AppSettingsNotifier(repository);
    if (notifier == null) {
      addTearDown(effective.dispose);
      await tester.runAsync(() => effective.load());
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.goldLightTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: BookmarksScreen(
          repository: repository,
          books: allBooks,
          settingsNotifier: effective,
          initialTabIndex: 2,
        ),
      ),
    );
    await flushFfiAndSettle(tester);
    return effective;
  }

  Future<void> openNewRecord(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('add_bible_record_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('bible_record_editor')), findsOneWidget);
  }

  ScriptureLinkEditingController bodyController(WidgetTester tester) =>
      tester
              .widget<TextField>(find.byKey(const Key('bible_record_input')))
              .controller!
          as ScriptureLinkEditingController;

  Finder editableFinder() => find.descendant(
    of: find.byKey(const Key('bible_record_input')),
    matching: find.byType(EditableText),
  );

  /// Global point in the middle of the character at [offset] of the text.
  Offset caretPoint(WidgetTester tester, int offset) {
    final render = tester
        .state<EditableTextState>(editableFinder())
        .renderEditable;
    final rect = render.getLocalRectForCaret(TextPosition(offset: offset));
    return render.localToGlobal(rect.center);
  }

  /// Link spans (accent colour + accent underline) built by [controller].
  List<TextSpan> linkSpansIn(
    WidgetTester tester,
    ScriptureLinkEditingController controller,
  ) {
    final primary = Theme.of(
      tester.element(editableFinder()),
    ).colorScheme.primary;
    final span = controller.buildTextSpan(
      context: tester.element(editableFinder()),
      style: const TextStyle(fontSize: 16),
      withComposing: false,
    );
    return span.children
            ?.whereType<TextSpan>()
            .where(
              (child) =>
                  child.style?.color == primary &&
                  child.style?.decoration == TextDecoration.underline &&
                  child.style?.decorationColor == primary,
            )
            .toList() ??
        const <TextSpan>[];
  }

  Future<void> openSettings(
    WidgetTester tester,
    AppSettingsNotifier notifier,
  ) async {
    setViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.goldLightTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const Key('open_settings_for_i3'),
                onPressed: () => showReaderSettingsSheet(context, notifier),
                child: const Text('Настройки'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_settings_for_i3')));
    await tester.pumpAndSettle();
  }

  group('AppSettings live links', () {
    test('defaults to on and round-trips through SQLite keys', () {
      const defaults = AppSettings();
      expect(defaults.notebookLiveLinks, isTrue);

      final off = defaults.copyWith(notebookLiveLinks: false);
      expect(off.notebookLiveLinks, isFalse);
      final decoded = AppSettings.fromKeyValueMap(off.toKeyValueMap());
      expect(decoded.notebookLiveLinks, isFalse);
      expect(decoded, off);
      expect(decoded.hashCode, off.hashCode);
      expect(off.copyWith(notebookLiveLinks: true), defaults);

      expect(
        AppSettings.fromKeyValueMap(const <String, String>{})
            .notebookLiveLinks,
        isTrue,
      );
      expect(
        AppSettings.fromKeyValueMap(const <String, String>{
          'notebook_live_links': 'false',
        }).notebookLiveLinks,
        isFalse,
      );
      expect(off.toKeyValueMap()['notebook_live_links'], 'false');
    });

    test('AppSettingsNotifier persists the toggle', () async {
      final notifier = AppSettingsNotifier(repository);
      addTearDown(notifier.dispose);
      await notifier.load();
      expect(notifier.value.notebookLiveLinks, isTrue);

      await notifier.setNotebookLiveLinks(false);
      expect(notifier.value.notebookLiveLinks, isFalse);

      final reloaded = AppSettingsNotifier(repository);
      addTearDown(reloaded.dispose);
      await reloaded.load();
      expect(reloaded.value.notebookLiveLinks, isFalse);

      await reloaded.setNotebookLiveLinks(true);
      expect(reloaded.value.notebookLiveLinks, isTrue);
    });
  });

  group('ScriptureLinkEditingController spans', () {
    Future<BuildContext> pumpContext(WidgetTester tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: Builder(
            builder: (ctx) {
              context = ctx;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return context;
    }

    testWidgets('paints a recognised reference with accent colour and '
        'underline, keeping raw text and glyph advances', (
      WidgetTester tester,
    ) async {
      final context = await pumpContext(tester);
      final theme = Theme.of(context);
      final controller = ScriptureLinkEditingController(
        text: 'Утром читай MF 6 33.',
        books: allBooks,
      );
      addTearDown(controller.dispose);

      final span = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontSize: 16),
        withComposing: false,
      );

      // The raw text is never rewritten by the controller.
      expect(span.toPlainText(), 'Утром читай MF 6 33.');
      final links = span.children!
          .whereType<TextSpan>()
          .where((child) => child.style?.color == theme.colorScheme.primary)
          .toList();
      expect(links, hasLength(1));
      final link = links.single;
      expect(link.text, 'MF 6 33');
      expect(link.style?.color, theme.colorScheme.primary);
      expect(link.style?.decoration, TextDecoration.underline);
      expect(link.style?.decorationColor, theme.colorScheme.primary);
      // Weight is untouched so glyph advances stay the same while typing,
      // and editable text spans never carry recognizers (Flutter assert).
      expect(link.style?.fontWeight, isNull);
      expect(link.recognizer, isNull);
      expect(controller.text, 'Утром читай MF 6 33.');
    });

    testWidgets('paints a reference range as one link', (
      WidgetTester tester,
    ) async {
      final context = await pumpContext(tester);
      final primary = Theme.of(context).colorScheme.primary;
      final controller = ScriptureLinkEditingController(
        text: 'Прочитай MF 1 2-4 утром.',
        books: allBooks,
      );
      addTearDown(controller.dispose);

      final span = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontSize: 16),
        withComposing: false,
      );
      expect(span.toPlainText(), 'Прочитай MF 1 2-4 утром.');
      final links = span.children!
          .whereType<TextSpan>()
          .where((child) => child.style?.color == primary)
          .toList();
      expect(links, hasLength(1));
      expect(links.single.text, 'MF 1 2-4');
    });

    testWidgets('liveLinks off falls back to the default plain spans', (
      WidgetTester tester,
    ) async {
      final context = await pumpContext(tester);
      var notified = 0;
      final controller = ScriptureLinkEditingController(
        text: 'MF 6 33',
        books: allBooks,
        liveLinks: false,
      );
      addTearDown(controller.dispose);
      controller.addListener(() => notified++);

      final offSpan = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontSize: 16),
        withComposing: false,
      );
      expect(offSpan.text, 'MF 6 33');
      expect(offSpan.children, isNull);

      controller.liveLinks = true;
      controller.refreshLinks();
      expect(notified, 1);
      final onSpan = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontSize: 16),
        withComposing: false,
      );
      final links = onSpan.children!
          .whereType<TextSpan>()
          .where(
            (child) =>
                child.style?.color == Theme.of(context).colorScheme.primary,
          )
          .toList();
      expect(links, hasLength(1));
      expect(links.single.text, 'MF 6 33');

      controller.liveLinks = false;
      controller.refreshLinks();
      expect(notified, 2);
      final offAgain = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontSize: 16),
        withComposing: false,
      );
      expect(offAgain.children, isNull);
    });

    testWidgets('a reference being composed stays plain until committed', (
      WidgetTester tester,
    ) async {
      final context = await pumpContext(tester);
      final primary = Theme.of(context).colorScheme.primary;
      final controller = ScriptureLinkEditingController(
        text: 'MF 6 33',
        books: allBooks,
      );
      addTearDown(controller.dispose);
      controller.value = const TextEditingValue(
        text: 'MF 6 33',
        selection: TextSelection.collapsed(offset: 7),
        composing: TextRange(start: 0, end: 7),
      );

      final composingSpan = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontSize: 16),
        withComposing: true,
      );
      expect(composingSpan.toPlainText(), 'MF 6 33');
      expect(
        composingSpan.children!
            .whereType<TextSpan>()
            .where((child) => child.style?.color == primary),
        isEmpty,
      );
      // The whole reference carries only the platform composing underline.
      final platformRun = composingSpan.children!
          .whereType<TextSpan>()
          .singleWhere(
            (child) => child.style?.decoration == TextDecoration.underline,
          );
      expect(platformRun.text, 'MF 6 33');
      expect(platformRun.style?.decorationColor, isNull);
      expect(controller.text, 'MF 6 33');

      // Committed text becomes a link again.
      controller.value = const TextEditingValue(
        text: 'MF 6 33',
        selection: TextSelection.collapsed(offset: 7),
      );
      final committed = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontSize: 16),
        withComposing: true,
      );
      final links = committed.children!
          .whereType<TextSpan>()
          .where((child) => child.style?.color == primary)
          .toList();
      expect(links, hasLength(1));
      expect(links.single.text, 'MF 6 33');
    });

    testWidgets('a reference partly overlapped by composing stays plain', (
      WidgetTester tester,
    ) async {
      final context = await pumpContext(tester);
      final primary = Theme.of(context).colorScheme.primary;
      final controller = ScriptureLinkEditingController(
        text: 'Утром MF 6 33.',
        books: allBooks,
      );
      addTearDown(controller.dispose);
      controller.value = const TextEditingValue(
        text: 'Утром MF 6 33.',
        selection: TextSelection.collapsed(offset: 8),
        composing: TextRange(start: 6, end: 8),
      );

      final span = controller.buildTextSpan(
        context: context,
        style: const TextStyle(fontSize: 16),
        withComposing: true,
      );
      expect(span.toPlainText(), 'Утром MF 6 33.');
      expect(
        span.children!
            .whereType<TextSpan>()
            .where((child) => child.style?.color == primary),
        isEmpty,
      );
    });
  });

  group('Notebook live links', () {
    testWidgets(
      'typing a reference makes it tappable at once and the reader opens it',
      (WidgetTester tester) async {
        final notifier = await pumpRecords(tester);
        await openNewRecord(tester);

        const typed = 'Утром читай MF 6 33.';
        final input = find.byKey(const Key('bible_record_input'));
        // One editing change: no auto verse text is inserted, the raw
        // reference stays exactly as typed.
        await tester.enterText(input, typed);
        await tester.pump();
        await flushFfiAndSettle(tester);

        final controller = bodyController(tester);
        expect(controller.text, typed);
        final links = linkSpansIn(tester, controller);
        expect(links, hasLength(1));
        expect(links.single.text, 'MF 6 33');

        // A tap on empty space below the text is not a link tap.
        final linkPoint = caretPoint(tester, 16);
        await tester.tapAt(linkPoint + const Offset(0, 40));
        await tester.pump();
        await flushFfiAndSettle(tester);
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(ReaderScreen), findsNothing);
        expect(find.byKey(const Key('bible_record_editor')), findsOneWidget);

        // Tap the middle of the reference inside the field.
        await tester.tapAt(linkPoint);
        await tester.pump();
        await flushFfiAndSettle(tester);
        await tester.pump(const Duration(milliseconds: 350));
        await flushFfiAndSettle(tester);

        expect(find.byType(ReaderScreen), findsOneWidget);
        expect(find.byKey(const Key('verse_tile_33')), findsOneWidget);
        expect(
          find.textContaining('Синтетический стих Матфея 6:33.'),
          findsOneWidget,
        );
        // The pending edit was saved before the reader opened.
        final saved = await tester.runAsync(() => repository.listBibleRecords());
        expect(saved, hasLength(1));
        expect(saved!.single.text, 'Утром читай Матфея 6:33.');
        // Raw text is untouched and the caret sits inside the tapped link.
        expect(controller.text, typed);
        expect(controller.selection.isCollapsed, isTrue);
        expect(controller.selection.baseOffset, inInclusiveRange(12, 19));

        // Back to the editor: it is still open and accepts more typing.
        await tester.pageBack();
        await tester.pumpAndSettle();
        await flushFfiAndSettle(tester);
        expect(find.byType(ReaderScreen), findsNothing);
        expect(find.byKey(const Key('bible_record_editor')), findsOneWidget);
        expect(controller.text, typed);

        const edited = '$typed Аминь';
        await tester.enterText(input, edited);
        await tester.pump();
        expect(controller.text, edited);
        expect(controller.selection.baseOffset, edited.length);
        expect(linkSpansIn(tester, controller), hasLength(1));

        await tester.tap(find.byKey(const Key('bible_record_close_button')));
        await flushFfiAndSettle(tester);
        expect(notifier.value.notebookLiveLinks, isTrue);
        final updated = await tester
            .runAsync(() => repository.listBibleRecords());
        expect(updated!.single.text, 'Утром читай Матфея 6:33. Аминь');
      },
    );

    testWidgets(
      'turning live links off removes links in the editor and cards, '
      'turning them on restores them',
      (WidgetTester tester) async {
        final notifier = await pumpRecords(tester);
        await tester.runAsync(() => notifier.setNotebookLiveLinks(false));
        await tester.pumpAndSettle();
        await openNewRecord(tester);

        const typed = 'Утром читай MF 6 33.';
        final input = find.byKey(const Key('bible_record_input'));
        await tester.enterText(input, typed);
        await tester.pump();
        final controller = bodyController(tester);
        expect(controller.liveLinks, isFalse);
        expect(linkSpansIn(tester, controller), isEmpty);
        final plainSpan = controller.buildTextSpan(
          context: tester.element(editableFinder()),
          style: const TextStyle(fontSize: 16),
          withComposing: false,
        );
        expect(plainSpan.text, typed);
        expect(plainSpan.children, isNull);

        // Tapping the reference does not navigate anywhere.
        await tester.tapAt(caretPoint(tester, 16));
        await tester.pump();
        await flushFfiAndSettle(tester);
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byType(ReaderScreen), findsNothing);
        expect(find.byKey(const Key('bible_record_editor')), findsOneWidget);

        // Turning the setting on while editing revives the link at once.
        await tester.runAsync(() => notifier.setNotebookLiveLinks(true));
        await tester.pump();
        expect(controller.liveLinks, isTrue);
        expect(linkSpansIn(tester, controller), hasLength(1));

        // Turning it off again removes the link at once.
        await tester.runAsync(() => notifier.setNotebookLiveLinks(false));
        await tester.pump();
        expect(controller.liveLinks, isFalse);
        expect(linkSpansIn(tester, controller), isEmpty);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('bible_record_close_button')));
        await flushFfiAndSettle(tester);

        expect(find.byKey(const Key('record_card_1')), findsOneWidget);
        expect(find.byKey(const Key('record_ref_1_40_6_33_0')), findsNothing);
        expect(find.textContaining('Матфея 6:33'), findsWidgets);

        // Turning the setting on in the list makes the card link tappable.
        await tester.runAsync(() => notifier.setNotebookLiveLinks(true));
        await tester.pumpAndSettle();
        final cardLink = find.byKey(const Key('record_ref_1_40_6_33_0'));
        expect(cardLink, findsOneWidget);
        await tester.tap(cardLink);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await flushFfiAndSettle(tester);
        expect(find.byType(ReaderScreen), findsOneWidget);
        expect(find.byKey(const Key('verse_tile_33')), findsOneWidget);
      },
    );

    testWidgets('settings switch turns live links off and persists', (
      WidgetTester tester,
    ) async {
      final notifier = AppSettingsNotifier(repository);
      addTearDown(notifier.dispose);
      await tester.runAsync(() => notifier.load());
      await openSettings(tester, notifier);

      final settingsSwitch = find.byKey(
        const Key('settings_live_links_switch'),
      );
      await tester.ensureVisible(settingsSwitch);
      await tester.pumpAndSettle();
      expect(find.text('Ссылки на стихи в записях'), findsOneWidget);
      expect(
        find.text('Стих в записи нажимается и сразу открывает читалку'),
        findsOneWidget,
      );
      expect(tester.widget<SwitchListTile>(settingsSwitch).value, isTrue);

      await tester.tap(settingsSwitch);
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);
      expect(notifier.value.notebookLiveLinks, isFalse);

      final reloaded = AppSettingsNotifier(repository);
      addTearDown(reloaded.dispose);
      await tester.runAsync(() => reloaded.load());
      expect(reloaded.value.notebookLiveLinks, isFalse);

      // The same switch turns it back on.
      await tester.tap(settingsSwitch);
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);
      expect(notifier.value.notebookLiveLinks, isTrue);
      final reloadedOn = AppSettingsNotifier(repository);
      addTearDown(reloadedOn.dispose);
      await tester.runAsync(() => reloadedOn.load());
      expect(reloadedOn.value.notebookLiveLinks, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('live links stay overflow-free at 360 dp and text scale 2.0', (
      WidgetTester tester,
    ) async {
      await pumpRecords(tester, size: const Size(360, 740), textScale: 2.0);
      await openNewRecord(tester);

      final input = find.byKey(const Key('bible_record_input'));
      await tester.enterText(input, 'Утром читай MF 6 33.');
      await tester.pump();
      expect(tester.takeException(), isNull);
      final controller = bodyController(tester);
      expect(linkSpansIn(tester, controller), hasLength(1));

      await tester.tap(find.byKey(const Key('bible_record_close_button')));
      await flushFfiAndSettle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('record_ref_1_40_6_33_0')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
