import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/settings_sheet.dart';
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

  Future<void> settleAutosave(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 600));
    await flushFfiAndSettle(tester);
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
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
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

  TextEditingController bodyController(WidgetTester tester) => tester
      .widget<TextField>(find.byKey(const Key('bible_record_input')))
      .controller!;

  Future<void> typeReference(WidgetTester tester, String reference) async {
    final input = find.byKey(const Key('bible_record_input'));
    await tester.enterText(input, reference);
    await tester.pump();
    // Insertion triggers when the trailing space is typed.
    await tester.enterText(input, '$reference ');
    await flushFfiAndSettle(tester);
  }

  group('AppSettings auto verse text', () {
    test('defaults to on and round-trips through SQLite keys', () {
      const defaults = AppSettings();
      expect(defaults.notebookAutoVerseText, isTrue);

      final off = defaults.copyWith(notebookAutoVerseText: false);
      expect(off.notebookAutoVerseText, isFalse);
      final decoded = AppSettings.fromKeyValueMap(off.toKeyValueMap());
      expect(decoded.notebookAutoVerseText, isFalse);
      expect(decoded, off);
      expect(decoded.hashCode, off.hashCode);

      expect(
        AppSettings.fromKeyValueMap(const <String, String>{})
            .notebookAutoVerseText,
        isTrue,
      );
      expect(
        AppSettings.fromKeyValueMap(const <String, String>{
          'notebook_auto_verse_text': 'true',
        }).notebookAutoVerseText,
        isTrue,
      );
    });

    test('AppSettingsNotifier persists the toggle', () async {
      final notifier = AppSettingsNotifier(repository);
      addTearDown(notifier.dispose);
      await notifier.load();
      expect(notifier.value.notebookAutoVerseText, isTrue);

      await notifier.setNotebookAutoVerseText(false);
      expect(notifier.value.notebookAutoVerseText, isFalse);

      final reloaded = AppSettingsNotifier(repository);
      addTearDown(reloaded.dispose);
      await reloaded.load();
      expect(reloaded.value.notebookAutoVerseText, isFalse);
    });
  });

  group('Notebook auto verse text', () {
    testWidgets('typing a reference inserts verse text and undo restores it', (
      WidgetTester tester,
    ) async {
      await pumpRecords(tester);
      await openNewRecord(tester);

      await typeReference(tester, 'MF 6 33');

      final inserted = 'Матфея 6:33 «Синтетический стих Матфея 6:33.» ';
      expect(bodyController(tester).text, inserted);
      expect(find.text('Текст стиха вставлен'), findsOneWidget);
      final undo = find.byKey(const Key('bible_record_undo_verse_button'));
      expect(undo, findsOneWidget);

      await tester.tap(undo);
      await tester.pumpAndSettle();

      expect(bodyController(tester).text, 'MF 6 33 ');
      expect(bodyController(tester).selection.baseOffset, 8);
      expect(bodyController(tester).text.contains('«'), isFalse);
      expect(find.text('Текст стиха вставлен'), findsNothing);

      await settleAutosave(tester);
      final saved = await tester.runAsync(() => repository.listBibleRecords());
      expect(saved!.single.text, 'Матфея 6:33');
      await tester.tap(find.byKey(const Key('bible_record_close_button')));
      await flushFfiAndSettle(tester);
    });

    testWidgets('a verse range with a dash inserts all verses', (
      WidgetTester tester,
    ) async {
      await pumpRecords(tester);
      await openNewRecord(tester);

      await typeReference(tester, 'MF 1 2-4');

      expect(
        bodyController(tester).text,
        'Матфея 1:2–4 «Стих 2. Стих 3. Стих 4.» ',
      );
      await settleAutosave(tester);
      await tester.tap(find.byKey(const Key('bible_record_close_button')));
      await flushFfiAndSettle(tester);

      final saved = await tester.runAsync(() => repository.listBibleRecords());
      expect(saved!.single.text, 'Матфея 1:2–4 «Стих 2. Стих 3. Стих 4.»');
    });

    testWidgets('editor overflow turns the setting off and back on', (
      WidgetTester tester,
    ) async {
      final notifier = await pumpRecords(tester);
      await openNewRecord(tester);

      final overflow = find.byKey(const Key('bible_record_overflow_button'));
      expect(tester.getSize(overflow).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(overflow).height, greaterThanOrEqualTo(48));
      await tester.tap(overflow);
      await tester.pumpAndSettle();

      final item = find.byKey(const Key('bible_record_auto_verse_text_item'));
      expect(item, findsOneWidget);
      expect(tester.widget<CheckedPopupMenuItem<bool>>(item).checked, isTrue);
      await tester.tap(item);
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);

      expect(notifier.value.notebookAutoVerseText, isFalse);
      final reloaded = AppSettingsNotifier(repository);
      addTearDown(reloaded.dispose);
      await tester.runAsync(() => reloaded.load());
      expect(reloaded.value.notebookAutoVerseText, isFalse);

      await typeReference(tester, 'MF 6 33');
      expect(bodyController(tester).text, 'MF 6 33 ');
      expect(find.text('Текст стиха вставлен'), findsNothing);

      await settleAutosave(tester);
      await tester.tap(find.byKey(const Key('bible_record_close_button')));
      await flushFfiAndSettle(tester);

      // A new record picks up the persisted off state, and turning it back on
      // from the overflow menu restores automatic insertion.
      await openNewRecord(tester);
      await tester.tap(find.byKey(const Key('bible_record_overflow_button')));
      await tester.pumpAndSettle();
      expect(tester.widget<CheckedPopupMenuItem<bool>>(item).checked, isFalse);
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(notifier.value.notebookAutoVerseText, isTrue);

      await typeReference(tester, 'MF 6 33');
      expect(
        bodyController(tester).text,
        'Матфея 6:33 «Синтетический стих Матфея 6:33.» ',
      );
      await settleAutosave(tester);
      await tester.tap(find.byKey(const Key('bible_record_close_button')));
      await flushFfiAndSettle(tester);
    });

    testWidgets('settings switch and editor overflow share one setting', (
      WidgetTester tester,
    ) async {
      setViewport(tester);
      final notifier = AppSettingsNotifier(repository);
      addTearDown(notifier.dispose);
      await tester.runAsync(() => notifier.load());
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('open_settings_for_i2'),
                  onPressed: () => showReaderSettingsSheet(context, notifier),
                  child: const Text('Настройки'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_settings_for_i2')));
      await tester.pumpAndSettle();

      final settingsSwitch = find.byKey(
        const Key('settings_auto_verse_text_switch'),
      );
      await tester.ensureVisible(settingsSwitch);
      await tester.pumpAndSettle();
      expect(find.text('Вставлять текст стиха автоматически'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(settingsSwitch).value, isTrue);

      await tester.tap(settingsSwitch);
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);
      expect(notifier.value.notebookAutoVerseText, isFalse);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      // The editor shows the same value in its overflow menu.
      await pumpRecords(tester, notifier: notifier);
      await tester.tap(find.byKey(const Key('add_bible_record_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('bible_record_overflow_button')));
      await tester.pumpAndSettle();
      final item = find.byKey(const Key('bible_record_auto_verse_text_item'));
      expect(tester.widget<CheckedPopupMenuItem<bool>>(item).checked, isFalse);
      await tester.tap(item);
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);
      expect(notifier.value.notebookAutoVerseText, isTrue);

      final reloaded = AppSettingsNotifier(repository);
      addTearDown(reloaded.dispose);
      await tester.runAsync(() => reloaded.load());
      expect(reloaded.value.notebookAutoVerseText, isTrue);
      await tester.tap(find.byKey(const Key('bible_record_close_button')));
      await flushFfiAndSettle(tester);
    });

    testWidgets('opening an expanded record keeps its text untouched', (
      WidgetTester tester,
    ) async {
      const text = 'Утро\nМатфея 6:33 «Синтетический стих Матфея 6:33.»';
      await tester.runAsync(
        () => repository.addBibleRecord(
          text: text,
          title: 'Утро',
          createdAt: 1000,
          updatedAt: 1000,
        ),
      );
      await pumpRecords(tester);

      await tester.tap(find.byKey(const Key('record_edit_button_1')));
      await tester.pumpAndSettle();

      expect(bodyController(tester).text, text);
      expect('«'.allMatches(bodyController(tester).text).length, 1);
      expect(find.text('Текст стиха вставлен'), findsNothing);
      await tester.tap(find.byKey(const Key('bible_record_close_button')));
      await flushFfiAndSettle(tester);
    });

    testWidgets(
      'typing a space inside an expanded reference adds no duplicate',
      (WidgetTester tester) async {
        await pumpRecords(tester);
        await openNewRecord(tester);
        await typeReference(tester, 'MF 6 33');

        const expanded = 'Матфея 6:33 «Синтетический стих Матфея 6:33.» ';
        expect(bodyController(tester).text, expanded);

        // Type one more space right after the reference, before the quote.
        final spaced = '${expanded.substring(0, 11)} ${expanded.substring(11)}';
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: spaced,
            selection: const TextSelection.collapsed(offset: 12),
          ),
        );
        await flushFfiAndSettle(tester);

        expect(bodyController(tester).text, spaced);
        expect('«'.allMatches(bodyController(tester).text).length, 1);
        await settleAutosave(tester);
        await tester.tap(find.byKey(const Key('bible_record_close_button')));
        await flushFfiAndSettle(tester);

        final saved = await tester.runAsync(
          () => repository.listBibleRecords(),
        );
        expect(saved!.single.text, spaced.trim());
      },
    );

    testWidgets('header and overflow fit 360 dp at text scale 2.0', (
      WidgetTester tester,
    ) async {
      final notifier = await pumpRecords(
        tester,
        size: const Size(360, 800),
        textScale: 2.0,
      );
      await openNewRecord(tester);
      expect(tester.takeException(), isNull);

      final overflow = find.byKey(const Key('bible_record_overflow_button'));
      expect(overflow.hitTestable(), findsOneWidget);
      expect(
        find.byKey(const Key('bible_record_save_button')).hitTestable(),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('bible_record_close_button')).hitTestable(),
        findsOneWidget,
      );

      await tester.tap(overflow);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final item = find.byKey(const Key('bible_record_auto_verse_text_item'));
      expect(item, findsOneWidget);
      await tester.tap(item);
      await tester.pumpAndSettle();
      expect(notifier.value.notebookAutoVerseText, isFalse);

      await typeReference(tester, 'MF 6 33');
      expect(tester.takeException(), isNull);
      expect(bodyController(tester).text, 'MF 6 33 ');
      await settleAutosave(tester);
      await tester.tap(find.byKey(const Key('bible_record_close_button')));
      await flushFfiAndSettle(tester);
    });
  });
}
