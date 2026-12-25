import 'package:bib_go/data/android_launcher_bridge.dart';
import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/main.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const launcherChannel = MethodChannel(AndroidLauncherBridge.channelName);

  late Database db;
  late BibleRepository repository;
  late List<Book> allBooks;

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
    await repository.loadBooksFromAssets();
    allBooks = await repository.getAllBooks();

    await db.transaction((txn) async {
      await txn.insert(
        BibleDatabase.versesTable,
        const Verse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Синтетический стих Матфея 6:33.',
        ).toMap(),
      );
      await txn.insert(
        BibleDatabase.versesTable,
        const Verse(
          bookId: 46,
          chapter: 13,
          verse: 4,
          text: 'Синтетический стих 1 Коринфянам 13:4.',
        ).toMap(),
      );
    });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(launcherChannel, null);
    await db.close();
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<void> flushFfiAndSettle(WidgetTester tester) async {
    // Several short real-time waits: one fixed 50 ms wait is flaky under load.
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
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

  testWidgets(
    'BibleReaderPage creates, updates, and deletes a verse note persisted in SQLite',
    (WidgetTester tester) async {
      setPhoneViewport(tester);
      final matthew = allBooks.firstWhere((b) => b.id == 40);

      await tester.pumpWidget(
        MaterialApp(
          home: BibleReaderPage(
            repository: repository,
            book: matthew,
            initialChapter: 6,
            highlightedVerse: 33,
          ),
        ),
      );
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();

      // Long-press verse 33 -> open note dialog
      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('verse_menu_note')), findsOneWidget);
      expect(find.text('Заметка'), findsOneWidget);

      await tester.tap(find.byKey(const Key('verse_menu_note')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('verse_note_input')),
        '  Синтетическая заметка  ',
      );
      await tester.tap(find.byKey(const Key('verse_note_save_button')));
      await flushFfiAndSettle(tester);

      expect(find.text('Заметка сохранена'), findsOneWidget);
      expect(find.byKey(const Key('verse_bookmarked_icon_33')), findsOneWidget);
      expect(find.byKey(const Key('verse_note_preview_33')), findsOneWidget);
      expect(find.text('Синтетическая заметка'), findsOneWidget);

      final savedBookmarks = await tester.runAsync(
        () => repository.listBookmarks(),
      );
      expect(savedBookmarks, hasLength(1));
      expect(savedBookmarks!.first.note, 'Синтетическая заметка');

      // Long-press verse 33 again -> edit & delete note
      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      expect(find.text('Изменить заметку'), findsOneWidget);

      await tester.tap(find.byKey(const Key('verse_menu_note')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('verse_note_delete_button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('verse_note_delete_button')));
      await flushFfiAndSettle(tester);

      expect(find.text('Заметка удалена'), findsOneWidget);
      expect(find.byKey(const Key('verse_note_preview_33')), findsNothing);
      expect(find.byKey(const Key('verse_bookmarked_icon_33')), findsOneWidget);

      final updatedBookmarks = await tester.runAsync(
        () => repository.listBookmarks(),
      );
      expect(updatedBookmarks, hasLength(1));
      expect(updatedBookmarks!.first.note, isNull);
    },
  );

  testWidgets(
    'BookmarksScreen edits bookmark notes inline and persists changes',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      await tester.runAsync(() async {
        await repository.addBookmark(
          bookId: 40,
          chapter: 6,
          verse: 33,
          createdAt: 1000,
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: BookmarksScreen(repository: repository, books: allBooks),
        ),
      );
      await flushFfiAndSettle(tester);

      final noteBtn = find.byKey(const Key('bookmark_note_button_40_6_33'));
      expect(noteBtn, findsOneWidget);

      await tester.tap(noteBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('verse_note_input')),
        'Заметка из списка',
      );
      await tester.tap(find.byKey(const Key('verse_note_save_button')));
      await flushFfiAndSettle(tester);

      expect(find.text('Заметка сохранена'), findsOneWidget);
      expect(find.text('Матфея · Заметка из списка'), findsOneWidget);

      final persisted = await tester.runAsync(() => repository.listBookmarks());
      expect(persisted!.first.note, 'Заметка из списка');
    },
  );

  testWidgets(
    'BibleReaderPage pins chapter shortcut via MethodChannel with user feedback',
    (WidgetTester tester) async {
      setPhoneViewport(tester);
      final matthew = allBooks.firstWhere((b) => b.id == 40);
      final recordedCalls = <MethodCall>[];
      var pinResponse = true;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(launcherChannel, (call) async {
            recordedCalls.add(call);
            if (call.method == 'pinChapterShortcut') {
              return pinResponse;
            }
            return null;
          });

      await tester.pumpWidget(
        MaterialApp(
          home: BibleReaderPage(
            repository: repository,
            book: matthew,
            initialChapter: 6,
            highlightedVerse: 33,
          ),
        ),
      );
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('pin_chapter_shortcut_button')),
        findsNothing,
      );

      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();

      final pinMenuItem = find.byKey(const Key('verse_menu_pin_shortcut'));
      expect(pinMenuItem, findsOneWidget);

      await tester.tap(pinMenuItem);
      await tester.pumpAndSettle();

      expect(recordedCalls, hasLength(1));
      expect(recordedCalls.single.method, 'pinChapterShortcut');
      expect(recordedCalls.single.arguments, const <String, Object>{
        'shortcutId': 'chapter_40_6',
        'bookId': 40,
        'chapter': 6,
        'shortLabel': 'Мф 6',
        'longLabel': 'Матфея 6',
      });
      expect(find.text('Ярлык добавлен на рабочий стол'), findsOneWidget);

      // Verify unsupported launcher response via verse context menu
      pinResponse = false;
      await tester.longPress(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      await tester.tap(pinMenuItem);
      await tester.pumpAndSettle();
      expect(
        find.text('Ярлыки не поддерживаются на этом устройстве'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'BibleQuickApp opens cold-start and warm-start Intent passages and syncs home widget',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      final widgetUpdates = <Map<Object?, Object?>>[];
      var consumedColdStart = false;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(launcherChannel, (call) async {
            switch (call.method) {
              case 'consumeInitialLaunchPassage':
                if (consumedColdStart) {
                  return null;
                }
                consumedColdStart = true;
                return const <String, Object>{
                  'bookId': 40,
                  'chapter': 6,
                  'verse': 33,
                };
              case 'updateLastPassageWidget':
                if (call.arguments is Map<Object?, Object?>) {
                  widgetUpdates.add(call.arguments! as Map<Object?, Object?>);
                }
                return true;
              default:
                return null;
            }
          });

      await tester.pumpWidget(BibleQuickApp(existingDatabase: db));

      // Cold start from widget/shortcut skips waiting on QuickInputScreen and opens reader
      await pumpUntilFound(tester, find.byType(ReaderScreen));
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();

      expect(find.text('Матфея 6'), findsOneWidget);
      expect(
        widgetUpdates.any(
          (args) =>
              args['bookId'] == 40 &&
              args['chapter'] == 6 &&
              args['verse'] == 33 &&
              args['referenceLabel'] == 'Мф 6:33' &&
              args['bookName'] == 'Матфея',
        ),
        isTrue,
      );

      // Simulate Android onNewIntent push while app is running
      final codec = launcherChannel.codec;
      final encodedMessage = codec.encodeMethodCall(
        const MethodCall('onOpenPassageFromIntent', <String, Object>{
          'bookId': 46,
          'chapter': 13,
          'verse': 4,
        }),
      );
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        AndroidLauncherBridge.channelName,
        encodedMessage,
        (_) {},
      );

      await pumpUntilFound(tester, find.text('1 Коринфянам 13'));
      await pumpUntilFound(tester, find.byKey(const Key('verse_tile_4')));
      await tester.pumpAndSettle();

      expect(find.text('1 Коринфянам 13'), findsOneWidget);
      expect(
        widgetUpdates.any(
          (args) =>
              args['bookId'] == 46 &&
              args['chapter'] == 13 &&
              args['verse'] == 4 &&
              args['referenceLabel'] == '1 Кор 13:4' &&
              args['bookName'] == '1 Коринфянам',
        ),
        isTrue,
      );

      await unmountApp(tester);
    },
  );
}
