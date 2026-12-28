import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/tabular_figures.dart';
import 'package:bib_go/ui/widgets/list_motion.dart';
import 'package:bib_go/ui/widgets/responsive_container.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

bool _hasTabularFigures(TextStyle? style) =>
    style?.fontFeatures?.any((feature) => feature.feature == 'tnum') ?? false;

Iterable<TextStyle?> _spanStyles(InlineSpan span) sync* {
  final style = span.style;
  if (style != null) yield style;
  if (span is TextSpan) {
    for (final child in span.children ?? const <InlineSpan>[]) {
      yield* _spanStyles(child);
    }
  }
}

double _collapseHeight(WidgetTester tester, String key) {
  final finder = find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byType(SizeTransition),
  );
  expect(finder, findsOneWidget);
  return tester.getSize(finder).height;
}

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
  const matthewVerses = <Verse>[
    Verse(bookId: 40, chapter: 6, verse: 32, text: 'Синтетический стих 32.'),
    Verse(bookId: 40, chapter: 6, verse: 33, text: 'Синтетический стих 33.'),
    Verse(bookId: 40, chapter: 6, verse: 34, text: 'Синтетический стих 34.'),
    Verse(bookId: 40, chapter: 6, verse: 35, text: 'Синтетический стих 35.'),
  ];

  void setViewport(WidgetTester tester, double width, double height) {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  void useReducedMotion(WidgetTester tester) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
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

  /// Lets FFI work finish without advancing the fake animation clock.
  Future<void> pumpFfiUntil(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
      if (finder.evaluate().isNotEmpty) {
        return;
      }
    }
    fail('Timed out waiting for $finder');
  }

  Future<void> tapSnackBarUndo(WidgetTester tester) async {
    final undo = find.text('Отменить');
    await pumpFfiUntil(tester, undo);
    for (var i = 0; i < 6; i++) {
      if (undo.hitTestable().evaluate().isNotEmpty) {
        break;
      }
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(undo.hitTestable(), findsOneWidget);
    await tester.tap(undo);
    await tester.pump();
  }

  group('reading comfort', () {
    test('AppSettings defaults stay inside the comfort ranges', () {
      const settings = AppSettings();
      expect(settings.fontSize, inInclusiveRange(18.0, 20.0));
      expect(settings.lineHeight, inInclusiveRange(1.5, 1.6));
      expect(settings.readingWidth, AppSettings.defaultReadingWidth);
      expect(settings.readingWidth, 780);
    });

    test('withTabularFigures adds tnum and preserves existing features', () {
      const existing = FontFeature('liga');
      final style = const TextStyle(
        fontSize: 14,
        fontFeatures: <FontFeature>[existing],
      ).withTabularFigures!;
      expect(_hasTabularFigures(style), isTrue);
      expect(style.fontFeatures, contains(existing));
      expect(style.fontSize, 14);
      expect((null as TextStyle?).withTabularFigures, isNull);
    });

    testWidgets('ReaderScreen applies verse typography and tabular numbers', (
      tester,
    ) async {
      setViewport(tester, 412, 915);
      await tester.pumpWidget(
        MaterialApp(
          home: ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: matthewVerses,
            settings: const AppSettings(fontSize: 20, lineHeight: 1.6),
          ),
        ),
      );
      await tester.pump();

      final richTexts = tester.widgetList<RichText>(
        find.descendant(
          of: find.byKey(const Key('verse_tile_33')),
          matching: find.byType(RichText),
        ),
      );
      final styles = richTexts.expand((rich) => _spanStyles(rich.text));
      expect(
        styles.any((style) => style?.fontSize == 20 && style?.height == 1.6),
        isTrue,
      );

      final numberText = tester.widget<Text>(
        find.byKey(const Key('verse_number_33')),
      );
      expect(_hasTabularFigures(numberText.style), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ReaderScreen selection count uses tabular figures', (
      tester,
    ) async {
      setViewport(tester, 412, 915);
      await tester.pumpWidget(
        MaterialApp(
          home: ReaderScreen(book: matthew, chapter: 6, verses: matthewVerses),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('verse_tile_33')));
      await tester.pump();

      final title = tester.widget<Text>(find.text('Выбрано: 1'));
      expect(_hasTabularFigures(title.style), isTrue);
    });

    testWidgets('ReaderScreen constrains its column on tablet widths', (
      tester,
    ) async {
      setViewport(tester, 1400, 1000);
      await tester.pumpWidget(
        MaterialApp(
          home: ReaderScreen(book: matthew, chapter: 6, verses: matthewVerses),
        ),
      );
      await tester.pump();

      expect(find.byType(ResponsiveContainer), findsOneWidget);
      final tile = find.byKey(const Key('verse_tile_33'));
      final size = tester.getSize(tile);
      expect(size.width, lessThanOrEqualTo(780.0));
      expect(size.width, greaterThan(480.0));
      expect(tester.getCenter(tile).dx, closeTo(700.0, 2.0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('ReaderScreen fits 360 dp at text scale 2.0', (tester) async {
      setViewport(tester, 360, 640);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
          home: ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: matthewVerses,
            settings: const AppSettings(fontSize: 20, lineHeight: 1.6),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('QuickInputScreen input display uses tabular figures', (
      tester,
    ) async {
      setViewport(tester, 412, 915);
      final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
      await tester.pumpWidget(
        MaterialApp(home: QuickInputScreen(books: books)),
      );
      await tester.pump();

      final display = tester.widget<Text>(
        find.byKey(const Key('input_display_text')),
      );
      expect(_hasTabularFigures(display.style), isTrue);
    });
  });

  group('list motion', () {
    test('stagger step is 40 ms and capped at six rows', () {
      expect(AppMotion.listStaggerStep, const Duration(milliseconds: 40));
      expect(AppMotion.listStaggerMaxIndex, 6);
      expect(ListEntranceItem.delayFor(0), Duration.zero);
      expect(ListEntranceItem.delayFor(1), const Duration(milliseconds: 40));
      expect(ListEntranceItem.delayFor(6), const Duration(milliseconds: 240));
      expect(ListEntranceItem.delayFor(12), const Duration(milliseconds: 240));
      expect(ListEntranceItem.delayFor(-3), Duration.zero);
    });

    testWidgets('ListEntranceItem fades and lifts a row in', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: ListEntranceItem(index: 2, child: Text('row'))),
        ),
      );
      expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0.0);

      await tester.pump(const Duration(milliseconds: 100));
      final opacity = tester.widget<Opacity>(find.byType(Opacity)).opacity;
      expect(opacity, greaterThan(0.0));
      expect(opacity, lessThan(1.0));

      await tester.pumpAndSettle();
      expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1.0);
      expect(find.text('row'), findsOneWidget);
    });

    testWidgets(
      'ListEntranceItem shows the row immediately on reduced motion',
      (tester) async {
        useReducedMotion(tester);
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: ListEntranceItem(index: 3, child: Text('instant')),
            ),
          ),
        );
        await tester.pump();

        final item = find.byType(ListEntranceItem);
        expect(
          find.descendant(of: item, matching: find.byType(Opacity)),
          findsNothing,
        );
        expect(
          find.descendant(of: item, matching: find.byType(Transform)),
          findsNothing,
        );
        expect(find.text('instant'), findsOneWidget);
      },
    );

    testWidgets(
      'CollapsibleListItem shrinks on defaultSpatial and reports completion once',
      (tester) async {
        var collapsing = false;
        var collapsedCount = 0;
        late StateSetter setHarnessState;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  setHarnessState = setState;
                  return CollapsibleListItem(
                    collapsing: collapsing,
                    onCollapsed: () => collapsedCount++,
                    child: const SizedBox(
                      key: Key('collapse_child'),
                      height: 80,
                      width: 200,
                    ),
                  );
                },
              ),
            ),
          ),
        );
        double height() => tester
            .getSize(
              find.descendant(
                of: find.byType(CollapsibleListItem),
                matching: find.byType(SizeTransition),
              ),
            )
            .height;
        expect(height(), 80.0);

        setHarnessState(() => collapsing = true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final mid = height();
        expect(mid, greaterThan(0.0));
        expect(mid, lessThan(80.0));
        expect(collapsedCount, 0);

        await tester.pumpAndSettle();
        expect(height(), closeTo(0.0, 0.01));
        expect(collapsedCount, 1);
      },
    );

    testWidgets(
      'CollapsibleListItem fades only on reduced motion without shrinking',
      (tester) async {
        useReducedMotion(tester);
        var collapsing = false;
        var collapsedCount = 0;
        late StateSetter setHarnessState;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  setHarnessState = setState;
                  return CollapsibleListItem(
                    collapsing: collapsing,
                    onCollapsed: () => collapsedCount++,
                    child: const SizedBox(
                      key: Key('collapse_child'),
                      height: 80,
                      width: 200,
                    ),
                  );
                },
              ),
            ),
          ),
        );

        setHarnessState(() => collapsing = true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 75));

        final fade = find.descendant(
          of: find.byType(CollapsibleListItem),
          matching: find.byType(Opacity),
        );
        expect(fade, findsOneWidget);
        final midOpacity = tester.widget<Opacity>(fade).opacity;
        expect(midOpacity, greaterThan(0.0));
        expect(midOpacity, lessThan(1.0));
        expect(
          tester.getSize(find.byKey(const Key('collapse_child'))).height,
          80.0,
        );
        expect(collapsedCount, 0);

        await tester.pumpAndSettle();
        expect(tester.widget<Opacity>(fade).opacity, 0.0);
        expect(
          tester.getSize(find.byKey(const Key('collapse_child'))).height,
          80.0,
        );
        expect(collapsedCount, 1);
      },
    );

    testWidgets(
      'CollapsibleListItem expands again when collapsing is cancelled',
      (tester) async {
        var collapsing = false;
        var collapsedCount = 0;
        late StateSetter setHarnessState;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  setHarnessState = setState;
                  return CollapsibleListItem(
                    collapsing: collapsing,
                    onCollapsed: () => collapsedCount++,
                    child: const SizedBox(
                      key: Key('collapse_child'),
                      height: 80,
                      width: 200,
                    ),
                  );
                },
              ),
            ),
          ),
        );
        double height() => tester
            .getSize(
              find.descendant(
                of: find.byType(CollapsibleListItem),
                matching: find.byType(SizeTransition),
              ),
            )
            .height;

        setHarnessState(() => collapsing = true);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(height(), lessThan(80.0));
        expect(collapsedCount, 0);

        setHarnessState(() => collapsing = false);
        await tester.pumpAndSettle();
        expect(height(), closeTo(80.0, 0.01));
        expect(collapsedCount, 0);

        setHarnessState(() => collapsing = true);
        await tester.pumpAndSettle();
        expect(height(), closeTo(0.0, 0.01));
        expect(collapsedCount, 1);
      },
    );
  });

  group('deleted rows collapse before removal', () {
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

    testWidgets('Bookmark collapses with defaultSpatial and Undo restores it', (
      tester,
    ) async {
      setViewport(tester, 412, 915);
      await tester.runAsync(() async {
        await repository.addBookmark(
          bookId: 46,
          chapter: 13,
          verse: 4,
          createdAt: 2000,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(repository: repository, books: allBooks),
        ),
      );
      await flushFfiAndSettle(tester);

      final tile = find.byKey(const Key('bookmark_tile_46_13_4'));
      expect(tile, findsOneWidget);
      expect(find.byKey(const Key('bookmark_entry_46_13_4')), findsOneWidget);
      final initialHeight = _collapseHeight(
        tester,
        'bookmark_collapse_46_13_4',
      );

      final dismissible = tester.widget<Dismissible>(
        find.byKey(const Key('bookmark_dismiss_46_13_4')),
      );
      expect(dismissible.resizeDuration, isNull);
      expect(dismissible.direction, DismissDirection.endToStart);
      dismissible.onDismissed!(DismissDirection.endToStart);
      await tester.pump();

      final collapse = tester.widget<CollapsibleListItem>(
        find.byKey(const Key('bookmark_collapse_46_13_4')),
      );
      expect(collapse.collapsing, isTrue);
      expect(tile, findsOneWidget);

      await tester.pump(const Duration(milliseconds: 80));
      final midHeight = _collapseHeight(tester, 'bookmark_collapse_46_13_4');
      expect(midHeight, greaterThan(0.0));
      expect(midHeight, lessThan(initialHeight));

      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);

      expect(tile, findsNothing);
      expect(find.byKey(const Key('bookmark_collapse_46_13_4')), findsNothing);
      final storedAfterDelete = await tester.runAsync(
        () => repository.isBookmarked(bookId: 46, chapter: 13, verse: 4),
      );
      expect(storedAfterDelete, isFalse);
      expect(find.text('Закладка удалена'), findsOneWidget);

      await tester.tap(find.text('Отменить'));
      await flushFfiAndSettle(tester);

      expect(tile, findsOneWidget);
      final storedAfterUndo = await tester.runAsync(
        () => repository.isBookmarked(bookId: 46, chapter: 13, verse: 4),
      );
      expect(storedAfterUndo, isTrue);
    });

    testWidgets(
      'Undo during bookmark collapse restores a visible, dismissible row',
      (tester) async {
        setViewport(tester, 412, 915);
        await tester.runAsync(() async {
          await repository.addBookmark(
            bookId: 46,
            chapter: 13,
            verse: 4,
            createdAt: 2000,
          );
        });

        await tester.pumpWidget(
          MaterialApp(
            home: BookmarksScreen(repository: repository, books: allBooks),
          ),
        );
        await flushFfiAndSettle(tester);

        const suffix = '46_13_4';
        final tile = find.byKey(const Key('bookmark_tile_$suffix'));
        final collapseFinder = find.byKey(
          const Key('bookmark_collapse_$suffix'),
        );
        final initialHeight = _collapseHeight(
          tester,
          'bookmark_collapse_$suffix',
        );

        // Real swipe, not a direct onDismissed call: this leaves the
        // Dismissible in its dismissed state if the same key is reused.
        await tester.drag(
          find.byKey(const Key('bookmark_dismiss_$suffix')),
          const Offset(-500, 0),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
        await tester.pump();
        for (var i = 0; i < 60; i++) {
          final collapse = collapseFinder.evaluate().isEmpty
              ? null
              : tester.widget<CollapsibleListItem>(collapseFinder);
          if (collapse?.collapsing ?? false) break;
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(
          tester.widget<CollapsibleListItem>(collapseFinder).collapsing,
          isTrue,
        );
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          _collapseHeight(tester, 'bookmark_collapse_$suffix'),
          lessThan(initialHeight),
        );

        await tapSnackBarUndo(tester);
        await pumpFfiUntil(
          tester,
          find.byKey(const Key('bookmark_dismiss_$suffix')),
        );
        await flushFfiAndSettle(tester);

        expect(tester.takeException(), isNull);
        expect(tile, findsOneWidget);
        expect(tile.hitTestable(), findsOneWidget);
        expect(
          tester.widget<CollapsibleListItem>(collapseFinder).collapsing,
          isFalse,
        );
        expect(
          _collapseHeight(tester, 'bookmark_collapse_$suffix'),
          closeTo(initialHeight, 0.5),
        );
        expect(
          tester
              .widget<Dismissible>(
                find.byKey(const Key('bookmark_dismiss_$suffix')),
              )
              .direction,
          DismissDirection.endToStart,
        );
        final stored = await tester.runAsync(
          () => repository.isBookmarked(bookId: 46, chapter: 13, verse: 4),
        );
        expect(stored, isTrue);
      },
    );

    testWidgets('Record collapses with defaultSpatial and Undo restores it', (
      tester,
    ) async {
      setViewport(tester, 412, 915);
      await tester.runAsync(() async {
        await repository.addBibleRecord(
          text: 'Утренняя запись MF 6 33',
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

      final card = find.byKey(const Key('record_card_1'));
      expect(card, findsOneWidget);
      expect(find.byKey(const Key('record_entry_1')), findsOneWidget);
      final initialHeight = _collapseHeight(tester, 'record_collapse_1');

      final dismissible = tester.widget<Dismissible>(
        find.byKey(const Key('record_dismiss_1')),
      );
      expect(dismissible.resizeDuration, isNull);
      expect(dismissible.direction, DismissDirection.endToStart);
      dismissible.onDismissed!(DismissDirection.endToStart);
      await tester.pump();

      final collapse = tester.widget<CollapsibleListItem>(
        find.byKey(const Key('record_collapse_1')),
      );
      expect(collapse.collapsing, isTrue);
      expect(card, findsOneWidget);

      await tester.pump(const Duration(milliseconds: 80));
      final midHeight = _collapseHeight(tester, 'record_collapse_1');
      expect(midHeight, greaterThan(0.0));
      expect(midHeight, lessThan(initialHeight));

      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);

      expect(card, findsNothing);
      expect(find.byKey(const Key('record_collapse_1')), findsNothing);
      expect(find.byKey(const Key('bible_records_empty_text')), findsOneWidget);
      final recordsAfterDelete = await tester.runAsync(
        () => repository.listBibleRecords(),
      );
      expect(recordsAfterDelete, isEmpty);
      expect(find.text('Запись удалена'), findsOneWidget);

      await tester.tap(find.text('Отменить'));
      await flushFfiAndSettle(tester);

      final restoredCard = find.byWidgetPredicate((widget) {
        final key = widget.key;
        return key is ValueKey<String> && key.value.startsWith('record_card_');
      });
      expect(restoredCard, findsOneWidget);
      final recordsAfterUndo = await tester.runAsync(
        () => repository.listBibleRecords(),
      );
      expect(recordsAfterUndo, hasLength(1));
    });

    testWidgets(
      'Undo during record collapse restores a visible, dismissible card',
      (tester) async {
        setViewport(tester, 412, 915);
        await tester.runAsync(() async {
          await repository.addBibleRecord(
            text: 'Утренняя запись MF 6 33',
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

        final collapseFinder = find.byKey(const Key('record_collapse_1'));
        final initialHeight = _collapseHeight(tester, 'record_collapse_1');

        await tester.drag(
          find.byKey(const Key('record_dismiss_1')),
          const Offset(-500, 0),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
        await tester.pump();
        for (var i = 0; i < 60; i++) {
          if (find
              .byKey(const Key('record_delete_dialog'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(find.byKey(const Key('record_delete_dialog')), findsOneWidget);

        await tester.tap(find.byKey(const Key('record_delete_confirm_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
        await tester.pump();
        for (var i = 0; i < 60; i++) {
          final collapse = collapseFinder.evaluate().isEmpty
              ? null
              : tester.widget<CollapsibleListItem>(collapseFinder);
          if (collapse?.collapsing ?? false) break;
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(
          tester.widget<CollapsibleListItem>(collapseFinder).collapsing,
          isTrue,
        );
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          _collapseHeight(tester, 'record_collapse_1'),
          lessThan(initialHeight),
        );

        await tapSnackBarUndo(tester);
        final restoredDismissible = find.byWidgetPredicate((widget) {
          final key = widget.key;
          return widget is Dismissible &&
              key is ValueKey<String> &&
              key.value.startsWith('record_dismiss_');
        });
        await pumpFfiUntil(tester, restoredDismissible);
        await flushFfiAndSettle(tester);

        expect(tester.takeException(), isNull);
        final records = await tester.runAsync(
          () => repository.listBibleRecords(),
        );
        expect(records, hasLength(1));
        final restoredId = records!.single.id!;
        final restoredCard = find.byKey(Key('record_card_$restoredId'));
        final restoredCollapse = find.byKey(Key('record_collapse_$restoredId'));
        expect(restoredCard, findsOneWidget);
        expect(restoredCard.hitTestable(), findsOneWidget);
        expect(
          tester.widget<CollapsibleListItem>(restoredCollapse).collapsing,
          isFalse,
        );
        expect(
          _collapseHeight(tester, 'record_collapse_$restoredId'),
          closeTo(initialHeight, 0.5),
        );
        expect(
          tester
              .widget<Dismissible>(
                find.byKey(Key('record_dismiss_$restoredId')),
              )
              .direction,
          DismissDirection.endToStart,
        );
      },
    );
  });
}
