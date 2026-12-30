import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/widgets/swipe_action.dart';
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

  Future<void> pumpRecords(
    WidgetTester tester, {
    Size size = const Size(412, 915),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.goldLightTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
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

  List<({String text, TextStyle? style})> highlightedSpans(
    Iterable<Text> widgets,
    TextStyle highlightStyle,
  ) {
    final matches = <({String text, TextStyle? style})>[];
    void visit(InlineSpan span, TextStyle? inherited) {
      if (span is! TextSpan) return;
      final effective = inherited == null
          ? span.style
          : inherited.merge(span.style);
      if (span.text != null &&
          effective?.backgroundColor == highlightStyle.backgroundColor &&
          effective?.color == highlightStyle.color) {
        matches.add((text: span.text!, style: effective));
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        visit(child, effective);
      }
    }

    for (final widget in widgets) {
      final span = widget.textSpan;
      if (span != null) {
        visit(span, widget.style);
      }
    }
    return matches;
  }

  void expectOrder(WidgetTester tester, List<int> ids) {
    for (var i = 0; i < ids.length - 1; i++) {
      final current = tester.getTopLeft(
        find.byKey(Key('record_card_${ids[i]}')),
      );
      final next = tester.getTopLeft(
        find.byKey(Key('record_card_${ids[i + 1]}')),
      );
      expect(current.dy, lessThan(next.dy));
    }
  }

  testWidgets('records search highlights title, body, folder and tags', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      await repository.addBibleRecord(
        title: 'Утренний свет',
        text: '**Свет** надежды и *светлый* план. Световой день.',
        folder: 'Светлая папка',
        tags: const <String>['свет', 'утро'],
        createdAt: 1000,
        updatedAt: 1000,
      );
    });
    await pumpRecords(tester);

    await tester.enterText(
      find.byKey(const Key('record_search_input')),
      'свет',
    );
    await tester.pump();
    await flushFfiAndSettle(tester);

    expect(find.byKey(const Key('record_card_1')), findsOneWidget);
    final theme = AppTheme.goldLightTheme();
    final scheme = theme.colorScheme;
    final highlightStyle = TextStyle(
      backgroundColor: scheme.primaryContainer,
      color: scheme.onPrimaryContainer,
    );

    final titleMatches = highlightedSpans(
      <Text>[tester.widget<Text>(find.byKey(const Key('record_title_1')))],
      highlightStyle,
    );
    expect(titleMatches.map((m) => m.text), <String>['свет']);

    final bodyMatches = highlightedSpans(
      tester.widgetList<Text>(
        find.descendant(
          of: find.byKey(const Key('record_text_1')),
          matching: find.byType(Text),
        ),
      ),
      highlightStyle,
    );
    expect(
      bodyMatches.map((m) => m.text),
      containsAll(<String>['Свет', 'светлый', 'Световой']),
    );

    final folderMatches = highlightedSpans(
      <Text>[tester.widget<Text>(find.byKey(const Key('record_folder_1')))],
      highlightStyle,
    );
    expect(folderMatches.map((m) => m.text), <String>['Светлая']);

    final tagMatches = highlightedSpans(
      <Text>[tester.widget<Text>(find.byKey(const Key('record_tag_1_свет')))],
      highlightStyle,
    );
    expect(tagMatches.map((m) => m.text), <String>['свет']);
    expect(
      <({String text, TextStyle? style})>[
        ...titleMatches,
        ...bodyMatches,
        ...folderMatches,
        ...tagMatches,
      ].every((match) => match.style?.fontWeight == FontWeight.w700),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('records sort switches between updated, created and title', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      await repository.addBibleRecord(
        title: 'Бета',
        text: 'Первая запись',
        createdAt: 3000,
        updatedAt: 1000,
      );
      await repository.addBibleRecord(
        title: 'Альфа',
        text: 'Вторая запись',
        createdAt: 1000,
        updatedAt: 3000,
      );
      await repository.addBibleRecord(
        title: 'Гамма',
        text: 'Третья запись',
        createdAt: 2000,
        updatedAt: 2000,
      );
    });
    await pumpRecords(tester);

    expectOrder(tester, <int>[2, 3, 1]);

    await tester.tap(find.byKey(const Key('record_sort_button')));
    await tester.pumpAndSettle();
    expect(find.text('По дате изменения'), findsOneWidget);
    expect(find.text('По дате создания'), findsOneWidget);
    expect(find.text('По названию'), findsOneWidget);
    await tester.tap(find.byKey(const Key('record_sort_created')));
    await tester.pumpAndSettle();
    expectOrder(tester, <int>[1, 3, 2]);

    await tester.tap(find.byKey(const Key('record_sort_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('record_sort_title')));
    await tester.pumpAndSettle();
    expectOrder(tester, <int>[2, 1, 3]);

    await tester.tap(find.byKey(const Key('record_sort_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('record_sort_updated')));
    await tester.pumpAndSettle();
    expectOrder(tester, <int>[2, 3, 1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty folder states stay contextual at 360 dp and text scale 2', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      await repository.addBibleRecord(
        title: 'Яблоко',
        text: 'Короткая запись',
        folder: 'Личное',
        createdAt: 1000,
        updatedAt: 2000,
      );
      await repository.addBibleRecord(
        title: 'Буква',
        text: 'Другая запись',
        folder: 'Учёба',
        createdAt: 2000,
        updatedAt: 1000,
      );
    });
    await pumpRecords(
      tester,
      size: const Size(360, 800),
      textScale: 2.0,
    );

    final folderChip = find.byKey(const Key('record_filter_folder_Личное'));
    await tester.ensureVisible(folderChip);
    await tester.pumpAndSettle();
    await tester.tap(folderChip);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('record_search_input')),
      'буква',
    );
    await tester.pump();
    await flushFfiAndSettle(tester);

    expect(
      find.byKey(const Key('records_search_empty_text')),
      findsOneWidget,
    );
    expect(find.text('В папке «Личное» ничего не найдено'), findsOneWidget);
    final clearSearch = find.byKey(const Key('records_search_empty_action'));
    await tester.ensureVisible(clearSearch);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(clearSearch);
    await flushFfiAndSettle(tester);
    expect(find.byKey(const Key('record_card_1')), findsOneWidget);
    expect(find.byKey(const Key('record_card_2')), findsNothing);
    expect(
      tester
          .widget<ChoiceChip>(
            find.byKey(const Key('record_filter_folder_Личное')),
          )
          .selected,
      isTrue,
    );

    final swipe = tester.widget<AppSwipeAction>(
      find.byKey(const Key('record_dismiss_1')),
    );
    swipe.onDismissed();
    await tester.pump();
    await tester.pumpAndSettle();
    await flushFfiAndSettle(tester);
    // Dismiss the undo SnackBar so it does not cover the empty-state CTA at
    // 200% text scale.
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .clearSnackBars();
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('records_filter_empty_text')),
      findsOneWidget,
    );
    expect(find.text('Папка «Личное» пуста'), findsOneWidget);
    final reset = find.byKey(const Key('records_reset_filter_button'));
    await tester.ensureVisible(reset);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(reset);
    await tester.pumpAndSettle();
    final scrollable = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const Key('records_scroll_view')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    scrollable.position.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('record_card_2')), findsOneWidget);
    expect(
      find.byKey(const Key('records_filter_empty_text')),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}
