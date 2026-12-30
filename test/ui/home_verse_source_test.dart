import 'dart:math';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/book_abbreviations.dart';
import 'package:bib_go/domain/book_catalog_translation.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/home_verse.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/settings_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const String _verseText =
    'Слово Твоё — светильник ноге моей и свет стезе моей в тишине.';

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

  Future<void> seedVerses() async {
    await repository.replaceTranslationVerses(
      BibleTranslation.nwt,
      const <Verse>[
        Verse(bookId: 40, chapter: 6, verse: 33, text: 'NWT seed 40:6:33.'),
        Verse(bookId: 19, chapter: 119, verse: 105, text: 'NWT seed 19:119:105.'),
        Verse(bookId: 43, chapter: 3, verse: 16, text: 'NWT seed 43:3:16.'),
      ],
    );
    await repository.replaceTranslationVerses(
      BibleTranslation.synodal,
      const <Verse>[
        Verse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Synodal seed 40:6:33.',
        ),
      ],
    );
  }

  Future<void> flushFfiAndSettle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Book bookById(List<Book> books, int id) =>
      books.firstWhere((b) => b.id == id);

  group('HomeVerse model helpers', () {
    test('HomeVerseSource.fromStorage parses names and falls back', () {
      for (final source in HomeVerseSource.values) {
        expect(HomeVerseSource.fromStorage(source.name), source);
      }
      expect(HomeVerseSource.fromStorage(null), HomeVerseSource.lastRead);
      expect(HomeVerseSource.fromStorage(''), HomeVerseSource.lastRead);
      expect(HomeVerseSource.fromStorage('legacy'), HomeVerseSource.lastRead);
    });

    test('FavouriteVerse encodes and parses canonical coordinates', () {
      const fav = FavouriteVerse(bookId: 40, chapter: 6, verse: 33);
      expect(fav.encode(), '40:6:33');
      expect(FavouriteVerse.tryParse('40:6:33'), fav);
      expect(FavouriteVerse.tryParse(''), isNull);
      expect(FavouriteVerse.tryParse(null), isNull);
      expect(FavouriteVerse.tryParse('40:6'), isNull);
      expect(FavouriteVerse.tryParse('40:6:33:1'), isNull);
      expect(FavouriteVerse.tryParse('40:x:33'), isNull);
      expect(FavouriteVerse.tryParse('0:6:33'), isNull);
      expect(FavouriteVerse.tryParse('40:-6:33'), isNull);
    });

    test('homeVerseOfDayIndex is stable within a calendar day', () {
      final morning = DateTime(2026, 12, 29, 6, 15);
      final evening = DateTime(2026, 12, 29, 23, 59);
      expect(
        homeVerseOfDayIndex(morning, 5),
        homeVerseOfDayIndex(evening, 5),
      );
      final values = <int>{
        for (var day = 1; day <= 10; day++)
          homeVerseOfDayIndex(DateTime(2026, 1, day), 7),
      };
      for (final value in values) {
        expect(value, inInclusiveRange(0, 6));
      }
      expect(values.length, greaterThan(1));
      expect(homeVerseOfDayIndex(morning, 0), 0);
      expect(homeVerseOfDayIndex(morning, -3), 0);
    });

    test('nextRecentRotationIndex cycles through recent items', () {
      var index = -1;
      final seen = <int>[];
      for (var i = 0; i < 5; i++) {
        index = nextRecentRotationIndex(index, 3);
        seen.add(index);
      }
      expect(seen, <int>[0, 1, 2, 0, 1]);
      expect(nextRecentRotationIndex(-1, 0), -1);
      expect(nextRecentRotationIndex(4, 0), -1);
      expect(nextRecentRotationIndex(-1, 1), 0);
    });

    test('HomeVerse mirrors Verse coordinates and equality', () {
      const verse = Verse(
        bookId: 40,
        chapter: 6,
        verse: 33,
        text: 'Text',
        textNorm: 'text',
      );
      final hv = HomeVerse.fromVerse(verse);
      expect(hv, const HomeVerse(bookId: 40, chapter: 6, verse: 33, text: 'Text'));
      expect(
        hv.hashCode,
        const HomeVerse(bookId: 40, chapter: 6, verse: 33, text: 'Text')
            .hashCode,
      );
      expect(hv.toString(), contains('40'));
    });
  });

  group('Home verse source settings', () {
    test('defaults to last read with no favourite', () {
      const settings = AppSettings();
      expect(settings.homeVerseSource, HomeVerseSource.lastRead);
      expect(settings.favouriteVerse, isNull);
      final map = settings.toKeyValueMap();
      expect(map['home_verse_source'], 'lastRead');
      expect(map['favourite_verse'], '');
      final restored = AppSettings.fromKeyValueMap(map);
      expect(restored, settings);
    });

    test('round-trips source and favourite; copyWith can clear favourite', () {
      const fav = FavouriteVerse(bookId: 40, chapter: 6, verse: 33);
      final settings = const AppSettings().copyWith(
        homeVerseSource: HomeVerseSource.favourite,
        favouriteVerse: fav,
      );
      expect(settings.homeVerseSource, HomeVerseSource.favourite);
      expect(settings.favouriteVerse, fav);
      final restored = AppSettings.fromKeyValueMap(settings.toKeyValueMap());
      expect(restored, settings);
      expect(restored.hashCode, settings.hashCode);

      final cleared = settings.copyWith(favouriteVerse: null);
      expect(cleared.favouriteVerse, isNull);
      expect(cleared.homeVerseSource, HomeVerseSource.favourite);
      expect(cleared == settings, isFalse);

      final unchanged = settings.copyWith(homeVerseSource: HomeVerseSource.random);
      expect(unchanged.favouriteVerse, fav);
      expect(unchanged == settings, isFalse);
    });

    test('invalid stored values fall back safely', () {
      final restored = AppSettings.fromKeyValueMap(<String, String>{
        'home_verse_source': 'unknown',
        'favourite_verse': 'broken',
      });
      expect(restored.homeVerseSource, HomeVerseSource.lastRead);
      expect(restored.favouriteVerse, isNull);
    });

    test('notifier persists source and favourite through SQLite', () async {
      final notifier = AppSettingsNotifier(repository);
      await notifier.load();
      expect(notifier.value.homeVerseSource, HomeVerseSource.lastRead);
      expect(notifier.value.favouriteVerse, isNull);

      await notifier.setHomeVerseSource(HomeVerseSource.favourite);
      const fav = FavouriteVerse(bookId: 43, chapter: 3, verse: 16);
      await notifier.setFavouriteVerse(fav);

      final reloaded = AppSettingsNotifier(repository);
      await reloaded.load();
      expect(reloaded.value.homeVerseSource, HomeVerseSource.favourite);
      expect(reloaded.value.favouriteVerse, fav);

      await reloaded.setFavouriteVerse(null);
      final afterClear = AppSettingsNotifier(repository);
      await afterClear.load();
      expect(afterClear.value.favouriteVerse, isNull);
      expect(afterClear.value.homeVerseSource, HomeVerseSource.favourite);
      notifier.dispose();
      reloaded.dispose();
      afterClear.dispose();
    });
  });

  group('Repository home verse queries', () {
    test('getVerseAtIndex follows canonical order and translation', () async {
      await seedVerses();
      final nwt0 = await repository.getVerseAtIndex(0);
      final nwt1 = await repository.getVerseAtIndex(1);
      final nwt2 = await repository.getVerseAtIndex(2);
      expect(nwt0?.bookId, 19);
      expect(nwt0?.chapter, 119);
      expect(nwt0?.verse, 105);
      expect(nwt1?.bookId, 40);
      expect(nwt2?.bookId, 43);
      expect(await repository.getVerseAtIndex(3), isNull);
      expect(await repository.getVerseAtIndex(-1), isNull);

      final synodal = await repository.getVerseAtIndex(
        0,
        translation: BibleTranslation.synodal,
      );
      expect(synodal?.text, 'Synodal seed 40:6:33.');
      expect(
        await repository.getVerseAtIndex(
          1,
          translation: BibleTranslation.synodal,
        ),
        isNull,
      );
      expect(
        await repository.getVerseAtIndex(
          0,
          translation: BibleTranslation.chuvash,
        ),
        isNull,
      );
    });

    test('getRandomVerse is deterministic per seed and empty-safe', () async {
      await seedVerses();
      final first = await repository.getRandomVerse(random: Random(7));
      final same = await repository.getRandomVerse(random: Random(7));
      expect(first, isNotNull);
      expect(same, first);
      expect(
        <int>{19, 40, 43}.contains(first!.bookId),
        isTrue,
      );
      expect(
        await repository.getRandomVerse(
          translation: BibleTranslation.chuvash,
          random: Random(1),
        ),
        isNull,
      );
      final synodal = await repository.getRandomVerse(
        translation: BibleTranslation.synodal,
        random: Random(1),
      );
      expect(synodal?.text, 'Synodal seed 40:6:33.');
    });
  });

  group('Reader favourite verse action', () {
    testWidgets('verse menu toggles favourite only when callback is given', (
      tester,
    ) async {
      final matthew = bookById(allBooks, 40);
      const verse = Verse(
        bookId: 40,
        chapter: 6,
        verse: 33,
        text: 'Ищите же прежде Царства.',
      );
      Verse? toggled;
      var isFavourite = false;

      Widget buildReader({required bool withCallback}) {
        return MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: Scaffold(
            body: ReaderScreen(
              book: matthew,
              chapter: 6,
              verses: const <Verse>[verse],
              isFavouriteVerse: (_) => isFavourite,
              onToggleFavouriteVerse: withCallback
                  ? (v) async {
                      toggled = v;
                    }
                  : null,
            ),
          ),
        );
      }

      await tester.pumpWidget(buildReader(withCallback: false));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('verse_menu_favourite')), findsNothing);
      // Close the sheet before the next case.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.pumpWidget(buildReader(withCallback: true));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('verse_menu_favourite')), findsOneWidget);
      expect(find.text('Сделать любимым'), findsOneWidget);
      await tester.tap(find.byKey(const Key('verse_menu_favourite')));
      await tester.pumpAndSettle();
      expect(toggled, verse);

      isFavourite = true;
      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      expect(find.text('Убрать из любимого'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('verse_menu_favourite')),
          matching: find.byIcon(Icons.favorite_rounded),
        ),
        findsOneWidget,
      );
    });

    testWidgets('BibleReaderPage stores and clears the favourite verse', (
      tester,
    ) async {
      await tester.runAsync(seedVerses);
      tester.view.physicalSize = const Size(386, 835);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final matthew = bookById(allBooks, 40);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: BibleReaderPage(
            repository: repository,
            book: matthew,
            initialChapter: 6,
            highlightedVerse: 33,
          ),
        ),
      );
      await flushFfiAndSettle(tester);

      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      expect(find.text('Сделать любимым'), findsOneWidget);
      await tester.tap(find.byKey(const Key('verse_menu_favourite')));
      await flushFfiAndSettle(tester);

      final stored = await tester.runAsync(() => repository.loadSettings());
      expect(
        stored?.favouriteVerse,
        const FavouriteVerse(bookId: 40, chapter: 6, verse: 33),
      );
      expect(find.text('Стих добавлен в любимые'), findsOneWidget);

      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      expect(find.text('Убрать из любимого'), findsOneWidget);
      await tester.tap(find.byKey(const Key('verse_menu_favourite')));
      await flushFfiAndSettle(tester);

      final cleared = await tester.runAsync(() => repository.loadSettings());
      expect(cleared?.favouriteVerse, isNull);
      expect(find.text('Стих убран из любимых'), findsOneWidget);
    });

    testWidgets(
      'BibleReaderPage stores a Synodal favourite in canonical NWT coordinates',
      (tester) async {
        await tester.runAsync(() async {
          await repository.replaceTranslationVerses(
            BibleTranslation.synodal,
            const <Verse>[
              Verse(bookId: 19, chapter: 3, verse: 1, text: 'Synodal Ps 3:1.'),
              Verse(bookId: 19, chapter: 3, verse: 2, text: 'Synodal Ps 3:2.'),
            ],
          );
        });
        tester.view.physicalSize = const Size(386, 835);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final settingsNotifier = AppSettingsNotifier(repository);
        await tester.runAsync(() async {
          await settingsNotifier.update(
            const AppSettings(translation: BibleTranslation.synodal),
          );
        });
        addTearDown(settingsNotifier.dispose);

        final psalms = localizeBookForTranslation(
          bookById(allBooks, 19),
          BibleTranslation.synodal,
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.goldLightTheme(),
            home: BibleReaderPage(
              repository: repository,
              book: psalms,
              initialChapter: 3,
              highlightedVerse: 2,
              settingsNotifier: settingsNotifier,
            ),
          ),
        );
        await flushFfiAndSettle(tester);
        expect(find.byKey(const Key('verse_tile_2')), findsOneWidget);

        await tester.longPress(find.byKey(const Key('verse_tile_2')));
        await tester.pumpAndSettle();
        expect(find.text('Сделать любимым'), findsOneWidget);
        await tester.tap(find.byKey(const Key('verse_menu_favourite')));
        await flushFfiAndSettle(tester);

        final stored = await tester.runAsync(() => repository.loadSettings());
        // Synodal Psalm 3:2 has the superscription as verse 1, so its
        // canonical NWT coordinate is Psalm 3:1.
        expect(
          stored?.favouriteVerse,
          const FavouriteVerse(bookId: 19, chapter: 3, verse: 1),
        );

        await tester.longPress(find.byKey(const Key('verse_tile_2')));
        await tester.pumpAndSettle();
        expect(find.text('Убрать из любимого'), findsOneWidget);
      },
    );
  });

  group('Settings sheet home verse source', () {
    Future<AppSettingsNotifier> openSettings(
      WidgetTester tester, {
      double textScale = 1.0,
    }) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final notifier = AppSettingsNotifier(repository);
      await tester.runAsync(notifier.load);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('open_settings_i4'),
                  onPressed: () => showReaderSettingsSheet(context, notifier),
                  child: const Text('Настройки'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_settings_i4')));
      await tester.pumpAndSettle();
      return notifier;
    }

    testWidgets('shows all sources, default is last read, chips persist', (
      tester,
    ) async {
      final notifier = await openSettings(tester);
      for (final source in HomeVerseSource.values) {
        final chip = find.byKey(Key('settings_home_verse_${source.name}'));
        await tester.ensureVisible(chip);
        await tester.pumpAndSettle();
        expect(chip, findsOneWidget);
      }
      final lastReadChip = tester.widget<ChoiceChip>(
        find.byKey(const Key('settings_home_verse_lastRead')),
      );
      expect(lastReadChip.selected, isTrue);

      final favouriteChip = find.byKey(
        const Key('settings_home_verse_favourite'),
      );
      await tester.ensureVisible(favouriteChip);
      await tester.pumpAndSettle();
      await tester.tap(favouriteChip);
      await flushFfiAndSettle(tester);
      expect(notifier.value.homeVerseSource, HomeVerseSource.favourite);
      expect(
        find.byKey(const Key('settings_home_verse_favourite_hint')),
        findsOneWidget,
      );
      final persisted = await tester.runAsync(() => repository.loadSettings());
      expect(persisted?.homeVerseSource, HomeVerseSource.favourite);

      final hiddenChip = find.byKey(const Key('settings_home_verse_hidden'));
      await tester.ensureVisible(hiddenChip);
      await tester.pumpAndSettle();
      await tester.tap(hiddenChip);
      await flushFfiAndSettle(tester);
      expect(notifier.value.homeVerseSource, HomeVerseSource.hidden);
      expect(
        find.byKey(const Key('settings_home_verse_favourite_hint')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      expect(notifier.value.homeVerseSource, HomeVerseSource.hidden);
    });

    testWidgets('favourite hint is hidden once a verse is chosen; 2x scale', (
      tester,
    ) async {
      await tester.runAsync(
        () => repository.saveSettings(
          const AppSettings().copyWith(
            homeVerseSource: HomeVerseSource.favourite,
            favouriteVerse: const FavouriteVerse(
              bookId: 40,
              chapter: 6,
              verse: 33,
            ),
          ),
        ),
      );
      await openSettings(tester, textScale: 2.0);
      final favouriteChip = find.byKey(
        const Key('settings_home_verse_favourite'),
      );
      await tester.ensureVisible(favouriteChip);
      await tester.pumpAndSettle();
      expect(
        tester.widget<ChoiceChip>(favouriteChip).selected,
        isTrue,
      );
      expect(
        find.byKey(const Key('settings_home_verse_favourite_hint')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('QuickInputScreen home verse modes', () {
    Future<void> pumpHome(
      WidgetTester tester, {
      required HomeVerseSource source,
      Future<HomeVerse?> Function()? loadHomeVerse,
      String? token,
      ValueChanged<HomeVerse>? onOpenHomeVerse,
      BibleTranslation activeTranslation = BibleTranslation.nwt,
      Size size = const Size(386, 835),
      double textScale = 1.0,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      if (textScale != 1.0) {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: QuickInputScreen(
            books: allBooks,
            activeTranslation: activeTranslation,
            homeVerseSource: source,
            homeVerseToken: token,
            loadHomeVerse: loadHomeVerse,
            onOpenHomeVerse: onOpenHomeVerse,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('each source renders its verse and opens it on tap', (
      tester,
    ) async {
      final cases = <HomeVerseSource, HomeVerse>{
        HomeVerseSource.lastRead: const HomeVerse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Последний прочитанный стих.',
        ),
        HomeVerseSource.favourite: const HomeVerse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Любимый стих.',
        ),
        HomeVerseSource.random: const HomeVerse(
          bookId: 19,
          chapter: 119,
          verse: 105,
          text: 'Случайный стих.',
        ),
        HomeVerseSource.recentRotation: const HomeVerse(
          bookId: 43,
          chapter: 3,
          verse: 16,
          text: 'Недавний стих по очереди.',
        ),
        HomeVerseSource.verseOfDay: const HomeVerse(
          bookId: 43,
          chapter: 3,
          verse: 16,
          text: 'Стих дня.',
        ),
      };
      for (final entry in cases.entries) {
        HomeVerse? opened;
        await pumpHome(
          tester,
          source: entry.key,
          token: entry.key.name,
          loadHomeVerse: () async => entry.value,
          onOpenHomeVerse: (v) => opened = v,
        );
        final card = find.byKey(const Key('home_last_read_card'));
        expect(card, findsOneWidget, reason: '${entry.key.name} card');
        final book = bookById(allBooks, entry.value.bookId);
        final expectedRef =
            '${bookAbbreviationFor(book)} ${entry.value.chapter}:'
            '${entry.value.verse}';
        expect(
          tester
              .widget<Text>(find.byKey(const Key('home_last_read_reference')))
              .data,
          expectedRef,
          reason: '${entry.key.name} reference',
        );
        expect(
          tester
              .widget<Text>(find.byKey(const Key('home_last_read_text')))
              .data,
          entry.value.text,
          reason: '${entry.key.name} text',
        );
        expect(find.byKey(const Key('home_preview_hint')), findsNothing);
        await tester.tap(card);
        await tester.pump();
        expect(opened, entry.value, reason: '${entry.key.name} tap');
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('hidden mode shows neither card nor hint and skips loading', (
      tester,
    ) async {
      var calls = 0;
      await pumpHome(
        tester,
        source: HomeVerseSource.hidden,
        token: 'hidden',
        loadHomeVerse: () async {
          calls++;
          return const HomeVerse(
            bookId: 40,
            chapter: 6,
            verse: 33,
            text: 'Скрытый стих.',
          );
        },
      );
      expect(find.byKey(const Key('home_last_read_card')), findsNothing);
      expect(find.byKey(const Key('home_preview_hint')), findsNothing);
      expect(calls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('favourite without a verse shows the favourite hint', (
      tester,
    ) async {
      await pumpHome(
        tester,
        source: HomeVerseSource.favourite,
        token: 'none',
        loadHomeVerse: () async => null,
      );
      final hint = find.byKey(const Key('home_preview_hint'));
      expect(hint, findsOneWidget);
      expect(find.byKey(const Key('home_last_read_card')), findsNothing);
      expect(
        tester.widget<Text>(hint).data,
        contains('Сделать любимым'),
      );
    });

    testWidgets('reloads only when source, translation or token changes', (
      tester,
    ) async {
      var calls = 0;
      Future<HomeVerse?> loader() async {
        calls++;
        return HomeVerse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Вариант $calls.',
        );
      }

      await pumpHome(
        tester,
        source: HomeVerseSource.random,
        token: 'seed-1',
        loadHomeVerse: loader,
      );
      expect(calls, 1);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('home_last_read_text')))
            .data,
        'Вариант 1.',
      );

      // Rebuild with a new closure identity but the same token: no reload.
      await pumpHome(
        tester,
        source: HomeVerseSource.random,
        token: 'seed-1',
        loadHomeVerse: loader,
      );
      expect(calls, 1);

      // A new app-launch token loads a fresh verse.
      await pumpHome(
        tester,
        source: HomeVerseSource.random,
        token: 'seed-2',
        loadHomeVerse: loader,
      );
      expect(calls, 2);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('home_last_read_text')))
            .data,
        'Вариант 2.',
      );

      // Switching translation reloads for the active translation.
      await pumpHome(
        tester,
        source: HomeVerseSource.random,
        token: 'seed-2',
        activeTranslation: BibleTranslation.synodal,
        loadHomeVerse: loader,
      );
      expect(calls, 3);

      // Switching the source reloads as well.
      await pumpHome(
        tester,
        source: HomeVerseSource.favourite,
        token: 'seed-2',
        activeTranslation: BibleTranslation.synodal,
        loadHomeVerse: loader,
      );
      expect(calls, 4);
    });

    testWidgets('home mode renders at 360 dp with 2x text scale', (
      tester,
    ) async {
      await pumpHome(
        tester,
        source: HomeVerseSource.verseOfDay,
        token: 'day',
        size: const Size(360, 800),
        textScale: 2.0,
        loadHomeVerse: () async => const HomeVerse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: _verseText,
        ),
      );
      expect(find.byKey(const Key('home_last_read_card')), findsOneWidget);
      expect(find.byKey(const Key('home_last_read_text')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
