import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/about_screen.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/fast_page_route.dart';
import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/settings_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late List<Book> allBooks;

  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('QuickInputScreen UX enhancements', () {
    testWidgets(
      'shows live preview, supports long-press backspace clear, and renders recent bar',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        RecentPassage? openedRecent;
        final recents = List<RecentPassage>.generate(
          5,
          (i) => RecentPassage(
            bookId: 40,
            chapter: i + 1,
            verse: i + 2,
            openedAt: 10000 - i * 100,
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: QuickInputScreen(
              books: allBooks,
              recentPassages: recents,
              loadRecentVerseText: (RecentPassage p) async =>
                  'Текст стиха для проверки карточки последнего чтения.',
              onOpenRecent: (p) => openedRecent = p,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();

        // The last-read card opens the newest passage; the mobile recent row
        // only lists the four older places (no «Последнее» duplicate).
        expect(find.byKey(const Key('last_opened_button')), findsNothing);
        expect(find.textContaining('Последнее'), findsNothing);
        final card = find.byKey(const Key('home_last_read_card'));
        expect(card, findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('home_last_read_reference')))
              .data,
          'Мф 1:2',
        );
        expect(find.byKey(const Key('recent_chip_0')), findsOneWidget);

        await tester.tap(card);
        await tester.pump();
        expect(openedRecent, recents.first);

        await tester.tap(find.byKey(const Key('recent_chip_0')));
        await tester.pump();
        expect(openedRecent, recents[1]);

        await tester.scrollUntilVisible(
          find.byKey(const Key('recent_chip_3')),
          100,
          scrollable: find.descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          ),
        );
        expect(find.byKey(const Key('recent_chip_3')), findsOneWidget);

        // Live preview shows candidate book during prefix selection
        await tester.tap(find.byKey(const Key('code_key_М')));
        await tester.pump();
        expect(find.byKey(const Key('live_preview_text')), findsOneWidget);

        // Long-press letter backspace clears everything
        await tester.longPress(find.byKey(const Key('code_backspace_key')));
        await tester.pump();
        expect(find.text('Код книги'), findsOneWidget);
        expect(find.byKey(const Key('live_preview_text')), findsNothing);

        // Enter М Ф 5 : 3 -> displays "Матфея 5:3"
        await tester.tap(find.byKey(const Key('code_key_М')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('code_key_Ф')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('num_key_5')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('num_colon_key')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('num_key_3')));
        await tester.pump();

        expect(find.text('Матфея 5:3'), findsOneWidget);

        // Long-press numeric backspace resets completely to letter keypad
        await tester.longPress(find.byKey(const Key('num_backspace_key')));
        await tester.pump();
        expect(find.byKey(const Key('code_key_Б')), findsOneWidget);
        expect(find.text('Код книги'), findsOneWidget);
      },
    );

    testWidgets('mirrors numeric keypad horizontally in left-handed mode', (
      WidgetTester tester,
    ) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        MaterialApp(
          home: QuickInputScreen(books: allBooks, leftHandedMode: true),
        ),
      );

      await tester.tap(find.byKey(const Key('code_key_М')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('code_key_Ф')));
      await tester.pump();

      final x1 = tester.getCenter(find.byKey(const Key('num_key_1'))).dx;
      final x3 = tester.getCenter(find.byKey(const Key('num_key_3'))).dx;
      expect(x3, lessThan(x1));

      final xBackspace = tester
          .getCenter(find.byKey(const Key('num_backspace_key')))
          .dx;
      final xColon = tester
          .getCenter(find.byKey(const Key('num_colon_key')))
          .dx;
      expect(xBackspace, lessThan(xColon));
    });

    testWidgets(
      'auto-opens verse 400ms after colon digits and debounces multi-digit verses',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        ScriptureReference? opened;

        await tester.pumpWidget(
          MaterialApp(
            home: QuickInputScreen(
              books: allBooks,
              autoOpenVerse: true,
              autoOpenDelay: const Duration(milliseconds: 400),
              onOpenReference: (ref) => opened = ref,
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('code_key_М')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('code_key_Ф')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('num_key_5')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('num_colon_key')));
        await tester.pump();

        // Tap '1', wait 200ms (should NOT open yet), tap '2' -> forms verse 12
        await tester.tap(find.byKey(const Key('num_key_1')));
        await tester.pump(const Duration(milliseconds: 200));
        expect(opened, isNull);

        await tester.tap(find.byKey(const Key('num_key_2')));
        await tester.pump(const Duration(milliseconds: 300));
        expect(opened, isNull);

        // Verse bounds unknown -> 12 may still grow, so the ambiguous delay applies
        await tester.pump(const Duration(milliseconds: 120));
        expect(opened, isNull);
        await tester.pump(ambiguousVerseExtraDelay);
        expect(opened?.book.id, 40);
        expect(opened?.chapter, 5);
        expect(opened?.verse, 12);
      },
    );
  });

  group('ReaderScreen, Themes, Settings, FastRoute & AboutScreen', () {
    testWidgets(
      'renders superscript verse numbers, bottom chapter nav, drag swipe, fade highlight, and wakelock',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        final matthew = allBooks.firstWhere((b) => b.id == 40);
        const verses = <Verse>[
          Verse(
            bookId: 40,
            chapter: 6,
            verse: 33,
            text: 'Синтетический стих 33.',
          ),
        ];

        final wakelockEvents = <bool>[];
        var prevTaps = 0;
        var nextTaps = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: ReaderScreen(
              book: matthew,
              chapter: 6,
              verses: verses,
              highlightedVerse: 33,
              highlightDuration: const Duration(milliseconds: 2500),
              settings: const AppSettings(
                fontSize: 22.0,
                lineHeight: 1.8,
                fontFamily: ReaderFontFamily.serif,
                keepScreenOn: true,
              ),
              onPreviousChapter: () => prevTaps++,
              onNextChapter: () => nextTaps++,
              onSetWakelock: (enable) async => wakelockEvents.add(enable),
            ),
          ),
        );

        // Superscript verse number present & wakelock enabled on mount
        expect(find.byKey(const Key('verse_number_33')), findsOneWidget);
        expect(wakelockEvents, <bool>[true]);

        // Top AppBar chapter buttons are removed so book + chapter title stays unobstructed
        expect(find.byKey(const Key('prev_chapter_button')), findsNothing);
        expect(find.byKey(const Key('next_chapter_button')), findsNothing);

        // Bottom chapter buttons navigate cleanly
        expect(
          find.byKey(const Key('bottom_next_chapter_button')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('bottom_prev_chapter_button')),
          findsNothing,
        );
        await tester.drag(find.byType(ReaderScreen), const Offset(-150, 0));
        // F22: the page settles on the slowSpatial spring before committing.
        await tester.pumpAndSettle();
        expect(nextTaps, 1);
        expect(prevTaps, 0);

        // Wait past 2500ms highlight duration + 600ms fade animation
        await tester.pump(const Duration(milliseconds: 2600));
        await tester.pump(const Duration(milliseconds: 700));

        // Unmounting disposes timers cleanly and disables wakelock
        await tester.pumpWidget(const SizedBox.shrink());
        expect(wakelockEvents, <bool>[true, false]);
      },
    );

    testWidgets(
      'SettingsSheet persists AMOLED/font/switches, AboutScreen & FastPageRoute work',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        expect(AppTheme.amoledTheme().scaffoldBackgroundColor, Colors.black);
        // F15: FastPageRoute uses the shared AppMotion page transition timings.
        expect(
          FastPageRoute<void>(builder: (_) => const SizedBox())
              .transitionDuration,
          AppMotion.pageTransitionDuration,
        );
        expect(
          FastPageRoute<void>(builder: (_) => const SizedBox())
              .reverseTransitionDuration,
          AppMotion.pageReverseTransitionDuration,
        );

        final db = (await tester.runAsync(
          () => BibleDatabase.openInMemory(factory: databaseFactoryFfi),
        ))!;
        final repository = BibleRepository(db);
        final notifier = AppSettingsNotifier(repository);

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: FilledButton(
                    key: const Key('open_sheet'),
                    onPressed: () => showReaderSettingsSheet(context, notifier),
                    child: const Text('Настройки'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open_sheet')));
        await tester.pumpAndSettle();

        final standardPalette = find.byKey(
          const Key('settings_palette_standard'),
        );
        await tester.ensureVisible(standardPalette);
        await tester.pumpAndSettle();
        await tester.tap(standardPalette);
        await tester.pumpAndSettle();
        final amoledSegment = find.text('AMOLED');
        await tester.ensureVisible(amoledSegment);
        await tester.pumpAndSettle();
        await tester.tap(amoledSegment);
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('settings_font_serif')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('settings_font_serif')));
        await tester.pumpAndSettle();
        await tester.ensureVisible(
          find.byKey(const Key('settings_left_handed_switch')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('settings_left_handed_switch')));
        await tester.pumpAndSettle();

        // Saving is asynchronous: wait until SQLite holds what the notifier
        // shows instead of sleeping a fixed 50 ms.
        for (var i = 0; i < 120; i++) {
          final stored = await tester.runAsync(() => repository.loadSettings());
          if (stored == notifier.value) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
        }

        expect(notifier.value.themeMode, AppThemeMode.amoled);
        expect(notifier.value.fontFamily, ReaderFontFamily.serif);
        expect(notifier.value.leftHandedMode, isTrue);

        // Reload from SQLite to confirm persistence
        final loaded = await tester.runAsync(() => repository.loadSettings());
        expect(loaded?.themeMode, AppThemeMode.amoled);
        expect(loaded?.fontFamily, ReaderFontFamily.serif);
        expect(loaded?.leftHandedMode, isTrue);

        // Close modal bottom sheet cleanly before rendering AboutScreen
        Navigator.of(
          tester.element(find.byKey(const Key('settings_palette_standard'))),
        ).pop();
        await tester.pumpAndSettle();

        // AboutScreen shows the installed version and re-import callback
        var reimported = false;
        await tester.pumpWidget(
          MaterialApp(
            home: AboutScreen(
              appVersion: '1.8.12',
              onReimportEpub: () => reimported = true,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('about_version_text')), findsOneWidget);
        expect(find.text('Версия 1.8.12'), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const Key('about_reimport_button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('about_reimport_button')));
        expect(reimported, isTrue);

        notifier.dispose();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.runAsync(() => db.close());
      },
    );
  });
}
