import 'dart:math' as math;

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/widgets/recent_passages_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

bool _hasTabularFigures(TextStyle? style) =>
    style?.fontFeatures?.any((feature) => feature.feature == 'tnum') ?? false;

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

  const longVerses = <Verse>[
    Verse(
      bookId: 40,
      chapter: 6,
      verse: 31,
      text: 'Утренний свет наполняет комнату, и на странице становится просторно.',
    ),
    Verse(
      bookId: 40,
      chapter: 6,
      verse: 32,
      text:
          'Небольшие шаги каждый день складываются в длинный и надёжный путь.',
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

  void setViewport(WidgetTester tester, double width, double height) {
    tester.view.physicalSize = Size(width, height);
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

  group('E7 reader verse gutter', () {
    Future<void> pumpReader(
      WidgetTester tester, {
      double textScale = 1.0,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: longVerses,
            noteForVerse: (verse) =>
                verse.verse == 31 ? 'Заметка к стиху' : null,
            onEditNote: (_) async {},
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('verse text hangs off a fixed gutter, not an inline number', (
      tester,
    ) async {
      setViewport(tester, 360, 800);
      await pumpReader(tester);

      final number31 = tester.getRect(find.byKey(const Key('verse_number_31')));
      final text31 = tester.getRect(find.byKey(const Key('verse_text_31')));
      const superscriptSize = 18 * 0.65;
      const expectedGutter = 2 * superscriptSize * 0.62 + AppSpacing.xs;
      expect(text31.left - number31.left, closeTo(expectedGutter, 0.6));

      final note = tester.getRect(
        find.byKey(const Key('verse_note_preview_31')),
      );
      expect(note.left, closeTo(text31.left, 0.6));

      final number34 = tester.getRect(find.byKey(const Key('verse_number_34')));
      final text34 = tester.getRect(find.byKey(const Key('verse_text_34')));
      expect(number34.left, closeTo(number31.left, 0.6));
      expect(text34.left, closeTo(text31.left, 0.6));

      final richText = tester.widget<RichText>(
        find.descendant(
          of: find.byKey(const Key('verse_text_31')),
          matching: find.byType(RichText),
        ),
      );
      expect(richText.text.toPlainText(), longVerses.first.text);
      expect(
        find.descendant(
          of: find.byKey(const Key('verse_text_31')),
          matching: find.byKey(const Key('verse_number_31')),
        ),
        findsNothing,
      );

      final number = tester.widget<Text>(
        find.byKey(const Key('verse_number_31')),
      );
      final scheme = AppTheme.goldLightTheme().colorScheme;
      expect(number.style?.color, scheme.primary);
      expect(number.style?.fontWeight, FontWeight.w700);
      expect(number.style?.height, 1.0);
      expect(_hasTabularFigures(number.style), isTrue);
      final transform = tester.widget<Transform>(
        find
            .ancestor(
              of: find.byKey(const Key('verse_number_31')),
              matching: find.byType(Transform),
            )
            .first,
      );
      expect(transform.transform.storage[13], -3);
      expect(tester.takeException(), isNull);
    });

    testWidgets('gutter scales with text scale 2.0 without overflow', (
      tester,
    ) async {
      setViewport(tester, 360, 800);
      await pumpReader(tester, textScale: 2.0);

      final number31 = tester.getRect(find.byKey(const Key('verse_number_31')));
      final text31 = tester.getRect(find.byKey(const Key('verse_text_31')));
      final scaledSuperscript = (18 * 0.65) * 2.0;
      final expectedGutter = 2 * scaledSuperscript * 0.62 + AppSpacing.xs;
      expect(text31.left - number31.left, closeTo(expectedGutter, 1.0));
      final note = tester.getRect(
        find.byKey(const Key('verse_note_preview_31')),
      );
      expect(note.left, closeTo(text31.left, 0.6));
      expect(tester.takeException(), isNull);
    });
  });

  group('E7 records visual polish', () {
    late Database db;
    late BibleRepository repository;
    late List<Book> allBooks;

    setUp(() async {
      db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      repository = BibleRepository(db);
      await repository.loadBooksFromAssets();
      allBooks = await repository.getAllBooks();
      await repository.addBibleRecord(
        text:
            'Свет в окне напоминает о надежде.\n'
            'Вечером перечитать главу и записать главное.',
        folder: 'Утро',
        tags: const <String>['надежда', 'утро'],
        createdAt: 43200000,
        updatedAt: 43200000,
      );
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> pumpRecords(
      WidgetTester tester, {
      double textScale = 1.0,
    }) async {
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
            initialTabIndex: 2,
          ),
        ),
      );
      await flushFfiAndSettle(tester);
    }

    testWidgets('scrollable tabs expose every label at 360 dp', (tester) async {
      setViewport(tester, 360, 800);
      await pumpRecords(tester);

      final tabBar = tester.widget<TabBar>(
        find.byKey(const Key('records_tab_bar')),
      );
      expect(tabBar.isScrollable, isTrue);
      expect(tabBar.tabAlignment, TabAlignment.start);

      final highlightsText = find.descendant(
        of: find.byKey(const Key('tab_highlights')),
        matching: find.text('Выделения'),
      );
      expect(highlightsText, findsOneWidget);
      await tester.drag(
        find.byKey(const Key('records_tab_bar')),
        const Offset(-400, 0),
      );
      await tester.pumpAndSettle();
      final labelRect = tester.getRect(highlightsText);
      expect(labelRect.left, greaterThanOrEqualTo(0));
      expect(labelRect.right, lessThanOrEqualTo(360.5));

      await tester.tap(find.byKey(const Key('tab_highlights')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('highlights_empty_text')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tab bar stays scrollable and overflow-free at scale 2.0', (
      tester,
    ) async {
      setViewport(tester, 360, 800);
      await pumpRecords(tester, textScale: 2.0);

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('records_tab_bar')), findsOneWidget);
      await tester.drag(
        find.byKey(const Key('records_tab_bar')),
        const Offset(-600, 0),
      );
      await tester.pumpAndSettle();
      final highlightsText = find.descendant(
        of: find.byKey(const Key('tab_highlights')),
        matching: find.text('Выделения'),
      );
      final labelRect = tester.getRect(highlightsText);
      expect(labelRect.right, lessThanOrEqualTo(360.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('filter chips fade clipped edges and reserve 16 dp', (
      tester,
    ) async {
      setViewport(tester, 360, 800);
      await pumpRecords(tester);

      final scroll = tester.widget<SingleChildScrollView>(
        find.byKey(const Key('records_filter_scroll')),
      );
      final resolvedPadding = scroll.padding!.resolve(TextDirection.ltr);
      expect(resolvedPadding.left, AppSpacing.lg);
      expect(resolvedPadding.right, AppSpacing.lg);
      expect(resolvedPadding.right, 16);

      final fadeFinder = find.byKey(const Key('records_filter_fade'));
      var fade = tester.widget<RecentChipsFade>(fadeFinder);
      expect(fade.fadeWidth, RecentPassagesBar.fadeWidth);
      expect(fade.leading, isFalse);
      expect(fade.trailing, isTrue);

      final allChip = find.byKey(const Key('record_filter_all'));
      expect(tester.getRect(allChip).left, closeTo(AppSpacing.lg, 0.6));

      final controller = scroll.controller!;
      expect(controller.position.maxScrollExtent, greaterThan(0));
      controller.jumpTo(controller.position.maxScrollExtent);
      await tester.pumpAndSettle();

      fade = tester.widget<RecentChipsFade>(fadeFinder);
      expect(fade.leading, isTrue);
      expect(fade.trailing, isFalse);

      final viewport = tester.getRect(
        find.byKey(const Key('records_filter_scroll')),
      );
      final chips = find.descendant(
        of: find.byKey(const Key('records_filter_scroll')),
        matching: find.byType(ChoiceChip),
      );
      var lastRight = 0.0;
      for (var i = 0; i < chips.evaluate().length; i++) {
        final rect = tester.getRect(chips.at(i));
        lastRight = math.max(lastRight, rect.right);
      }
      // The scroll view reserves 16 dp and the chip item keeps its 8 dp gap.
      expect(
        viewport.right - lastRight,
        closeTo(AppSpacing.lg + AppSpacing.sm, 0.6),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('record card metadata uses readable hierarchy and spacing', (
      tester,
    ) async {
      setViewport(tester, 360, 800);
      await pumpRecords(tester);

      final theme = AppTheme.goldLightTheme();
      final scheme = theme.colorScheme;
      final folder = tester.widget<Text>(
        find.byKey(const Key('record_folder_1')),
      );
      final timestamp = tester.widget<Text>(
        find.byKey(const Key('record_timestamp_1')),
      );
      final tag = tester.widget<Text>(
        find.byKey(const Key('record_tag_1_надежда')),
      );

      expect(folder.style?.fontSize, 12);
      expect(folder.style?.color, scheme.onSurfaceVariant);
      expect(timestamp.style?.fontSize, 12);
      expect(timestamp.style?.color, scheme.onSurfaceVariant);
      expect(timestamp.style?.fontWeight, FontWeight.w400);
      expect(tag.style?.fontSize, 12);
      expect(tag.style?.color, scheme.primary);
      expect(tag.style?.fontWeight, FontWeight.w600);

      final card = tester.getRect(find.byKey(const Key('record_card_1')));
      final folderRect = tester.getRect(
        find.byKey(const Key('record_folder_1')),
      );
      final tagRect = tester.getRect(
        find.byKey(const Key('record_tag_1_надежда')),
      );
      final secondTagRect = tester.getRect(
        find.byKey(const Key('record_tag_1_утро')),
      );
      final timestampRect = tester.getRect(
        find.byKey(const Key('record_timestamp_1')),
      );
      // Card rect includes its 16 dp outer margin, then the 16 dp inner pad.
      expect(folderRect.left - card.left, closeTo(AppSpacing.lg * 2, 0.6));
      final metaBottom = <double>[
        folderRect.bottom,
        tagRect.bottom,
        secondTagRect.bottom,
      ].reduce(math.max);
      expect(timestampRect.top - metaBottom, closeTo(AppSpacing.xs, 0.6));

      final surface = scheme.surfaceContainerLow;
      expect(
        _contrast(folder.style!.color!, surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrast(timestamp.style!.color!, surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(_contrast(tag.style!.color!, surface), greaterThanOrEqualTo(4.5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('records screen fits 360 dp at text scale 2.0', (tester) async {
      setViewport(tester, 360, 800);
      await pumpRecords(tester, textScale: 2.0);

      expect(find.byKey(const Key('record_card_1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
