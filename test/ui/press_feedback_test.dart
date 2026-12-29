import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/verse_list.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/memorization/memorization_hub_screen.dart';
import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/search_screen.dart';
import 'package:bib_go/ui/verse_list_notifier.dart';
import 'package:bib_go/ui/verse_list_screen.dart';
import 'package:bib_go/ui/widgets/expressive_press.dart';
import 'package:bib_go/ui/widgets/number_grid_keypad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late List<Book> allBooks;
  late Database db;
  late BibleRepository repository;

  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
    await repository.loadBooksFromAssets();
    await db.transaction((txn) async {
      for (final verse in const <Verse>[
        Verse(
          bookId: 40,
          chapter: 6,
          verse: 32,
          text: 'Синтетический стих 32.',
        ),
        Verse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Синтетический стих 33.',
        ),
        Verse(bookId: 43, chapter: 3, verse: 16, text: 'Синтетический стих 3.'),
      ]) {
        await txn.insert(BibleDatabase.versesTable, verse.toMap());
      }
    });
  });

  tearDown(() async {
    await db.close();
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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

  Finder pressOf(Finder target) =>
      find.ancestor(of: target, matching: find.byType(ExpressivePress)).first;

  AnimatedScale pressScaleOf(WidgetTester tester, Finder target) {
    return tester.widget<AnimatedScale>(
      find
          .descendant(of: pressOf(target), matching: find.byType(AnimatedScale))
          .first,
    );
  }

  Future<void> expectPressCycle(
    WidgetTester tester,
    Finder target,
    double expected,
  ) async {
    expect(
      find.ancestor(of: target, matching: find.byType(ExpressivePress)),
      findsWidgets,
      reason: 'the tappable surface must be wrapped in ExpressivePress',
    );
    expect(pressScaleOf(tester, target).scale, 1);
    expect(
      pressScaleOf(tester, target).duration,
      AppMotion.fastSpatialDuration,
    );
    expect(pressScaleOf(tester, target).curve, AppMotion.fastSpatialCurve);

    final gesture = await tester.startGesture(tester.getCenter(target));
    await tester.pump();
    expect(pressScaleOf(tester, target).scale, expected);

    await gesture.cancel();
    await tester.pump();
    expect(pressScaleOf(tester, target).scale, 1);
    await tester.pump(const Duration(milliseconds: 400));
  }

  Widget numberGrid({
    required List<int> selected,
    void Function()? onBack,
    MediaQueryData? media,
  }) {
    final keypad = NumberGridKeypad(
      keyPrefix: 'grid',
      title: 'Бт · глава',
      itemLabel: 'Глава',
      count: 12,
      hue: Colors.teal,
      onSelected: selected.add,
      onBack: onBack ?? () {},
      backTooltip: 'Назад',
    );
    return MaterialApp(
      home: Scaffold(
        body: media == null ? keypad : MediaQuery(data: media, child: keypad),
      ),
    );
  }

  group('press feedback coverage', () {
    testWidgets('NumberGridKeypad tiles and back button use the key scale', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final selected = <int>[];
      var backs = 0;
      await tester.pumpWidget(
        numberGrid(selected: selected, onBack: () => backs++),
      );

      await expectPressCycle(
        tester,
        find.byKey(const Key('grid_tile_1')),
        ExpressivePress.keyScale,
      );
      await expectPressCycle(
        tester,
        find.byKey(const Key('grid_back')),
        ExpressivePress.keyScale,
      );

      await tester.tap(find.byKey(const Key('grid_tile_1')));
      await tester.pump();
      expect(selected, <int>[1]);

      await tester.tap(find.byKey(const Key('grid_back')));
      await tester.pump();
      expect(backs, 1);
    });

    testWidgets('NumberGridKeypad keeps scale at 1 with reduced motion', (
      tester,
    ) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        numberGrid(
          selected: <int>[],
          media: const MediaQueryData(
            size: Size(412, 915),
            disableAnimations: true,
          ),
        ),
      );

      final target = find.byKey(const Key('grid_tile_2'));
      final gesture = await tester.startGesture(tester.getCenter(target));
      await tester.pump();
      final scale = pressScaleOf(tester, target);
      expect(scale.scale, 1);
      expect(scale.duration, AppMotion.fastEffectsDuration);
      await gesture.up();
      await tester.pump();
    });

    testWidgets('QuickInput last-read card uses the card scale', (
      tester,
    ) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: QuickInputScreen(
            books: allBooks,
            recentPassages: const <RecentPassage>[
              RecentPassage(bookId: 40, chapter: 28, verse: 19, openedAt: 1),
            ],
            loadRecentVerseText: (RecentPassage passage) async =>
                'Итак идите, научите все народы.',
            onOpenRecent: (_) {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      await expectPressCycle(
        tester,
        find.byKey(const Key('home_last_read_card')),
        ExpressivePress.cardScale,
      );
    });

    testWidgets('QuickInput submit button uses the card scale', (tester) async {
      setPhoneViewport(tester);
      final opened = <ScriptureReference>[];
      await tester.pumpWidget(
        MaterialApp(
          home: QuickInputScreen(
            books: allBooks,
            maxVersesByChapter: const <({int bookId, int chapter}), int>{
              (bookId: 40, chapter: 28): 20,
            },
            onOpenReference: opened.add,
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.byKey(const Key('code_key_М')));
      await tester.pump();
      for (final key in const <String>[
        'code_key_Ф',
        'num_key_2',
        'num_key_8',
        'num_key_1',
        'num_key_9',
      ]) {
        await tester.tap(find.byKey(Key(key)));
        await tester.pump();
      }
      expect(opened, isEmpty);

      await expectPressCycle(
        tester,
        find.byKey(const Key('num_open_key')),
        ExpressivePress.cardScale,
      );
      await tester.tap(find.byKey(const Key('num_open_key')));
      await tester.pumpAndSettle();
      expect(opened, hasLength(1));
      expect(opened.single.book.id, 40);
      expect(opened.single.chapter, 28);
      expect(opened.single.verse, 19);
    });

    testWidgets('Bookmarks and records surfaces use the card scale', (
      tester,
    ) async {
      setPhoneViewport(tester);
      late int recordId;
      await tester.runAsync(() async {
        await repository.addBookmark(bookId: 40, chapter: 6, verse: 32);
        final record = await repository.addBibleRecord(
          title: 'Тема',
          text: 'Текст записи',
        );
        recordId = record.id!;
      });
      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(repository: repository, books: allBooks),
        ),
      );
      await flushFfiAndSettle(tester);

      await expectPressCycle(
        tester,
        find.byKey(const Key('bookmark_tile_40_6_32')),
        ExpressivePress.cardScale,
      );

      await tester.tap(find.byKey(const Key('tab_records')));
      await flushFfiAndSettle(tester);

      expect(find.byKey(const Key('add_bible_record_button')), findsOneWidget);
      expect(find.byKey(Key('record_card_$recordId')), findsOneWidget);
      await expectPressCycle(
        tester,
        find.byKey(Key('record_card_$recordId')),
        ExpressivePress.cardScale,
      );
      await expectPressCycle(
        tester,
        find.byKey(const Key('add_bible_record_button')),
        ExpressivePress.cardScale,
      );
    });

    testWidgets('Search results and reference tile use the card scale', (
      tester,
    ) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: SearchScreen(
            repository: repository,
            books: allBooks,
            debounceDuration: Duration.zero,
          ),
        ),
      );

      await tester.enterText(
        find.byKey(const Key('search_input_field')),
        'Мф 6:33',
      );
      await flushFfiAndSettle(tester);
      await expectPressCycle(
        tester,
        find.byKey(const Key('search_reference_tile')),
        ExpressivePress.cardScale,
      );

      await tester.enterText(
        find.byKey(const Key('search_input_field')),
        'Синтетический',
      );
      await flushFfiAndSettle(tester);
      final hit = find.byKey(const Key('search_hit_40_6_32'));
      expect(hit, findsOneWidget);
      await expectPressCycle(tester, hit, ExpressivePress.cardScale);
    });

    testWidgets('Memorization hub start button and topic tile use card scale', (
      tester,
    ) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: MemorizationHubScreen(repository: repository, books: allBooks),
        ),
      );
      await flushFfiAndSettle(tester);

      await expectPressCycle(
        tester,
        find.byKey(const Key('memory_start_round_button')),
        ExpressivePress.cardScale,
      );
      await expectPressCycle(
        tester,
        find.byKey(const Key('memory_topic_all')),
        ExpressivePress.cardScale,
      );
    });

    testWidgets('Verse list row and main buttons use the card scale', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final notifier = VerseListNotifier(repository);
      await tester.runAsync(() async {
        await notifier.add(
          const VerseListItem(bookId: 43, chapter: 3, verse: 16),
        );
        await notifier.add(
          const VerseListItem(bookId: 45, chapter: 5, verse: 8, span: 2),
        );
      });
      VerseListTarget? resolve(VerseListItem item) => resolveVerseListItem(
        item,
        books: allBooks,
        translation: BibleTranslation.nwt,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: VerseListScreen(
            notifier: notifier,
            resolve: resolve,
            readerBuilder: (context, target, key) =>
                Center(key: key, child: const Text('reader')),
          ),
        ),
      );
      await tester.pump();

      await expectPressCycle(
        tester,
        find.byKey(const Key('verse_list_item_0')),
        ExpressivePress.cardScale,
      );
      await expectPressCycle(
        tester,
        find.byKey(const Key('verse_list_start_button')),
        ExpressivePress.cardScale,
      );
      await expectPressCycle(
        tester,
        find.byKey(const Key('verse_list_add_button')),
        ExpressivePress.cardScale,
      );
    });

    testWidgets('NumberGridKeypad fits 360 dp at text scale 2.0', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        numberGrid(
          selected: <int>[],
          media: const MediaQueryData(
            size: Size(360, 800),
            textScaler: TextScaler.linear(2.0),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('grid_tile_1')), findsOneWidget);
      expect(
        find.ancestor(
          of: find.byKey(const Key('grid_tile_1')),
          matching: find.byType(ExpressivePress),
        ),
        findsWidgets,
      );
    });
  });
}
