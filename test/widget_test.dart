import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/main.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/epub_import_notifier.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/search_screen.dart';
import 'package:flutter/services.dart';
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

  List<String> installClipboardSpy() {
    final copiedTexts = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map<dynamic, dynamic>;
        copiedTexts.add(args['text'] as String);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    return copiedTexts;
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
    'first launch imports EPUB and opens imported verse in ReaderScreen',
    (WidgetTester tester) async {
      setPhoneViewport(tester);
      final dbPath = createTempDbPath('bible_quick_e2e_');

      await tester.pumpWidget(
        BibleQuickApp(
          databaseFactory: databaseFactoryFfi,
          databasePath: dbPath,
          filePicker: () async => const PickedEpubFile(
            name: 'synthetic_mini_bible.epub',
            path: 'test/fixtures/synthetic_mini_bible.epub',
          ),
        ),
      );

      final pickButton = find.byKey(const Key('pick_epub_button'));
      await pumpUntilFound(tester, pickButton);
      expect(pickButton, findsOneWidget);
      expect(pickButton, findsOneWidget);
      expect(find.text('Импорт Библии'), findsOneWidget);

      await tester.tap(pickButton);
      await pumpUntilFound(tester, find.byType(QuickInputScreen));

      expect(find.byKey(const Key('app_title_translation')), findsOneWidget);

      // Navigate to Psalms 1:2 (П -> С -> 1 : 2 -> Открыть)
      await tester.tap(find.byKey(const Key('code_key_П')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('code_key_С')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_colon_key')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_open_key')));

      await pumpUntilFound(tester, find.byType(ReaderScreen));
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_2')));
      await tester.pumpAndSettle();

      expect(find.text('Псалмы 1'), findsOneWidget);
      expect(find.textContaining('Synthetic psalm two.'), findsOneWidget);

      // Return to QuickInputScreen and verify SearchScreen + BookmarksScreen open
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Back from the reader lands on a clean input screen; the previous
      // verse stays reachable through the last-read card at the top.
      expect(find.byKey(const Key('num_open_key')), findsNothing);
      expect(find.byKey(const Key('code_key_П')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
        'Код книги',
      );
      await pumpUntilFound(
        tester,
        find.byKey(const Key('home_last_read_card')),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('home_last_read_reference')))
            .data,
        'Пс 1:2',
      );
      // The mobile recent row no longer duplicates the newest place.
      expect(find.byKey(const Key('last_opened_button')), findsNothing);

      await tester.tap(find.byKey(const Key('open_search_button')));
      await tester.pumpAndSettle();
      expect(find.byType(SearchScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('app_more_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu_item_bookmarks')));
      await tester.pump();
      await pumpUntilFound(tester, find.byType(BookmarksScreen));
      await tester.pumpAndSettle();
      expect(find.byType(BookmarksScreen), findsOneWidget);

      await unmountApp(tester);
    },
  );

  testWidgets(
    'existing imported DB skips ImportEpubScreen and opens verse directly',
    (WidgetTester tester) async {
      setPhoneViewport(tester);
      final copiedTexts = installClipboardSpy();

      final allBooks = parseBooksCsv(
        File('assets/books.csv').readAsStringSync(),
      );
      final db = (await tester.runAsync(() async {
        final opened = await BibleDatabase.openInMemory(
          factory: databaseFactoryFfi,
        );
        final repository = BibleRepository(opened);
        await repository.seedBooks(allBooks);
        await opened.insert(
          BibleDatabase.versesTable,
          const Verse(
            bookId: 40,
            chapter: 6,
            verse: 33,
            text: 'Синтетический текст Матфея 6:33.',
          ).toMap(),
        );
        return opened;
      }))!;

      await tester.pumpWidget(BibleQuickApp(existingDatabase: db));

      await pumpUntilFound(tester, find.byType(QuickInputScreen));
      expect(find.byKey(const Key('pick_epub_button')), findsNothing);

      // Enter М -> Ф -> 6 : 3 3 -> Открыть
      await tester.tap(find.byKey(const Key('code_key_М')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('code_key_Ф')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_6')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_colon_key')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_3')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_3')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_open_key')));

      await pumpUntilFound(tester, find.byType(ReaderScreen));
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();

      expect(find.text('Матфея 6'), findsOneWidget);
      expect(
        find.textContaining('Синтетический текст Матфея 6:33.'),
        findsOneWidget,
      );
      expect(copiedTexts, <String>[
        'Мф 6:33 «Синтетический текст Матфея 6:33.»',
      ]);

      await unmountApp(tester);
      await tester.runAsync(() => db.close());
    },
  );

  testWidgets(
    'invalid EPUB displays validation error and remains on ImportEpubScreen',
    (WidgetTester tester) async {
      setPhoneViewport(tester);
      final dbPath = createTempDbPath('bible_quick_bad_epub_');

      await tester.pumpWidget(
        BibleQuickApp(
          databaseFactory: databaseFactoryFfi,
          databasePath: dbPath,
          filePicker: () async => PickedEpubFile(
            name: 'broken.epub',
            bytes: Uint8List.fromList(const <int>[1, 2, 3, 4]),
          ),
        ),
      );

      final pickButton = find.byKey(const Key('pick_epub_button'));
      await pumpUntilFound(tester, pickButton);
      expect(pickButton, findsOneWidget);

      await tester.tap(pickButton);
      await pumpUntilFound(tester, find.byKey(const Key('import_error_text')));

      expect(find.byKey(const Key('import_error_text')), findsOneWidget);
      expect(find.byType(QuickInputScreen), findsNothing);
      expect(pickButton, findsOneWidget);

      await unmountApp(tester);
    },
  );

  testWidgets(
    'BibleQuickApp enforces SQLite chapter max verses in QuickInputScreen and SearchScreen',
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
        await opened.transaction((txn) async {
          for (var v = 1; v <= 33; v++) {
            await txn.insert(
              BibleDatabase.versesTable,
              Verse(
                bookId: 49,
                chapter: 5,
                verse: v,
                text: 'Синтетический стих Эфесянам 5:$v.',
              ).toMap(),
            );
          }
        });
        return opened;
      }))!;

      await tester.pumpWidget(BibleQuickApp(existingDatabase: db));
      await pumpUntilFound(tester, find.byType(QuickInputScreen));

      // QuickInputScreen: Э -> Ф -> 5 -> : -> 3 -> '5' is disabled
      await tester.tap(find.byKey(const Key('code_key_Э')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('code_key_Ф')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_5')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_colon_key')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_3')));
      await tester.pump();

      final digit5 = tester.widget<ButtonStyleButton>(
        find.byKey(const Key('num_key_5')),
      );
      expect(digit5.onPressed, isNull);

      // Verify SearchScreen rejects Эф 5:35 in Reference mode and accepts Эф 5:33
      await tester.tap(find.byKey(const Key('open_search_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('search_mode_reference')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('search_input_field')),
        'Эф 5:35',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('search_invalid_reference_text')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('search_input_field')),
        'Эф 5:33',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('search_reference_tile')), findsOneWidget);

      await unmountApp(tester);
      await tester.runAsync(() => db.close());
    },
  );
}
