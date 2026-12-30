import 'dart:async';
import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/fast_page_route.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/widgets/book_grid_keypad.dart';
import 'package:bib_go/ui/widgets/book_number_keypad.dart';
import 'package:bib_go/ui/widgets/numeric_keypad.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const Book _matthew = Book(
  id: 40,
  code: 'МФ',
  name: 'Матфея',
  chapters: 28,
  abbr: 'Мф',
);

const List<Verse> _seedVerses = <Verse>[
  Verse(
    bookId: 40,
    chapter: 6,
    verse: 31,
    text:
        'Утренний свет наполняет комнату, и на странице становится просторно.',
  ),
  Verse(
    bookId: 40,
    chapter: 6,
    verse: 32,
    text: 'Небольшие шаги каждый день складываются в длинный и надёжный путь.',
  ),
  Verse(
    bookId: 40,
    chapter: 6,
    verse: 33,
    text: 'Кто ищет мудрости, тот находит её в тишине и внимательном чтении.',
  ),
  Verse(
    bookId: 40,
    chapter: 6,
    verse: 34,
    text: 'Завтрашние заботы оставь до утра: у каждого дня свой собственный свет.',
  ),
];

const int _seedTimestampMs = 43200000;

/// Collects every semantics node below [root] that a screen reader can act on:
/// buttons, text fields and anything exposing a tap action.
List<SemanticsData> _interactiveSemantics(WidgetTester tester, Finder root) {
  final result = <SemanticsData>[];
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    final flags = data.flagsCollection;
    if (flags.isButton ||
        flags.isTextField ||
        data.hasAction(SemanticsAction.tap)) {
      result.add(data);
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(tester.getSemantics(root));
  return result;
}

String _announced(SemanticsData data) => '${data.label} ${data.tooltip}'.trim();

void _expectAllInteractiveLabeled(List<SemanticsData> nodes, String screen) {
  for (final data in nodes) {
    expect(
      _announced(data),
      isNotEmpty,
      reason: '$screen has an unlabeled interactive semantics node',
    );
  }
}

void _expectUniqueLabels(List<SemanticsData> nodes, String screen) {
  final seen = <String, int>{};
  for (final data in nodes) {
    final label = data.label.trim();
    if (label.isEmpty) continue;
    seen[label] = (seen[label] ?? 0) + 1;
  }
  final duplicates = seen.entries
      .where((entry) => entry.value > 1)
      .map((entry) => '${entry.key} x${entry.value}')
      .toList();
  expect(duplicates, isEmpty, reason: '$screen repeats semantics nodes');
}

/// Value keys of the currently focused widget, nearest first.
List<String> _focusedKeys() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return <String>['?'];
  final keys = <String>[];
  final own = context.widget.key;
  if (own is ValueKey<String>) keys.add(own.value);
  context.visitAncestorElements((element) {
    final key = element.widget.key;
    if (key is ValueKey<String>) keys.add(key.value);
    return keys.length < 3;
  });
  return keys;
}

Future<List<String>> _tabOrder(WidgetTester tester, int count) async {
  final order = <String>[];
  for (var i = 0; i < count; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump(const Duration(milliseconds: 400));
    order.add(_focusedKeys().first);
  }
  return order;
}

String _labelOf(WidgetTester tester, String key) =>
    tester.getSemantics(find.byKey(Key(key))).getSemanticsData().label;

