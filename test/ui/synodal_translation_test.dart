import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/data/synodal_asset_importer.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/main.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/search_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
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

  Future<void> unmountApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
  }

  String createTempDbPath(String prefix) {
    final tempDir = Directory.systemTemp.createTempSync(prefix);
    addTearDown(() {
      if (tempDir.existsSync()) {
        try {
          tempDir.deleteSync(recursive: true);
        } catch (_) {
          // Best-effort cleanup after async close on Windows.
        }
      }
    });
    return p.join(tempDir.path, 'app.db');
  }

  testWidgets(
    'first launch lets user start with Synodal asset and opens Пс 82:19',
    (WidgetTester tester) async {
      setPhoneViewport(tester);
      final dbPath = createTempDbPath('bible_quick_synodal_first_');

      await tester.pumpWidget(
        BibleQuickApp(
          databaseFactory: databaseFactoryFfi,
          databasePath: dbPath,
        ),
      );

      final pickButton = find.byKey(const Key('pick_epub_button'));
      final synodalButton = find.byKey(const Key('use_synodal_button'));
      await pumpUntilFound(tester, synodalButton);
      expect(pickButton, findsOneWidget);
      expect(synodalButton, findsOneWidget);

      await tester.tap(synodalButton);
      await pumpUntilFound(tester, find.byType(QuickInputScreen));
      final readySnack = find.text('Синодальный перевод готов к чтению');
      await pumpUntilFound(tester, readySnack);
      expect(readySnack, findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(QuickInputScreen)))
          .hideCurrentSnackBar();
      await tester.pumpAndSettle();

      // Enter П С -> verify Synodal name Псалтирь -> 8 2 : 1 9 -> Открыть
      await tester.tap(find.byKey(const Key('code_key_П')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('code_key_С')));
      await tester.pump();

      expect(find.textContaining('Псалтирь'), findsWidgets);

      await tester.tap(find.byKey(const Key('num_key_8')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_colon_key')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_9')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_open_key')));

      await pumpUntilFound(tester, find.byType(ReaderScreen));
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_19')));
      await tester.pumpAndSettle();

      expect(find.text('Псалтирь 82'), findsOneWidget);
      expect(find.textContaining('Господь'), findsWidgets);

      await unmountApp(tester);
    },
  );

  testWidgets(
    'reader toggles NWT Ps 83:18 <-> Synodal Ps 82:19 keeping bookmarks synced',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      final allBooks = parseBooksCsv(
        File('assets/books.csv').readAsStringSync(),
      );
      final db = (await tester.runAsync(() async {
        final opened = await BibleDatabase.openInMemory(
          factory: databaseFactoryFfi,
        );
        final repository = BibleRepository(opened);
        await repository.seedBooks(allBooks);
        await repository.replaceTranslationVerses(BibleTranslation.nwt, <Verse>[
          const Verse(
            bookId: 19,
            chapter: 83,
            verse: 18,
            text: 'Чтобы люди знали, что ты, чьё имя Иегова.',
          ),
        ]);
        await SynodalAssetImporter(repository).ensureImported();
        await repository.addBookmark(
          bookId: 19,
          chapter: 83,
          verse: 18,
          note: 'Ключевой стих',
          createdAt: 1000,
        );
        return opened;
      }))!;

      await tester.pumpWidget(BibleQuickApp(existingDatabase: db));
      await pumpUntilFound(tester, find.byType(QuickInputScreen));

      // Open NWT Пс 83:18
      await tester.tap(find.byKey(const Key('code_key_П')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('code_key_С')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_8')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_3')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_colon_key')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_8')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_open_key')));

      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_18')));
      await tester.pumpAndSettle();

      expect(find.text('Псалмы 83'), findsOneWidget);
      expect(find.textContaining('Иегова'), findsOneWidget);
      expect(find.byKey(const Key('verse_note_preview_18')), findsOneWidget);

      // Toggle NWT -> Synodal
      await tester.tap(find.byKey(const Key('reader_translation_toggle')));
      await pumpUntilFound(tester, find.text('Псалтирь 82'));
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_19')));
      await tester.pumpAndSettle();

      expect(find.text('Псалтирь 82'), findsOneWidget);
      expect(find.textContaining('Господь'), findsWidgets);
      expect(find.byKey(const Key('verse_note_preview_19')), findsOneWidget);

      // Toggle back Synodal -> NWT
      await tester.tap(find.byKey(const Key('reader_translation_toggle')));
      await pumpUntilFound(tester, find.text('Псалмы 83'));
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_18')));
      await tester.pumpAndSettle();

      expect(find.text('Псалмы 83'), findsOneWidget);
      expect(find.textContaining('Иегова'), findsOneWidget);

      await unmountApp(tester);
      await tester.runAsync(() => db.close());
    },
  );

  testWidgets(
    'SearchScreen parses Synodal 4 Цар 2:11 and isolates full-text results',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      final allBooks = parseBooksCsv(
        File('assets/books.csv').readAsStringSync(),
      );
      final lateInit = await tester.runAsync(() async {
        final opened = await BibleDatabase.openInMemory(
          factory: databaseFactoryFfi,
        );
        final repository = BibleRepository(opened);
        await repository.seedBooks(allBooks);
        await repository.replaceTranslationVerses(BibleTranslation.nwt, <Verse>[
          const Verse(
            bookId: 12,
            chapter: 2,
            verse: 11,
            text: 'УникальноеСловоПНМ только в ПНМ.',
          ),
        ]);
        await SynodalAssetImporter(repository).ensureImported();
        return (db: opened, repository: repository);
      });
      final db = lateInit!.db;
      final repository = lateInit.repository;

      await tester.pumpWidget(
        MaterialApp(
          home: SearchScreen(
            repository: repository,
            books: allBooks,
            translation: BibleTranslation.synodal,
            debounceDuration: Duration.zero,
            forceLikeFallback: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Reference lookup using Synodal abbreviation 4 Цар
      await tester.enterText(
        find.byKey(const Key('search_input_field')),
        '4 Цар 2:11',
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('search_reference_tile')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('search_reference_tile')),
          matching: find.text('4 Цар 2:11'),
        ),
        findsOneWidget,
      );
      expect(find.text('4 Царств'), findsOneWidget);

      // NWT-only phrase must not match Synodal search
      await tester.enterText(
        find.byKey(const Key('search_input_field')),
        'УникальноеСловоПНМ',
      );
      await pumpUntilFound(
        tester,
        find.byKey(const Key('search_empty_results')),
      );
      expect(find.byKey(const Key('search_empty_results')), findsOneWidget);

      // Synodal phrase returns localized Synodal hit
      await tester.enterText(
        find.byKey(const Key('search_input_field')),
        'колесница огненная',
      );
      await pumpUntilFound(tester, find.byKey(const Key('search_hit_12_2_11')));
      expect(find.text('4 Цар 2:11'), findsOneWidget);

      await unmountApp(tester);
      await tester.runAsync(() => db.close());
    },
  );
}
