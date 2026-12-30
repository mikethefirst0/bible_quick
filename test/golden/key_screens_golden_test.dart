// Goldens are rendered on the dev machine (Windows); CI excludes them.
@Tags(<String>['golden'])
library;

import 'dart:async';
import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/fast_page_route.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/search_screen.dart';
import 'package:bib_go/ui/settings_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'golden_harness.dart';

/// D10: golden screenshots of the five key screens at phone and tablet sizes.
///
/// Screens: home (quick input), reader, search results, records (notebook)
/// and the settings sheet. All goldens use the default app theme
/// (`AppTheme.goldLightTheme`). Regenerate after an intentional visual change:
///
///     flutter test --update-goldens test/golden
const Book _matthew = Book(
  id: 40,
  code: 'МФ',
  name: 'Матфея',
  chapters: 28,
  abbr: 'Мф',
);

/// Synthetic chapter text (not Bible text) so no Scripture is stored in git.
/// Verses 31, 34 and the John/Psalm verses also exercise the «свет» search.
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
  Verse(
    bookId: 40,
    chapter: 6,
    verse: 35,
    text: 'Доброе слово, сказанное вовремя, согревает дольше, чем кажется.',
  ),
  Verse(
    bookId: 40,
    chapter: 6,
    verse: 36,
    text: 'Покой приходит к тому, кто умеет благодарить за прожитый день.',
  ),
  Verse(
    bookId: 43,
    chapter: 3,
    verse: 16,
    text: 'Свет в окне напоминает, что надежда остаётся даже в долгую ночь.',
  ),
  Verse(
    bookId: 43,
    chapter: 3,
    verse: 17,
    text: 'Каждый вечер хорошо перечитать записанное за день.',
  ),
  Verse(
    bookId: 19,
    chapter: 19,
    verse: 1,
    text: 'Звёздное небо над городом светится спокойно и ровно.',
  ),
];

/// Noon UTC on 1970-01-01: the record card shows a local timestamp, and a
/// midday instant keeps the same calendar date in every timezone, so a golden
/// rendered in Moscow (UTC+3) and in CI (UTC) differs by at most two digits.
const int _seedTimestampMs = 43200000;