void _setPhoneViewport(WidgetTester tester, {double textScale = 2.0}) {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late List<Book> catalog;
  setUpAll(() {
    catalog = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  group('home', () {
    Future<void> pumpHome(WidgetTester tester, {double textScale = 2.0}) async {
      _setPhoneViewport(tester, textScale: textScale);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: QuickInputScreen(
            books: catalog,
            onOpenSearch: () {},
            onOpenNotebook: () {},
            onOpenBookmarks: () {},
            onToggleTranslation: () {},
            onOpenVerseList: () {},
            onOpenMemorization: () {},
            onOpenSettings: () {},
            onImportEpub: () {},
            onCheckUpdates: () {},
            onOpenAbout: () {},
            onAddBookmark: (_) async {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    testWidgets('controls are labeled once at 360dp and 200% text scale', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpHome(tester);

      expect(tester.takeException(), isNull, reason: 'home must not overflow');

      final nodes = _interactiveSemantics(
        tester,
        find.byType(QuickInputScreen),
      );
      expect(nodes, isNotEmpty);
      _expectAllInteractiveLabeled(nodes, 'home');
      _expectUniqueLabels(nodes, 'home');

      expect(_labelOf(tester, 'code_key_А'), 'Клавиша кода А');
      expect(_labelOf(tester, 'code_key_1'), 'Клавиша кода 1');
      expect(
        _labelOf(tester, 'code_backspace_key'),
        'Стереть символ, удержание очищает ввод',
      );
      expect(_labelOf(tester, 'input_codes_button'), contains('Сокращения'));

      // The decorative logo with the secret gesture must not be a stop and
      // each key is announced exactly once.
      final labels = nodes.map((data) => data.label).toList();
      expect(
        labels.where((label) => label == 'Клавиша кода А').length,
        1,
        reason: 'one TalkBack node per key',
      );
      expect(nodes.length, greaterThanOrEqualTo(28));
      handle.dispose();
    });

    testWidgets('Tab walks app bar then keypad top to bottom', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHome(tester);

      final order = await _tabOrder(tester, 8);
      expect(order, <String>[
        'app_title_translation',
        'open_search_button',
        'open_notebook_button',
        'app_more_menu',
        'code_key_А',
        'code_key_Б',
        'code_key_В',
        'code_key_Г',
      ]);
      handle.dispose();
    });
  });

  group('keypads', () {
    testWidgets('numeric keys announce digits and actions', (tester) async {
      _setPhoneViewport(tester, textScale: 1.0);
      tester.view.physicalSize = const Size(360, 900);
      final handle = tester.ensureSemantics();
      final controller = InputController(catalog);
      controller.inputCodeChar('М');
      controller.inputCodeChar('Ф');
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => NumericKeypad(
                state: controller.state,
                showDashKey: true,
                onDigitPressed: (d) => setState(() => controller.inputDigit(d)),
                onColonPressed: () => setState(controller.inputColon),
                onDashPressed: () {},
                onBackspace: () => setState(controller.backspace),
                onClearAll: () => setState(controller.clear),
                onSubmit: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final nodes = _interactiveSemantics(tester, find.byType(NumericKeypad));
      _expectAllInteractiveLabeled(nodes, 'numeric keypad');
      expect(_labelOf(tester, 'num_key_1'), 'Цифра 1');
      expect(_labelOf(tester, 'num_key_9'), 'Цифра 9');
      expect(_labelOf(tester, 'num_colon_key'), 'Двоеточие, переход к стиху');
      expect(_labelOf(tester, 'num_dash_key'), 'Дефис, диапазон стихов');
      expect(
        _labelOf(tester, 'num_backspace_key'),
        'Стереть, долгое нажатие очищает всё',
      );
      expect(_labelOf(tester, 'num_open_key'), 'Открыть');
      handle.dispose();
    });

    testWidgets('book number keypad announces digits and live preview', (
      tester,
    ) async {
      _setPhoneViewport(tester, textScale: 1.0);
      final handle = tester.ensureSemantics();
      final buffer = ValueNotifier<String>('');
      addTearDown(buffer.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: Scaffold(
            body: ValueListenableBuilder<String>(
              valueListenable: buffer,
              builder: (context, value, _) => BookNumberKeypad(
                buffer: value,
                books: catalog,
                onDigit: (d) => buffer.value = '$value$d',
                onBackspace: () => buffer.value = value.isEmpty
                    ? ''
                    : value.substring(0, value.length - 1),
                onConfirm: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final nodes = _interactiveSemantics(
        tester,
        find.byType(BookNumberKeypad),
      );
      _expectAllInteractiveLabeled(nodes, 'book number keypad');
      expect(_labelOf(tester, 'book_num_key_1'), 'Цифра 1');
      expect(_labelOf(tester, 'book_num_backspace'), 'Стереть');

      await tester.tap(find.byKey(const Key('book_num_key_1')));
      await tester.pumpAndSettle();
      final preview = tester
          .getSemantics(find.byKey(const Key('book_number_preview')))
          .getSemanticsData();
      expect(preview.label, '№ 1 · Бытие');
      expect(preview.flagsCollection.isLiveRegion, isTrue);
      handle.dispose();
    });

    testWidgets('book grid tiles announce full book names', (tester) async {
      _setPhoneViewport(tester, textScale: 1.0);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: Scaffold(
            body: BookGridKeypad(books: catalog, onBookSelected: (_) {}),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final nodes = _interactiveSemantics(tester, find.byType(BookGridKeypad));
      _expectAllInteractiveLabeled(nodes, 'book grid');
      final first = tester
          .getSemantics(find.byKey(const Key('book_grid_tile_1')))
          .getSemanticsData();
      expect('${first.label} ${first.tooltip}', contains('Бытие'));
      handle.dispose();
    });
  });

  group('reader', () {
    Future<void> pumpReader(WidgetTester tester) async {
      _setPhoneViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.goldLightTheme(),
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      );
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      unawaited(
        navigator.push<void>(
          FastPageRoute<void>(
            builder: (_) => ReaderScreen(
              book: _matthew,
              chapter: 6,
              verses: _seedVerses,
              settings: const AppSettings(),
              activeTranslation: BibleTranslation.synodal,
              onToggleTranslation: () {},
              onOpenSettings: () {},
              onToggleBookmark: (_) async {},
              isBookmarked: (_) => false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('verses and controls are labeled at 360dp and 200% scale', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpReader(tester);

      expect(
        tester.takeException(),
        isNull,
        reason: 'reader must not overflow',
      );
      final nodes = _interactiveSemantics(tester, find.byType(ReaderScreen));
      expect(nodes, isNotEmpty);
      _expectAllInteractiveLabeled(nodes, 'reader');
      _expectUniqueLabels(nodes, 'reader');

      final verse31 = tester.getSemantics(
        find.byKey(const Key('verse_tile_31')),
      );
      expect(verse31.getSemanticsData().label, contains('Стих 31'));
      expect(
        _labelOf(tester, 'reader_translation_toggle'),
        'Переключить перевод: Синодальный',
      );
      final settings = tester
          .getSemantics(find.byKey(const Key('reader_settings_button')))
          .getSemanticsData();
      expect(settings.tooltip, 'Настройки чтения');
      handle.dispose();
    });

    testWidgets('Tab walks back, chrome, then verses in reading order', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpReader(tester);

      final order = await _tabOrder(tester, 8);
      expect(order, <String>[
        'app_page_transition_slide',
        'reader_translation_toggle',
        'reader_settings_button',
        'verse_tile_31',
        'verse_tile_32',
        'verse_tile_33',
        'verse_tile_34',
        'app_page_transition_slide',
      ]);
      handle.dispose();
    });
  });

  group('records', () {
    late Database db;
    late BibleRepository repository;
    late List<Book> allBooks;

    setUp(() async {
      db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      repository = BibleRepository(db);
      await repository.loadBooksFromAssets();
      allBooks = await repository.getAllBooks();
      await db.transaction((txn) async {
        for (final Verse verse in _seedVerses) {
          await txn.insert(BibleDatabase.versesTable, verse.toMap());
        }
      });
      await repository.addBookmark(
        bookId: 40,
        chapter: 6,
        verse: 33,
        note: 'Перечитать утром',
        createdAt: _seedTimestampMs,
      );
      await repository.addBibleRecord(
        text:
            'Свет в окне напоминает о надежде.\n'
            'Вечером перечитать главу и записать главное.',
        folder: 'Утро',
        tags: const <String>['надежда', 'утро'],
        createdAt: _seedTimestampMs,
        updatedAt: _seedTimestampMs,
      );
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> flushFfiAndSettle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Future<void> pumpRecords(WidgetTester tester) async {
      _setPhoneViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.goldLightTheme(),
          home: BookmarksScreen(
            repository: repository,
            books: allBooks,
            initialTabIndex: 2,
          ),
        ),
      );
      await flushFfiAndSettle(tester);
    }

    testWidgets('records screen is labeled at 360dp and 200% scale', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpRecords(tester);

      expect(
        tester.takeException(),
        isNull,
        reason: 'records must not overflow',
      );
      final nodes = _interactiveSemantics(tester, find.byType(BookmarksScreen));
      expect(nodes, isNotEmpty);
      _expectAllInteractiveLabeled(nodes, 'records');
      _expectUniqueLabels(nodes, 'records');

      final labels = nodes.map((data) => data.label).toList();
      expect(labels, contains('Поиск по записям'));
      expect(labels, contains('Новая запись'));
      expect(labels, contains('Все'));
      expect(labels, contains('Утро'));
      expect(labels, contains('#надежда'));
      handle.dispose();
    });

    testWidgets('Tab walks app bar, tabs, header, filters, then record', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpRecords(tester);

      final order = await _tabOrder(tester, 14);
      expect(order, <String>[
        'export_study_data_button',
        'records_tab_bar',
        'records_tab_bar',
        'records_tab_bar',
        'records_tab_bar',
        'record_search_input',
        'add_bible_record_button',
        'record_sort_button',
        'record_filter_all',
        'record_filter_folder_Утро',
        'record_filter_tag_надежда',
        'record_filter_tag_утро',
        'record_pin_button_1',
        'record_edit_button_1',
      ]);
      handle.dispose();
    });
  });
}
