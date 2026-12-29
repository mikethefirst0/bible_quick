import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/book_catalog_translation.dart';
import 'package:bib_go/domain/book_code_search.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/epub_import_models.dart';
import 'package:bib_go/domain/epub_parser.dart';
import 'package:bib_go/domain/hardware_keyboard_mapper.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/main.dart';
import 'package:bib_go/ui/epub_import_notifier.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../fixtures/synthetic_epub_builder.dart';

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

  test('EN and CV catalogs have unique quick-input codes for all 66 books', () {
    final baseBooks = parseBooksCsv(
      File('assets/books.csv').readAsStringSync(),
    );

    for (final translation in const <BibleTranslation>[
      BibleTranslation.nwtEn,
      BibleTranslation.nwtCv,
    ]) {
      final localized = localizeBooksForTranslation(baseBooks, translation);
      expect(localized, hasLength(66));
      final codes = localized.map((b) => normalizeBookCode(b.code)).toSet();
      expect(codes, hasLength(66), reason: 'Duplicate codes in $translation');

      for (final book in localized) {
        expect(
          BookCodeSearch.findExactByCode(localized, book.code)?.id,
          book.id,
        );
        for (final other in localized) {
          if (other.id != book.id) {
            expect(
              normalizeBookCode(other.code)
                  .startsWith(normalizeBookCode(book.code)),
              isFalse,
              reason:
                  'Prefix collision in ${translation.id}: ${book.code} vs ${other.code}',
            );
          }
        }
      }
    }

    final cvBooks = localizeBooksForTranslation(
      baseBooks,
      BibleTranslation.nwtCv,
    );
    expect(cvBooks.firstWhere((b) => b.id == 4).name, 'Йыша шутлани');
    expect(cvBooks.firstWhere((b) => b.id == 7).name, 'Ертӳҫӗсен кӗнеки');
    expect(cvBooks.firstWhere((b) => b.id == 25).name, 'Иеремия хӳхлевӗ');

    final cvLetters = BookCodeSearch.extractBookCodeLetters(
      localizeBooksForTranslation(baseBooks, BibleTranslation.nwtCv),
    );
    expect(cvLetters, containsAll(<String>['Ҫ', 'Ӳ']));

    // Hardware keyboard accepts Latin letters for EN and Chuvash letters for CV.
    final enController = InputController(
      localizeBooksForTranslation(baseBooks, BibleTranslation.nwtEn),
    );
    final actionG = mapHardwareKeyToQuickInputAction(
      state: enController.state,
      character: 'g',
      isEnter: false,
      isBackspace: false,
      isEscape: false,
      isSpace: false,
      hasModifierKey: false,
    );
    expect((actionG! as QuickInputCodeChar).char, 'G');

    final cvController = InputController(
      localizeBooksForTranslation(baseBooks, BibleTranslation.nwtCv),
    );
    final actionU = mapHardwareKeyToQuickInputAction(
      state: cvController.state,
      character: 'ӳ',
      isEnter: false,
      isBackspace: false,
      isEscape: false,
      isSpace: false,
      hasModifierKey: false,
    );
    expect((actionU! as QuickInputCodeChar).char, 'Ӳ');
  });

  test('partial EPUB parses cleanly when allowPartialBooks is true', () {
    final baseBooks = parseBooksCsv(
      File('assets/books.csv').readAsStringSync(),
    );
    final partialBytes = buildSyntheticMiniEpub(omitLastBook: true);

    // Strict mode throws if books are missing, while partial mode succeeds.
    expect(
      () => parseEpubBytes(partialBytes, expectedBooks: baseBooks),
      throwsA(isA<EpubValidationException>()),
    );
    final parsed = parseEpubBytes(
      partialBytes,
      expectedBooks: baseBooks,
      allowPartialBooks: true,
    );
    expect(parsed.chaptersCount, lessThan(1189));
    expect(parsed.verses, isNotEmpty);
  });

  testWidgets(
    'user can switch to English NWT 2013, import EPUB, use Latin keypad, and switch to Chuvash keypad',
    (WidgetTester tester) async {
      setPhoneViewport(tester);
      final baseBooks = parseBooksCsv(
        File('assets/books.csv').readAsStringSync(),
      );

      final db = (await tester.runAsync(() async {
        final opened = await BibleDatabase.openInMemory(
          factory: databaseFactoryFfi,
        );
        final repository = BibleRepository(opened);
        await repository.seedBooks(baseBooks);
        await repository.replaceTranslationVerses(
          BibleTranslation.nwt,
          const <Verse>[
            Verse(
              bookId: 40,
              chapter: 5,
              verse: 3,
              text: 'Счастливы осознающие свои духовные потребности.',
            ),
          ],
        );
        await repository.replaceTranslationVerses(
          BibleTranslation.nwtCv,
          const <Verse>[
            Verse(
              bookId: 66,
              chapter: 1,
              verse: 1,
              text: 'Иисус Христос ӳлӗмхине кӑтартни.',
            ),
          ],
        );
        return opened;
      }))!;

      await tester.pumpWidget(
        BibleQuickApp(
          existingDatabase: db,
          filePicker: () async => const PickedEpubFile(
            name: 'synthetic_nwt_en.epub',
            path: 'test/fixtures/synthetic_mini_bible.epub',
          ),
        ),
      );

      await pumpUntilFound(tester, find.byType(QuickInputScreen));

      // Translation lives in the title now: tap it -> shows all translations
      await tester.tap(find.byKey(const Key('app_title_translation')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('translation_picker_sheet')), findsOneWidget);
      expect(find.byKey(const Key('translation_option_nwt')), findsOneWidget);
      expect(
        find.byKey(const Key('translation_option_synodal')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('translation_option_nwt_en')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('translation_option_nwt_cv')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('translation_option_nwt_en')));
      await pumpUntilFound(tester, find.byKey(const Key('pick_epub_button')));

      // Dismiss SnackBar if present and pick synthetic EPUB for nwtEn
      ScaffoldMessenger.of(
        tester.element(find.byKey(const Key('pick_epub_button'))),
      ).hideCurrentSnackBar();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('pick_epub_button')));
      await pumpUntilFound(tester, find.byType(QuickInputScreen));
      await tester.pump();

      // Latin keypad and English abbreviation scheme are active: M -> T -> 5:3 -> Открыть
      final enScheme = find.byKey(const Key('abbreviation_scheme_card'));
      expect(enScheme, findsOneWidget);
      // D3: the idle scheme is collapsed by default; expand it to read it.
      await tester.tap(find.byKey(const Key('scheme_toggle_button')));
      await tester.pumpAndSettle();
      for (final label in const <String>[
        'M',
        'T',
        'Matthew',
        'Mark',
        'Micah',
        'Malachi',
      ]) {
        expect(
          find.descendant(of: enScheme, matching: find.text(label)),
          findsOneWidget,
        );
      }

      // The import result SnackBar floats over the bottom key row on phones;
      // drop it so the numeric keypad can be tapped.
      ScaffoldMessenger.of(
        tester.element(enScheme),
      ).removeCurrentSnackBar();
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('code_key_M')), findsOneWidget);
      await tester.tap(find.byKey(const Key('code_key_M')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('code_key_T')));
      await tester.pump();

      expect(find.text('Matthew'), findsOneWidget);
      await tester.tap(find.byKey(const Key('num_key_5')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_3')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_open_key')));

      await pumpUntilFound(tester, find.byType(ReaderScreen));
      await tester.pumpAndSettle();
      expect(find.text('Matthew 5'), findsOneWidget);

      // Reader translation toggle opens 4-translation picker when EN/CV are imported
      await tester.tap(find.byKey(const Key('reader_translation_toggle')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('reader_translation_picker_sheet')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('reader_translation_option_nwt')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('reader_translation_option_synodal')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('reader_translation_option_nwt_en')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('reader_translation_option_nwt_cv')),
        findsOneWidget,
      );

      // Dismiss picker sheet and navigate back to QuickInputScreen
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Switch to Chuvash NWT (already imported in DB) -> Chuvash scheme + keypad with Ӳ
      await tester.tap(find.byKey(const Key('app_more_menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('menu_item_translation')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('translation_option_nwt_cv')));
      await pumpUntilFound(tester, find.byKey(const Key('code_key_Ӳ')));
      await tester.pumpAndSettle();

      final cvScheme = find.byKey(const Key('abbreviation_scheme_card'));
      expect(cvScheme, findsOneWidget);
      // D3: the idle scheme is collapsed by default; expand it to read it.
      await tester.tap(find.byKey(const Key('scheme_toggle_button')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: cvScheme, matching: find.text('Матфей')),
        findsOneWidget,
      );

      expect(find.byKey(const Key('code_key_Ӳ')), findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(QuickInputScreen)))
          .hideCurrentSnackBar();
      await tester.ensureVisible(find.byKey(const Key('code_key_Ӳ')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('code_key_Ӳ')));
      await tester.pump();

      expect(find.text('Ӳлӗмхине'), findsOneWidget);

      await unmountApp(tester);
      await tester.runAsync(() => db.close());
    },
  );

  testWidgets(
    'ReaderScreen empty chapter state invites switching translation',
    (WidgetTester tester) async {
      setPhoneViewport(tester);
      final baseBooks = parseBooksCsv(
        File('assets/books.csv').readAsStringSync(),
      );
      final genesisCv = localizeBookForTranslation(
        baseBooks.firstWhere((b) => b.id == 1),
        BibleTranslation.nwtCv,
      );
      var switched = false;

      await tester.pumpWidget(
        MaterialApp(
          home: ReaderScreen(
            book: genesisCv,
            chapter: 1,
            verses: const <Verse>[],
            activeTranslation: BibleTranslation.nwtCv,
            onToggleTranslation: () => switched = true,
          ),
        ),
      );

      expect(find.text('Стихи не найдены'), findsOneWidget);
      final switchBtn = find.byKey(
        const Key('empty_chapter_switch_translation_button'),
      );
      expect(switchBtn, findsOneWidget);
      await tester.tap(switchBtn);
      await tester.pump();
      expect(switched, isTrue);
    },
  );
}