const Map<String, Size> _formFactors = <String, Size>{
  'phone': kGoldenPhoneSize,
  'tablet': kGoldenTabletSize,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late List<Book> allBooks;
  late Database db;
  late BibleRepository repository;

  setUpAll(() async {
    await loadGoldenFonts();
    goldenFileComparator = TolerantGoldenFileComparator(
      Directory.current.uri.resolve('test/golden/key_screens_golden_test.dart'),
    );
    // A solid, non-blinking caret keeps text-entry screens deterministic.
    EditableText.debugDeterministicCursor = true;
  });

  tearDownAll(() {
    EditableText.debugDeterministicCursor = false;
  });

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
    await repository.addBookmark(
      bookId: 43,
      chapter: 3,
      verse: 16,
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

  Future<void> pumpGoldenApp(
    WidgetTester tester, {
    required Size size,
    required Widget home,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.goldLightTheme(),
        home: home,
      ),
    );
    await tester.pump();
  }

  /// Opens [builder] the way the app does — pushed with [FastPageRoute] over
  /// the home screen — so the golden shows the back button in the app bar.
  Future<void> pumpGoldenRoute(
    WidgetTester tester, {
    required Size size,
    required WidgetBuilder builder,
  }) async {
    await pumpGoldenApp(
      tester,
      size: size,
      home: const Scaffold(body: SizedBox.shrink()),
    );
    final NavigatorState navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    unawaited(navigator.push<void>(FastPageRoute<void>(builder: builder)));
    await tester.pumpAndSettle();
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

  Future<void> expectScreenGolden(WidgetTester tester, String name) async {
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
  }

  /// Home screen wired with the same shortcuts and callbacks as the real app.
  Widget buildHome({bool bookGridInput = false}) => QuickInputScreen(
        books: allBooks,
        bookGridInput: bookGridInput,
        backgroundAssetPath: 'assets/branding/bg_pattern.png',
        recentPassages: const <RecentPassage>[
          RecentPassage(bookId: 40, chapter: 6, verse: 33, openedAt: 2000),
          RecentPassage(bookId: 19, chapter: 19, verse: 1, openedAt: 1000),
        ],
        loadRecentVerseText: (RecentPassage passage) async {
          for (final Verse verse in _seedVerses) {
            if (verse.bookId == passage.bookId &&
                verse.chapter == passage.chapter &&
                verse.verse == passage.verse) {
              return verse.text;
            }
          }
          return null;
        },
        // Recent shortcuts are active on the real home screen.
        onOpenRecent: (_) {},
        // Same everyday destinations the app wires on the home screen:
        // search and notebook buttons plus the overflow menu.
        onToggleTranslation: () {},
        onSelectTranslation: (_) async {},
        onOpenSearch: () {},
        onOpenBookmarks: () {},
        onOpenNotebook: () {},
        onOpenMemorization: () {},
        onOpenSettings: () {},
        onCheckUpdates: () {},
        onOpenAbout: () {},
        // Trailing hero-card actions, wired exactly as on the real home.
        onOpenReference: (_) {},
        onToggleBookGrid: () {},
      );

  /// Pumps the home screen and lets the watercolour paper pattern decode in
  /// real async time so the golden shows the page as users see it.
  Future<void> pumpHomeGolden(
    WidgetTester tester, {
    required Size size,
    bool bookGridInput = false,
  }) async {
    await pumpGoldenApp(
      tester,
      size: size,
      home: buildHome(bookGridInput: bookGridInput),
    );
    await tester.runAsync(() async {
      await precacheImage(
        const AssetImage('assets/branding/bg_pattern.png'),
        tester.element(find.byType(MaterialApp)),
      );
    });
    await tester.pumpAndSettle();
  }

  /// Reader opened over the home screen with the synthetic Matthew 6 text.
  Widget buildReader({ReaderThemeMode? readerTheme}) => ReaderScreen(
        book: _matthew,
        chapter: 6,
        verses: _seedVerses
            .where((Verse v) => v.bookId == 40 && v.chapter == 6)
            .toList(growable: false),
        settings: readerTheme == null
            ? const AppSettings()
            : AppSettings(readerTheme: readerTheme),
        activeTranslation: BibleTranslation.synodal,
        onToggleTranslation: () {},
        onOpenSettings: () {},
        onToggleBookmark: (_) async {},
        isBookmarked: (_) => false,
      );

  for (final MapEntry<String, Size> formFactor in _formFactors.entries) {
    final String suffix = formFactor.key;
    final Size size = formFactor.value;

    group('key screen goldens ($suffix)', () {
      testWidgets('home', (WidgetTester tester) async {
        await pumpHomeGolden(tester, size: size);
        expect(tester.takeException(), isNull);
        await expectScreenGolden(tester, 'home_$suffix');
      });

      testWidgets('reader', (WidgetTester tester) async {
        await pumpGoldenRoute(
          tester,
          size: size,
          builder: (_) => buildReader(),
        );
        expect(tester.takeException(), isNull);
        await expectScreenGolden(tester, 'reader_$suffix');
      });

      testWidgets('reader (forest theme)', (WidgetTester tester) async {
        await pumpGoldenRoute(
          tester,
          size: size,
          builder: (_) => buildReader(readerTheme: ReaderThemeMode.forest),
        );
        expect(tester.takeException(), isNull);
        await expectScreenGolden(tester, 'reader_forest_$suffix');
      });

      testWidgets('search results', (WidgetTester tester) async {
        await pumpGoldenRoute(
          tester,
          size: size,
          builder: (_) => SearchScreen(
            repository: repository,
            books: allBooks,
            debounceDuration: Duration.zero,
          ),
        );
        await tester.enterText(
          find.byKey(const Key('search_input_field')),
          'свет',
        );
        await flushFfiAndSettle(tester);
        expect(find.byKey(const Key('search_hit_40_6_31')), findsOneWidget);
        expect(find.byKey(const Key('search_hit_43_3_16')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await expectScreenGolden(tester, 'search_$suffix');
      });

      testWidgets('records (notebook)', (WidgetTester tester) async {
        await pumpGoldenRoute(
          tester,
          size: size,
          builder: (_) => BookmarksScreen(
            repository: repository,
            books: allBooks,
            initialTabIndex: 2,
          ),
        );
        await flushFfiAndSettle(tester);
        expect(find.byKey(const Key('record_card_1')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await expectScreenGolden(tester, 'records_$suffix');
      });

      testWidgets('settings sheet', (WidgetTester tester) async {
        final AppSettingsNotifier notifier = AppSettingsNotifier(repository);
        addTearDown(notifier.dispose);
        await pumpGoldenApp(
          tester,
          size: size,
          home: Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('open_settings_sheet'),
                  onPressed: () => showReaderSettingsSheet(context, notifier),
                  child: const Text('Настройки'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('open_settings_sheet')));
        await tester.pumpAndSettle();
        expect(find.text('Настройки чтения и ввода'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await expectScreenGolden(tester, 'settings_$suffix');
      });
    });
  }

  // J3: layouts that only exist beyond the portrait phone — a landscape phone
  // (800 x 360) uses the two-pane home and the centred reading column, and the
  // tablet home shows the book grid inside the right pane.
  group('key screen goldens (landscape and tablet book grid)', () {
    testWidgets('home (landscape 800x360)', (WidgetTester tester) async {
      await pumpHomeGolden(tester, size: kGoldenLandscapeSize);
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, 'home_landscape');
    });

    testWidgets('reader (landscape 800x360)', (WidgetTester tester) async {
      await pumpGoldenRoute(
        tester,
        size: kGoldenLandscapeSize,
        builder: (_) => buildReader(),
      );
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, 'reader_landscape');
    });

    testWidgets('home book grid (tablet 800x1280)', (
      WidgetTester tester,
    ) async {
      await pumpHomeGolden(
        tester,
        size: kGoldenTabletSize,
        bookGridInput: true,
      );
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, 'home_grid_tablet');
    });
  });
}
