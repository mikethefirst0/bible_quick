import 'dart:io';

import 'package:bib_go/domain/book_catalog_translation.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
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

  void expectAllButtonsAtLeast48dp(WidgetTester tester) {
    final buttonFinder = find.byWidgetPredicate(
      (widget) => widget is ButtonStyleButton || widget is IconButton,
    );
    final elements = buttonFinder.evaluate().toList();
    expect(elements, isNotEmpty);

    for (final element in elements) {
      final size = tester.getSize(find.byWidget(element.widget));
      expect(
        size.width,
        greaterThanOrEqualTo(48.0),
        reason: 'Button ${element.widget.key} width ${size.width} < 48dp',
      );
      expect(
        size.height,
        greaterThanOrEqualTo(48.0),
        reason: 'Button ${element.widget.key} height ${size.height} < 48dp',
      );
    }
  }

  group('QuickInputScreen', () {
    testWidgets('uses no system keyboard, buttons >= 48dp, and opens verse', (
      WidgetTester tester,
    ) async {
      setPhoneViewport(tester);
      ScriptureReference? opened;

      await tester.pumpWidget(
        MaterialApp(
          home: QuickInputScreen(
            books: allBooks,
            onOpenReference: (ref) => opened = ref,
          ),
        ),
      );

      // No TextField / EditableText (no system keyboard)
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(EditableText), findsNothing);

      // All letter-keypad buttons >= 48dp
      expectAllButtonsAtLeast48dp(tester);

      // Tap 'П' -> 'С','Р','П','Л' remain enabled; 'Б' disabled
      await tester.tap(find.byKey(const Key('code_key_П')));
      await tester.pump();

      for (final allowed in const <String>['С', 'Р', 'П', 'Л']) {
        final btn = tester.widget<ButtonStyleButton>(
          find.byKey(Key('code_key_$allowed')),
        );
        expect(btn.onPressed, isNotNull, reason: '$allowed should be enabled');
      }
      final disabledB = tester.widget<ButtonStyleButton>(
        find.byKey(const Key('code_key_Б')),
      );
      expect(disabledB.onPressed, isNull);

      // Tap 'С' -> switches to numeric keypad
      await tester.tap(find.byKey(const Key('code_key_С')));
      await tester.pump();

      expect(find.byKey(const Key('num_open_key')), findsOneWidget);
      expectAllButtonsAtLeast48dp(tester);

      // Enter "5" "3" ":" "1" "7" and tap "Открыть"
      await tester.tap(find.byKey(const Key('num_key_5')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_3')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_colon_key')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_7')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_open_key')));
      await tester.pump();

      expect(opened?.book.id, 19);
      expect(opened?.book.code, 'ПС');
      expect(opened?.chapter, 53);
      expect(opened?.verse, 17);

      // Opening a verse leaves a clean input screen for the next reference.
      expect(find.byKey(const Key('num_open_key')), findsNothing);
      expect(find.byKey(const Key('code_key_П')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
        'Код книги',
      );
    });

    testWidgets(
      'shows readable translation name in the header with full name in tooltip',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        await tester.pumpWidget(
          MaterialApp(home: QuickInputScreen(books: allBooks)),
        );

        final title = find.byKey(const Key('app_title_translation'));
        expect(title, findsOneWidget);
        expect(
          find.descendant(
            of: title,
            matching: find.text(BibleTranslation.nwt.shortName),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: title,
            matching: find.text(BibleTranslation.nwt.shortLabel),
          ),
          findsNothing,
        );
        expect(
          find.descendant(
            of: title,
            matching: find.text(BibleTranslation.nwt.displayName),
          ),
          findsNothing,
        );
        expect(
          tester
              .widget<Tooltip>(
                find.ancestor(of: title, matching: find.byType(Tooltip)).first,
              )
              .message,
          BibleTranslation.nwt.displayName,
        );

        // Switching the translation updates the readable header label.
        final synBooks = localizeBooksForTranslation(
          allBooks,
          BibleTranslation.synodal,
        );
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey<String>('synodal_header'),
            home: QuickInputScreen(
              books: synBooks,
              activeTranslation: BibleTranslation.synodal,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byKey(const Key('app_title_translation')),
            matching: find.text(BibleTranslation.synodal.shortName),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'disables invalid chapter digits and supports backspace return',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        await tester.pumpWidget(
          MaterialApp(home: QuickInputScreen(books: allBooks)),
        );

        // Select Руфь (Р -> У, 4 chapters)
        await tester.tap(find.byKey(const Key('code_key_Р')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('code_key_У')));
        await tester.pump();

        expect(find.byKey(const Key('num_open_key')), findsOneWidget);

        final digit4 = tester.widget<ButtonStyleButton>(
          find.byKey(const Key('num_key_4')),
        );
        expect(digit4.onPressed, isNotNull);

        final digit5 = tester.widget<ButtonStyleButton>(
          find.byKey(const Key('num_key_5')),
        );
        expect(digit5.onPressed, isNull);

        // Backspace returns to letter keypad ('Р')
        await tester.tap(find.byKey(const Key('num_backspace_key')));
        await tester.pump();

        expect(find.byKey(const Key('num_open_key')), findsNothing);
        expect(find.byKey(const Key('code_key_Ф')), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
          'Р',
        );
      },
    );

    testWidgets(
      'disables verse digits beyond maxVersesByChapter (e.g. Эф 5:35 blocked when max=33)',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        ScriptureReference? opened;
        await tester.pumpWidget(
          MaterialApp(
            home: QuickInputScreen(
              books: allBooks,
              maxVersesByChapter: const <({int bookId, int chapter}), int>{
                (bookId: 49, chapter: 5): 33,
              },
              onOpenReference: (ref) => opened = ref,
            ),
          ),
        );

        // Select Эфесянам (Э -> Ф), chapter 5, ':'
        await tester.tap(find.byKey(const Key('code_key_Э')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('code_key_Ф')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('num_key_5')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('num_colon_key')));
        await tester.pump();

        expect(find.text('Введите стих (1–33)'), findsOneWidget);

        // Tap '3' -> 'Эфесянам 5:3', only 0..3 enabled (4..9 disabled!)
        await tester.tap(find.byKey(const Key('num_key_3')));
        await tester.pump();

        for (final d in const <int>[0, 1, 2, 3]) {
          final btn = tester.widget<ButtonStyleButton>(
            find.byKey(Key('num_key_$d')),
          );
          expect(
            btn.onPressed,
            isNotNull,
            reason: 'num_key_$d should be enabled',
          );
        }
        for (final d in const <int>[4, 5, 6, 7, 8, 9]) {
          final btn = tester.widget<ButtonStyleButton>(
            find.byKey(Key('num_key_$d')),
          );
          expect(
            btn.onPressed,
            isNull,
            reason: 'num_key_$d should be disabled',
          );
        }

        // Tapping disabled '5' does not change input; tapping '3' + Открыть opens 5:33
        await tester.tap(find.byKey(const Key('num_key_5')));
        await tester.pump();
        expect(
          tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
          'Эфесянам 5:3',
        );

        await tester.tap(find.byKey(const Key('num_key_3')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('num_open_key')));
        await tester.pump();

        expect(opened?.book.id, 49);
        expect(opened?.chapter, 5);
        expect(opened?.verse, 33);
      },
    );

    testWidgets(
      'G6: idle has no scheme row; codes button opens the sheet; typing shows continuations',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        await tester.pumpWidget(
          MaterialApp(home: QuickInputScreen(books: allBooks)),
        );

        // G6: the permanent idle scheme row is gone from between the input
        // card and the keypad; its entry is the small «Сокращения» text button
        // inside the input card.
        final schemeCard = find.byKey(const Key('abbreviation_scheme_card'));
        expect(schemeCard, findsNothing);
        expect(find.text('Схема ввода сокращений'), findsNothing);
        final codesButton = find.byKey(const Key('input_codes_button'));
        expect(codesButton, findsOneWidget);
        expect(
          find.descendant(of: codesButton, matching: find.text('Сокращения')),
          findsOneWidget,
        );
        expectAllButtonsAtLeast48dp(tester);

        // The button opens the full abbreviations sheet.
        await tester.tap(codesButton);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('book_codes_list')), findsOneWidget);
        expect(find.text('Список всех сокращений'), findsOneWidget);
        await tester.tap(find.byKey(const Key('close_codes_sheet_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('book_codes_list')), findsNothing);

        // Entering a prefix shows the live continuation scheme, which expands
        // automatically, and takes the codes button away.
        await tester.tap(find.byKey(const Key('code_key_П')));
        await tester.pump();

        expect(schemeCard, findsNothing);
        expect(codesButton, findsNothing);
        final contScheme = find.byKey(
          const Key('book_continuation_scheme_card'),
        );
        expect(contScheme, findsOneWidget);
        for (final label in const <String>[
          'С',
          'Р',
          'Л',
          'Псалмы',
          'Притчи',
          'Песнь песней',
          'Плач Иеремии',
        ]) {
          expect(
            find.descendant(of: contScheme, matching: find.text(label)),
            findsOneWidget,
          );
        }

        // Backspacing back to empty prefix hides the continuation card and
        // brings the codes button back — still without any idle scheme row.
        await tester.tap(find.byKey(const Key('code_backspace_key')));
        await tester.pump();

        expect(contScheme, findsNothing);
        expect(schemeCard, findsNothing);
        expect(codesButton, findsOneWidget);
      },
    );

    testWidgets(
      'auto-inserts ":" after unambiguous chapter (Мф 28) and opens 28:19 without tapping ":"',
      (WidgetTester tester) async {
        setPhoneViewport(tester);
        ScriptureReference? opened;

        await tester.pumpWidget(
          MaterialApp(
            home: QuickInputScreen(
              books: allBooks,
              maxVersesByChapter: const <({int bookId, int chapter}), int>{
                (bookId: 40, chapter: 28): 20,
              },
              onOpenReference: (ref) => opened = ref,
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('code_key_М')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('code_key_Ф')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('num_key_2')));
        await tester.pump();
        expect(
          tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
          'Матфея 2',
        );

        await tester.tap(find.byKey(const Key('num_key_8')));
        await tester.pump();
        expect(
          tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
          'Матфея 28:',
        );
        expect(find.text('Введите стих (1–20)'), findsOneWidget);
        expectAllButtonsAtLeast48dp(tester);

        await tester.tap(find.byKey(const Key('num_key_1')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('num_key_9')));
        await tester.pump();
        expect(
          tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
          'Матфея 28:19',
        );

        await tester.tap(find.byKey(const Key('num_open_key')));
        await tester.pump();
        expect(opened?.book.id, 40);
        expect(opened?.chapter, 28);
        expect(opened?.verse, 19);
      },
    );

    testWidgets(
      'auto ":" does not trigger auto-open until a verse digit is entered',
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
        await tester.tap(find.byKey(const Key('num_key_2')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('num_key_8')));
        await tester.pump(const Duration(milliseconds: 800));
        expect(opened, isNull);

        await tester.tap(find.byKey(const Key('num_key_5')));
        await tester.pump(const Duration(milliseconds: 450));
        expect(opened, isNull); // 28:5 may still become 28:5x
        await tester.pump(ambiguousVerseExtraDelay);
        expect(opened?.book.id, 40);
        expect(opened?.chapter, 28);
        expect(opened?.verse, 5);
      },
    );

    testWidgets(
      'codes button opens full 66-book abbreviations sheet without top help button, filters NT, and selects book',
      (WidgetTester tester) async {
        setPhoneViewport(tester);

        await tester.pumpWidget(
          MaterialApp(home: QuickInputScreen(books: allBooks)),
        );

        expect(find.byKey(const Key('open_codes_help_button')), findsNothing);
        expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
        final codesButton = find.byKey(const Key('input_codes_button'));
        expect(codesButton, findsOneWidget);
        expectAllButtonsAtLeast48dp(tester);

        await tester.tap(codesButton);
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('book_codes_list')), findsOneWidget);
        expect(find.text('Список всех сокращений'), findsOneWidget);
        expect(find.byKey(const Key('book_code_row_1')), findsOneWidget);

        // Filter to New Testament -> hides Genesis (1), reveals Matthew (40).
        await tester.tap(find.byKey(const Key('codes_filter_nt')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('book_code_row_1')), findsNothing);
        expect(find.byKey(const Key('book_code_row_40')), findsOneWidget);

        // Tap Matthew -> closes sheet and switches directly to chapter entry.
        await tester.tap(find.byKey(const Key('book_code_row_40')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('book_codes_list')), findsNothing);
        expect(find.byKey(const Key('num_open_key')), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
          'Матфея',
        );
      },
    );

    testWidgets(
      'shows short continuation schemes for multi-branch prefixes across all translations',
      (WidgetTester tester) async {
        // 1) Russian NWT on compact 360x720 phone: typing 'И' renders all 10 books at once.
        tester.view.physicalSize = const Size(360, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(home: QuickInputScreen(books: allBooks)),
        );

        await tester.tap(find.byKey(const Key('code_key_И')));
        await tester.pump();

        final ruScheme = find.byKey(const Key('book_continuation_scheme_card'));
        expect(ruScheme, findsOneWidget);
        expect(
          find.descendant(
            of: ruScheme,
            matching: find.text('Продолжения для «И» (10)'),
          ),
          findsOneWidget,
        );
        for (final name in const <String>[
          'Исход',
          'Иов',
          'Исаия',
          'Иеремия',
          'Иезекииль',
          'Иоиль',
          'Иона',
          'Иоанна',
          'Иакова',
          'Иуды',
        ]) {
          expect(
            find.descendant(of: ruScheme, matching: find.text(name)),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);

        // 2) Synodal: typing '1' shows localized Synodal names.
        final synBooks = localizeBooksForTranslation(
          allBooks,
          BibleTranslation.synodal,
        );
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey<String>('synodal_test'),
            home: QuickInputScreen(
              books: synBooks,
              activeTranslation: BibleTranslation.synodal,
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('code_key_1')));
        await tester.pump();
        final synScheme = find.byKey(
          const Key('book_continuation_scheme_card'),
        );
        expect(synScheme, findsOneWidget);
        expect(
          find.descendant(of: synScheme, matching: find.text('1 Царств')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: synScheme,
            matching: find.text('1 Паралипоменон'),
          ),
          findsOneWidget,
        );

        // 3) English NWT: typing 'J' shows 8 continuations, then 'O' narrows to 'JO' (5).
        final enBooks = localizeBooksForTranslation(
          allBooks,
          BibleTranslation.nwtEn,
        );
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey<String>('en_test'),
            home: QuickInputScreen(
              books: enBooks,
              activeTranslation: BibleTranslation.nwtEn,
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('code_key_J')));
        await tester.pump();
        final enScheme = find.byKey(const Key('book_continuation_scheme_card'));
        expect(enScheme, findsOneWidget);
        for (final name in const <String>[
          'Joshua',
          'Judges',
          'Jonah',
          'John',
          'Jude',
        ]) {
          expect(
            find.descendant(of: enScheme, matching: find.text(name)),
            findsOneWidget,
          );
        }
        await tester.tap(find.byKey(const Key('code_key_O')));
        await tester.pump();
        expect(
          find.descendant(
            of: enScheme,
            matching: find.text('Продолжения для «JO» (5)'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: enScheme, matching: find.text('Jude')),
          findsNothing,
        );
        expect(
          find.descendant(of: enScheme, matching: find.text('H')),
          findsOneWidget,
        );

        // 4) Chuvash NWT: typing 'Е' shows Chuvash continuations cleanly.
        final cvBooks = localizeBooksForTranslation(
          allBooks,
          BibleTranslation.nwtCv,
        );
        await tester.pumpWidget(
          MaterialApp(
            key: const ValueKey<String>('cv_test'),
            home: QuickInputScreen(
              books: cvBooks,
              activeTranslation: BibleTranslation.nwtCv,
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('code_key_Е')));
        await tester.pump();
        final cvScheme = find.byKey(const Key('book_continuation_scheme_card'));
        expect(cvScheme, findsOneWidget);
        for (final name in const <String>[
          'Ертӳҫӗсен кӗнеки',
          'Ездра',
          'Есфирь',
          'Екклесиаст',
          'Еврейсем патне',
        ]) {
          expect(
            find.descendant(of: cvScheme, matching: find.text(name)),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Chuvash keypad fits bottom letters completely on a compact 360x640 smartphone screen',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final cvBooks = localizeBooksForTranslation(
          allBooks,
          BibleTranslation.nwtCv,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: QuickInputScreen(
              books: cvBooks,
              activeTranslation: BibleTranslation.nwtCv,
              onToggleTranslation: () {},
              recentPassages: const <RecentPassage>[
                RecentPassage(
                  bookId: 19,
                  chapter: 83,
                  verse: 18,
                  openedAt: 100,
                ),
              ],
            ),
          ),
        );

        expectAllButtonsAtLeast48dp(tester);

        for (final bottomKey in const <Key>[
          Key('code_backspace_key'),
          Key('code_key_Ӳ'),
        ]) {
          final finder = find.byKey(bottomKey);
          expect(finder, findsOneWidget);
          final rect = tester.getRect(finder);
          expect(
            rect.bottom,
            lessThanOrEqualTo(640.0),
            reason:
                '$bottomKey bottom ${rect.bottom} clipped past 640dp viewport',
          );
        }

        // Bottom-most letter 'Ӳ' is directly tappable without scrolling.
        await tester.tap(find.byKey(const Key('code_key_Ӳ')));
        await tester.pump();
        expect(find.text('Ӳлӗмхине'), findsOneWidget);
      },
    );
  });
}
