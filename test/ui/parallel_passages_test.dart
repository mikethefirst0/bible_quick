import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/book_catalog_translation.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/parallel_passages.dart';
import 'package:bib_go/domain/versification_mapper.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/typography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  // FFI SQLite reads finish in real time, which pumpAndSettle does not wait
  // for; poll for the widget instead of sleeping a fixed 50 ms.
  Future<void> pumpUntilFound(
    WidgetTester tester,
    Finder finder, {
    int maxAttempts = 120,
  }) async {
    for (var i = 0; i < maxAttempts; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      if (finder.evaluate().isNotEmpty) {
        return;
      }
    }
  }

  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  test('findParallelPassages maps cross-references symmetrically across all 4 translations', () {
    // Пс 83:18 (NWT / EN / CV) <-> Пс 82:19 (Synodal)
    for (final t in const <BibleTranslation>[
      BibleTranslation.nwt,
      BibleTranslation.nwtEn,
      BibleTranslation.nwtCv,
    ]) {
      final parallels = findParallelPassages(
        const VerseRef(bookId: 19, chapter: 83, verse: 18),
        translation: t,
      );
      expect(
        parallels,
        contains(const VerseRef(bookId: 45, chapter: 10, verse: 13)),
      );
      expect(
        parallels,
        contains(const VerseRef(bookId: 2, chapter: 3, verse: 15)),
      );
    }

    final synodalParallels = findParallelPassages(
      const VerseRef(bookId: 19, chapter: 82, verse: 19),
      translation: BibleTranslation.synodal,
    );
    expect(
      synodalParallels,
      contains(const VerseRef(bookId: 45, chapter: 10, verse: 13)),
    );

    // Reverse lookup in Synodal maps Rom 10:13 back to Synodal Ps 82:19 (not 83:18)
    final reverseSynodal = findParallelPassages(
      const VerseRef(bookId: 45, chapter: 10, verse: 13),
      translation: BibleTranslation.synodal,
    );
    expect(
      reverseSynodal,
      contains(const VerseRef(bookId: 19, chapter: 82, verse: 19)),
    );
    expect(
      reverseSynodal,
      isNot(contains(const VerseRef(bookId: 19, chapter: 83, verse: 18))),
    );

    // Expanded thematic cross-references (Isa 41:10 <-> Php 4:13, Ps 34:18 <-> 2Co 1:4)
    expect(
      findParallelPassages(
        const VerseRef(bookId: 23, chapter: 41, verse: 10),
        translation: BibleTranslation.nwtCv,
      ),
      contains(const VerseRef(bookId: 50, chapter: 4, verse: 13)),
    );
    expect(
      findParallelPassages(const VerseRef(bookId: 19, chapter: 34, verse: 18)),
      contains(const VerseRef(bookId: 47, chapter: 1, verse: 4)),
    );
  });

  testWidgets(
    'BibleReaderPage opens parallel passages from verse menu in English NWT and navigates with synced bookmarks',
    (WidgetTester tester) async {
      setPhoneViewport(tester);
      final baseBooks = parseBooksCsv(
        File('assets/books.csv').readAsStringSync(),
      );

      final lateInit = await tester.runAsync(() async {
        final db = await BibleDatabase.openInMemory(
          factory: databaseFactoryFfi,
        );
        final repository = BibleRepository(db);
        await repository.seedBooks(baseBooks);
        await repository.replaceTranslationVerses(
          BibleTranslation.nwtEn,
          const <Verse>[
            Verse(
              bookId: 40,
              chapter: 28,
              verse: 19,
              text: 'Go, therefore, and make disciples of people of all the nations.',
            ),
            Verse(
              bookId: 42,
              chapter: 24,
              verse: 47,
              text: 'Repentance for forgiveness of sins would be preached in all the nations.',
            ),
          ],
        );
        // Save a canonical bookmark on Luke 24:47 (synced to EN reader)
        await repository.addBookmark(
          bookId: 42,
          chapter: 24,
          verse: 47,
          createdAt: 1000,
        );
        final settingsNotifier = AppSettingsNotifier(repository);
        await settingsNotifier.update(
          const AppSettings(translation: BibleTranslation.nwtEn),
        );
        return (db: db, repository: repository, settings: settingsNotifier);
      });

      final db = lateInit!.db;
      final repository = lateInit.repository;
      final settingsNotifier = lateInit.settings;
      final matthewEn = localizeBookForTranslation(
        baseBooks.firstWhere((b) => b.id == 40),
        BibleTranslation.nwtEn,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BibleReaderPage(
            repository: repository,
            book: matthewEn,
            initialChapter: 28,
            highlightedVerse: 19,
            settingsNotifier: settingsNotifier,
          ),
        ),
      );
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_19')));
      await tester.pumpAndSettle();

      await tester.longPress(find.byKey(const Key('verse_tile_19')));
      await tester.pumpAndSettle();

      final parallelItem = find.byKey(const Key('verse_menu_cross_refs'));
      expect(parallelItem, findsOneWidget);
      await tester.tap(parallelItem);
      await pumpUntilFound(
        tester,
        find.byKey(const Key('parallel_passages_sheet')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('parallel_passages_sheet')), findsOneWidget);
      final lukeParallel = find.byKey(const Key('parallel_passage_42_24_47'));
      final expectedSnippet = find.descendant(
        of: lukeParallel,
        matching: find.textContaining('Repentance for forgiveness of sins'),
      );
      for (var i = 0; i < 40 && expectedSnippet.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(lukeParallel, findsOneWidget);
      expect(expectedSnippet, findsOneWidget);
      expect(
        tester.widget<Text>(expectedSnippet).style?.fontFamily,
        AppTypography.serifFamily,
      );

      // Tap Luke 24:47 -> opens Reader on Luke 24 with synced bookmark icon
      await tester.tap(lukeParallel);
      final bookmarkedLuke = find.byKey(const Key('verse_bookmarked_icon_47'));
      for (var i = 0; i < 60 && bookmarkedLuke.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(find.text('Luke 24'), findsOneWidget);
      expect(bookmarkedLuke, findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      settingsNotifier.dispose();
      await tester.runAsync(() => db.close());
    },
  );

  testWidgets(
    'BibleReaderPage shows parallel translations for every verse and cross-references across all 4 translations',
    (WidgetTester tester) async {
      setPhoneViewport(tester);
      final baseBooks = parseBooksCsv(
        File('assets/books.csv').readAsStringSync(),
      );

      final lateInit = await tester.runAsync(() async {
        final db = await BibleDatabase.openInMemory(
          factory: databaseFactoryFfi,
        );
        final repository = BibleRepository(db);
        await repository.seedBooks(baseBooks);

        await repository.replaceTranslationVerses(
          BibleTranslation.nwt,
          const <Verse>[
            Verse(bookId: 19, chapter: 83, verse: 1, text: 'NWT Ps 83:1 text.'),
            Verse(
              bookId: 19,
              chapter: 83,
              verse: 18,
              text: 'NWT Пс 83:18 текст.',
            ),
            Verse(
              bookId: 45,
              chapter: 10,
              verse: 13,
              text: 'NWT Рим 10:13 текст.',
            ),
          ],
        );
        await repository.replaceTranslationVerses(
          BibleTranslation.synodal,
          const <Verse>[
            Verse(
              bookId: 19,
              chapter: 82,
              verse: 2,
              text: 'Син Пс 82:2 текст.',
            ),
            Verse(
              bookId: 19,
              chapter: 82,
              verse: 19,
              text: 'Син Пс 82:19 текст.',
            ),
            Verse(
              bookId: 45,
              chapter: 10,
              verse: 13,
              text: 'Син Рим 10:13 текст.',
            ),
          ],
        );
        await repository.replaceTranslationVerses(
          BibleTranslation.nwtEn,
          const <Verse>[
            Verse(bookId: 19, chapter: 83, verse: 1, text: 'EN Ps 83:1 text.'),
            Verse(
              bookId: 19,
              chapter: 83,
              verse: 18,
              text: 'EN Ps 83:18 text.',
            ),
          ],
        );
        await repository.replaceTranslationVerses(
          BibleTranslation.nwtCv,
          const <Verse>[
            Verse(bookId: 19, chapter: 83, verse: 1, text: 'CV Пс 83:1 текст.'),
            Verse(
              bookId: 19,
              chapter: 83,
              verse: 18,
              text: 'CV Пс 83:18 текст.',
            ),
          ],
        );

        final settingsNotifier = AppSettingsNotifier(repository);
        await settingsNotifier.update(
          const AppSettings(translation: BibleTranslation.nwt),
        );
        return (db: db, repository: repository, settings: settingsNotifier);
      });

      final db = lateInit!.db;
      final repository = lateInit.repository;
      final settingsNotifier = lateInit.settings;
      final psalms = baseBooks.firstWhere((b) => b.id == 19);

      await tester.pumpWidget(
        MaterialApp(
          home: BibleReaderPage(
            repository: repository,
            book: psalms,
            initialChapter: 83,
            highlightedVerse: 1,
            settingsNotifier: settingsNotifier,
            hasNwtImported: true,
            importedTranslations: const <BibleTranslation>{
              BibleTranslation.nwt,
              BibleTranslation.synodal,
              BibleTranslation.nwtEn,
              BibleTranslation.nwtCv,
            },
          ),
        ),
      );
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_1')));
      await tester.pumpAndSettle();

      // 1) Ordinary verse with 0 cross-references still opens parallel sheet with all translations.
      await tester.longPress(find.byKey(const Key('verse_tile_1')));
      await tester.pumpAndSettle();
      expect(find.text('Другие переводы'), findsOneWidget);
      await tester.tap(find.byKey(const Key('verse_menu_parallel')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('parallel_passages_sheet')), findsOneWidget);
      final synPs82_2 = find.byKey(const Key('parallel_translation_synodal'));
      for (var i = 0; i < 40 && synPs82_2.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(find.textContaining('Син Пс 82:2 текст.'), findsOneWidget);
      // The translation being read is listed first, for comparison.
      final currentCard = find.byKey(const Key('parallel_translation_current'));
      expect(
        find.descendant(
          of: currentCard,
          matching: find.textContaining('NWT Ps 83:1 text.'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(currentCard).dy,
        lessThan(tester.getTopLeft(synPs82_2).dy),
      );
      expect(find.textContaining('EN Ps 83:1 text.'), findsOneWidget);
      expect(find.textContaining('CV Пс 83:1 текст.'), findsOneWidget);

      // Dismiss and open Пс 83:18 -> shows both all other translations AND cross-references.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.longPress(find.byKey(const Key('verse_tile_18')));
      await tester.pumpAndSettle();
      expect(find.text('Перекрёстные ссылки (4)'), findsOneWidget);
      await tester.tap(find.byKey(const Key('verse_menu_parallel')));
      await tester.pumpAndSettle();

      final synCard = find.byKey(const Key('parallel_translation_synodal'));
      for (var i = 0; i < 40 && synCard.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(
        find.textContaining('Пс 82:19 · Синодальный перевод'),
        findsOneWidget,
      );
      expect(find.textContaining('Син Пс 82:19 текст.'), findsOneWidget);
      expect(
        find.textContaining('Ps 83:18 · New World Translation (EN)'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Пс 83:18 · Ҫӗнӗ тӗнче куҫарӑвӗ (Чӑв.)'),
        findsOneWidget,
      );

      // Cross-references live in their own sheet: Rom 10:13 in NWT.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const Key('verse_tile_18')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('verse_menu_cross_refs')));
      await tester.pumpAndSettle();
      final romRef = find.byKey(const Key('parallel_passage_45_10_13'));
      for (var i = 0; i < 40 && romRef.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.scrollUntilVisible(
        find.byKey(const Key('parallel_passage_45_10_13')),
        120,
        scrollable: find.descendant(
          of: find.byKey(const Key('parallel_passages_sheet')),
          matching: find.byType(Scrollable),
        ),
      );
      final romText = find.textContaining('NWT Рим 10:13 текст.');
      for (var i = 0; i < 40 && romText.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      expect(romText, findsOneWidget);

      // Back to the translations sheet and switch to Synodal directly.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.longPress(find.byKey(const Key('verse_tile_18')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('verse_menu_parallel')));
      await tester.pumpAndSettle();
      for (var i = 0; i < 40 && synCard.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.tap(synCard);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 80)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Псалтирь 82'), findsOneWidget);
      expect(find.textContaining('Син Пс 82:19 текст.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      settingsNotifier.dispose();
      await tester.runAsync(() => db.close());
    },
  );
}
