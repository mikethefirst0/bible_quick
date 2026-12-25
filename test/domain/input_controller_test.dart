import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<Book> allBooks;

  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  group('InputController', () {
    test(
      'letter-by-letter selection narrows matches and fixes unique book',
      () {
        final controller = InputController(allBooks);

        expect(controller.state.phase, InputPhase.selectingBook);
        expect(controller.state.matchingBooks, hasLength(66));
        expect(controller.state.allowedDigits, <int>{1, 2, 3});

        // Ambiguous 'П' -> ПС, ПР, ПП, ПЛ
        var state = controller.inputCodeChar('п');
        expect(state.phase, InputPhase.selectingBook);
        expect(state.bookCodePrefix, 'П');
        expect(state.matchingBooks.map((b) => b.code).toList(), <String>[
          'ПС',
          'ПР',
          'ПП',
          'ПЛ',
        ]);
        expect(state.allowedCodeKeys, <String>{'С', 'Р', 'П', 'Л'});
        expect(state.error, isNull);

        // Invalid continuation 'Б' sets error without corrupting prefix
        state = controller.inputCodeChar('Б');
        expect(state.phase, InputPhase.selectingBook);
        expect(state.bookCodePrefix, 'П');
        expect(state.error, InputError.invalidCodeCharacter);

        // Valid second letter 'С' fixes Псалмы and clears error
        state = controller.inputCodeChar('С');
        expect(state.phase, InputPhase.enteringChapter);
        expect(state.selectedBook?.code, 'ПС');
        expect(state.selectedBook?.chapters, 150);
        expect(state.formattedDisplay, 'Псалмы');
        expect(state.error, isNull);

        // Unique 1-letter code 'Б' resolves immediately to Бытие
        final genController = InputController(allBooks);
        final genState = genController.inputCodeChar('Б');
        expect(genState.phase, InputPhase.enteringChapter);
        expect(genState.selectedBook?.id, 1);
        expect(genState.selectedBook?.name, 'Бытие');
      },
    );

    test('ambiguous exact prefix requires explicit confirmBook', () {
      const syntheticBooks = <Book>[
        Book(id: 1, code: 'ПС', name: 'Книга 1', chapters: 10, abbr: 'Пс'),
        Book(id: 2, code: 'ПСМ', name: 'Книга 2', chapters: 5, abbr: 'Псм'),
      ];
      final controller = InputController(syntheticBooks);

      controller.inputCodeChar('П');
      final state = controller.inputCodeChar('С');
      expect(state.phase, InputPhase.selectingBook);
      expect(state.exactBookMatch?.code, 'ПС');
      expect(state.canConfirmBook, isTrue);

      final confirmed = controller.confirmBook();
      expect(confirmed.phase, InputPhase.enteringChapter);
      expect(confirmed.selectedBook?.code, 'ПС');
    });

    test('digit prefix selects numbered books and completes chapter:verse', () {
      final controller = InputController(allBooks);

      // Leading '1' -> 8 numbered books
      var state = controller.inputDigit(1);
      expect(state.phase, InputPhase.selectingBook);
      expect(state.bookCodePrefix, '1');
      expect(state.matchingBooks, hasLength(8));

      // 'С' -> 1 Самуила (1СМ)
      state = controller.inputCodeChar('С');
      expect(state.phase, InputPhase.enteringChapter);
      expect(state.selectedBook?.id, 9);
      expect(state.selectedBook?.name, '1 Самуила');

      // Leading '3' -> immediately 3 Иоанна
      final threeController = InputController(allBooks);
      state = threeController.inputDigit(3);
      expect(state.phase, InputPhase.enteringChapter);
      expect(state.selectedBook?.id, 64);

      // Full flow: Исаия 53:17 ("И" "С" -> "5" "3" ":" "1" "7")
      final isaiah = InputController(allBooks);
      isaiah.inputCodeChar('И');
      isaiah.inputCodeChar('С');
      expect(isaiah.state.selectedBook?.name, 'Исаия');
      isaiah.inputDigit(5);
      isaiah.inputDigit(3);
      // Isaiah has 66 chapters: "53" cannot grow, so ':' is inserted automatically.
      expect(isaiah.state.formattedDisplay, 'Исаия 53:');
      isaiah.inputColon();
      expect(isaiah.state.phase, InputPhase.enteringVerse);
      expect(isaiah.state.canSubmit, isFalse);
      isaiah.inputDigit(1);
      isaiah.inputDigit(7);
      expect(isaiah.state.formattedDisplay, 'Исаия 53:17');
      expect(isaiah.state.canSubmit, isTrue);

      final ref = isaiah.submit();
      expect(ref?.book.id, 23);
      expect(ref?.chapter, 53);
      expect(ref?.verse, 17);

      // Chapter-only submit: Псалмы 23
      final psalms = InputController(allBooks);
      psalms.inputCodeChar('П');
      psalms.inputCodeChar('С');
      psalms.inputDigit(2);
      psalms.inputDigit(3);
      final chapterOnly = psalms.submit();
      expect(chapterOnly?.book.id, 19);
      expect(chapterOnly?.chapter, 23);
      expect(chapterOnly?.verse, isNull);
    });

    test('blocks invalid chapters, zero prefixes, and incomplete submits', () {
      final controller = InputController(allBooks);

      // Cannot submit while still selecting book
      expect(controller.submit(), isNull);
      expect(controller.state.error, InputError.chapterRequired);

      // Select Бытие (50 chapters)
      controller.inputCodeChar('Б');
      expect(controller.state.error, isNull);

      // Colon before entering chapter is blocked
      controller.inputColon();
      expect(controller.state.phase, InputPhase.enteringChapter);
      expect(controller.state.error, InputError.chapterRequired);

      // Leading zero in chapter is blocked
      controller.inputDigit(0);
      expect(controller.state.chapterInput, isEmpty);
      expect(controller.state.error, InputError.chapterOutOfRange);

      // '5' -> only '0' allowed next (max 50)
      controller.inputDigit(5);
      expect(controller.state.error, isNull);
      expect(controller.state.allowedDigits, <int>{0});

      // '1' -> 51 > 50 is blocked
      controller.inputDigit(1);
      expect(controller.state.chapterInput, '5');
      expect(controller.state.error, InputError.chapterOutOfRange);

      // '0' -> 50 succeeds and clears error
      controller.inputDigit(0);
      expect(controller.state.chapterInput, '50');
      expect(controller.state.error, isNull);

      // Руфь (4 chapters): digits >= 5 are blocked
      final ruth = InputController(allBooks);
      ruth.inputCodeChar('Р');
      ruth.inputCodeChar('Ф');
      expect(ruth.state.allowedDigits, <int>{1, 2, 3, 4});
      ruth.inputDigit(5);
      expect(ruth.state.chapterInput, isEmpty);
      expect(ruth.state.error, InputError.chapterOutOfRange);

      // Verse leading zero or empty submit blocked
      ruth.inputDigit(1);
      ruth.inputColon();
      ruth.inputDigit(0);
      expect(ruth.state.error, InputError.invalidVerseNumber);
      expect(ruth.submit(), isNull);
      expect(ruth.state.error, InputError.invalidVerseNumber);
    });

    test(
      'backspace unwinds cleanly across verse, chapter, and book prefix',
      () {
        final controller = InputController(allBooks);
        controller.inputCodeChar('И');
        controller.inputCodeChar('С');
        controller.inputDigit(5);
        controller.inputDigit(3);
        controller.inputColon();
        controller.inputDigit(1);
        controller.inputDigit(7);

        // 53:17 -> 53:1 -> 53: -> 53 -> 5 -> "" -> selectingBook('И') -> ""
        expect(controller.backspace().formattedDisplay, 'Исаия 53:1');
        expect(controller.backspace().formattedDisplay, 'Исаия 53:');
        expect(controller.backspace().phase, InputPhase.enteringChapter);
        expect(controller.state.formattedDisplay, 'Исаия 53');
        expect(controller.backspace().formattedDisplay, 'Исаия 5');
        expect(controller.backspace().formattedDisplay, 'Исаия');
        expect(controller.backspace().phase, InputPhase.selectingBook);
        expect(controller.state.bookCodePrefix, 'И');
        expect(controller.state.matchingBooks, hasLength(10));
        expect(controller.backspace().bookCodePrefix, isEmpty);
        expect(controller.state.matchingBooks, hasLength(66));

        // Backspace at empty prefix stays safe
        expect(controller.backspace().bookCodePrefix, isEmpty);

        // 1-letter unique book unwinds to empty prefix
        final gen = InputController(allBooks);
        gen.inputCodeChar('Б');
        expect(gen.backspace().phase, InputPhase.selectingBook);
        expect(gen.state.bookCodePrefix, isEmpty);

        // Numbered book '1', 'С' unwinds to '1'
        final sam = InputController(allBooks);
        sam.inputDigit(1);
        sam.inputCodeChar('С');
        expect(sam.backspace().phase, InputPhase.selectingBook);
        expect(sam.state.bookCodePrefix, '1');

        // clear() resets directly from enteringVerse
        controller.inputCodeChar('П');
        controller.inputCodeChar('С');
        controller.inputDigit(1);
        controller.inputColon();
        controller.inputDigit(1);
        expect(controller.clear().phase, InputPhase.selectingBook);
        expect(controller.state.bookCodePrefix, isEmpty);
        expect(controller.state.matchingBooks, hasLength(66));
      },
    );

    test('isVerseInputExtendable flags verses that may still grow', () {
      const counts = <({int bookId, int chapter}), int>{
        (bookId: 44, chapter: 12): 25, // Деяния 12 has 25 verses
        (bookId: 49, chapter: 5): 9,
      };
      final acts = InputController(allBooks, maxVersesByChapter: counts);
      acts.inputCodeChar('Д');
      acts.inputCodeChar('Е');
      acts.inputDigit(1);
      acts.inputDigit(2);
      acts.inputColon();
      acts.inputDigit(1);
      expect(acts.state.isVerseInputExtendable, isTrue); // 12:1 → 12:1x
      acts.inputDigit(5);
      expect(acts.state.isVerseInputExtendable, isFalse); // 12:15 is final
      acts.backspace();
      acts.backspace();
      acts.inputDigit(3);
      expect(acts.state.isVerseInputExtendable, isFalse); // 30+ > 25

      final short = InputController(allBooks, maxVersesByChapter: counts);
      short.inputCodeChar('Э');
      short.inputCodeChar('Ф');
      short.inputDigit(5);
      short.inputColon();
      short.inputDigit(1);
      expect(short.state.isVerseInputExtendable, isFalse); // only 9 verses
    });

    test(
      'blocks verse digits exceeding per-chapter maxVersesByChapter bounds',
      () {
        const counts = <({int bookId, int chapter}), int>{
          (bookId: 49, chapter: 5): 33, // Эфесянам 5 ends at 33
          (bookId: 19, chapter: 117): 2, // Псалом 117 ends at 2
          (bookId: 19, chapter: 119): 176, // Псалом 119 ends at 176
        };

        // Эф 5:35 -> blocks '5', allows '3' -> Эф 5:33
        final eph = InputController(allBooks, maxVersesByChapter: counts);
        eph.inputCodeChar('Э');
        eph.inputCodeChar('Ф');
        eph.inputDigit(5);
        eph.inputColon();
        expect(eph.state.currentChapterMaxVerse, 33);
        expect(eph.state.allowedDigits, <int>{1, 2, 3, 4, 5, 6, 7, 8, 9});

        eph.inputDigit(3);
        expect(eph.state.allowedDigits, <int>{0, 1, 2, 3});
        eph.inputDigit(5); // Blocked!
        expect(eph.state.verseInput, '3');
        expect(eph.state.error, InputError.verseOutOfRange);

        eph.inputDigit(3);
        expect(eph.state.verseInput, '33');
        expect(eph.state.allowedDigits, isEmpty);
        expect(eph.state.canSubmit, isTrue);
        final ephRef = eph.submit();
        expect(ephRef?.book.abbr, 'Эф');
        expect(ephRef?.chapter, 5);
        expect(ephRef?.verse, 33);

        // Short chapter: Пс 117 has only 2 verses -> immediately {1, 2}
        final ps117 = InputController(allBooks, maxVersesByChapter: counts);
        ps117.inputCodeChar('П');
        ps117.inputCodeChar('С');
        ps117.inputDigit(1);
        ps117.inputDigit(1);
        ps117.inputDigit(7);
        ps117.inputColon();
        expect(ps117.state.allowedDigits, <int>{1, 2});

        // 3-digit chapter: Пс 119 ends at 176
        final ps119 = InputController(allBooks, maxVersesByChapter: counts);
        ps119.inputCodeChar('П');
        ps119.inputCodeChar('С');
        ps119.inputDigit(1);
        ps119.inputDigit(1);
        ps119.inputDigit(9);
        ps119.inputColon();
        ps119.inputDigit(1);
        ps119.inputDigit(7);
        expect(ps119.state.allowedDigits, <int>{0, 1, 2, 3, 4, 5, 6});
        ps119.inputDigit(7);
        expect(ps119.state.error, InputError.verseOutOfRange);
        expect(ps119.state.verseInput, '17');

        // Dynamic updateMaxVersesByChapter clears out-of-range verse input cleanly
        final dynamicCtrl = InputController(allBooks);
        dynamicCtrl.inputCodeChar('Э');
        dynamicCtrl.inputCodeChar('Ф');
        dynamicCtrl.inputDigit(5);
        dynamicCtrl.inputColon();
        dynamicCtrl.inputDigit(3);
        dynamicCtrl.inputDigit(5);
        expect(dynamicCtrl.state.verseInput, '35');
        dynamicCtrl.updateMaxVersesByChapter(counts);
        expect(dynamicCtrl.state.currentChapterMaxVerse, 33);
        expect(dynamicCtrl.state.verseInput, isEmpty);
        expect(dynamicCtrl.state.canSubmit, isFalse);
      },
    );

    test('auto-inserts colon once the chapter number cannot be extended', () {
      const counts = <({int bookId, int chapter}), int>{
        (bookId: 40, chapter: 28): 20, // Матфея 28 ends at 20
      };

      // Мф (28 chapters): "2" may still become 20..28, "28" is final.
      final mf = InputController(allBooks, maxVersesByChapter: counts);
      mf.inputCodeChar('М');
      mf.inputCodeChar('Ф');
      var state = mf.inputDigit(2);
      expect(state.phase, InputPhase.enteringChapter);
      expect(state.isAutoColon, isFalse);
      expect(state.formattedDisplay, 'Матфея 2');

      state = mf.inputDigit(8);
      expect(state.phase, InputPhase.enteringVerse);
      expect(state.isAutoColon, isTrue);
      expect(state.formattedDisplay, 'Матфея 28:');
      expect(state.currentChapterMaxVerse, 20);
      expect(state.allowedDigits, <int>{1, 2, 3, 4, 5, 6, 7, 8, 9});

      // Whole chapter can still be opened without typing a verse.
      expect(state.canSubmit, isTrue);
      final chapterRef = mf.submit();
      expect(chapterRef?.book.id, 40);
      expect(chapterRef?.chapter, 28);
      expect(chapterRef?.verse, isNull);

      // Verse entry continues directly: 1, 9 -> Матфея 28:19
      mf.inputDigit(1);
      state = mf.inputDigit(9);
      expect(state.formattedDisplay, 'Матфея 28:19');
      final verseRef = mf.submit();
      expect(verseRef?.chapter, 28);
      expect(verseRef?.verse, 19);

      // Out-of-range verse error keeps the auto-colon flag.
      mf.backspace();
      state = mf.inputDigit(1);
      expect(state.verseInput, '11');
      mf.backspace();
      mf.backspace();
      state = mf.inputDigit(3);
      state = mf.inputDigit(5);
      expect(state.error, InputError.verseOutOfRange);
      expect(state.isAutoColon, isTrue);

      // Backspace: 28:3 -> 28: -> 2 (auto ':' removed with the last digit)
      expect(mf.backspace().formattedDisplay, 'Матфея 28:');
      state = mf.backspace();
      expect(state.phase, InputPhase.enteringChapter);
      expect(state.formattedDisplay, 'Матфея 2');

      // Single digit that cannot grow: Мф 5 -> Матфея 5:, backspace -> Матфея
      final mf5 = InputController(allBooks);
      mf5.inputCodeChar('М');
      mf5.inputCodeChar('Ф');
      expect(mf5.inputDigit(5).formattedDisplay, 'Матфея 5:');
      state = mf5.backspace();
      expect(state.phase, InputPhase.enteringChapter);
      expect(state.chapterInput, isEmpty);

      // Explicit ':' after an automatic one is a harmless confirmation;
      // then backspace keeps the chapter digits.
      final mfColon = InputController(allBooks);
      mfColon.inputCodeChar('М');
      mfColon.inputCodeChar('Ф');
      mfColon.inputDigit(2);
      mfColon.inputDigit(8);
      expect(mfColon.state.canEnterColon, isTrue);
      state = mfColon.inputColon();
      expect(state.formattedDisplay, 'Матфея 28:');
      expect(state.isAutoColon, isFalse);
      expect(state.canEnterColon, isFalse);
      expect(state.canSubmit, isFalse);
      state = mfColon.backspace();
      expect(state.phase, InputPhase.enteringChapter);
      expect(state.formattedDisplay, 'Матфея 28');

      // Пс (150 chapters): 1, 10, 15 are ambiguous; 104 and 16 are final.
      final ps = InputController(allBooks);
      ps.inputCodeChar('П');
      ps.inputCodeChar('С');
      expect(ps.inputDigit(1).phase, InputPhase.enteringChapter);
      expect(ps.inputDigit(0).phase, InputPhase.enteringChapter);
      state = ps.inputDigit(4);
      expect(state.phase, InputPhase.enteringVerse);
      expect(state.formattedDisplay, 'Псалмы 104:');

      final ps15 = InputController(allBooks);
      ps15.inputCodeChar('П');
      ps15.inputCodeChar('С');
      ps15.inputDigit(1);
      expect(
        ps15.inputDigit(5).phase,
        InputPhase.enteringChapter,
      ); // 150 exists
      final ps16 = InputController(allBooks);
      ps16.inputCodeChar('П');
      ps16.inputCodeChar('С');
      ps16.inputDigit(1);
      expect(ps16.inputDigit(6).formattedDisplay, 'Псалмы 16:');

      // Руфь (4 chapters): any first digit is final.
      final ruth = InputController(allBooks);
      ruth.inputCodeChar('Р');
      ruth.inputCodeChar('Ф');
      expect(ruth.inputDigit(1).formattedDisplay, 'Руфь 1:');
    });

    test(
      'selectBook jumps directly into chapter entry and unwinds on backspace',
      () {
        final controller = InputController(allBooks);
        // Put controller into a partial prefix + error state first.
        controller.inputCodeChar('П');
        controller.inputCodeChar('Б');
        expect(controller.state.error, InputError.invalidCodeCharacter);

        final matthew = allBooks.firstWhere((b) => b.code == 'МФ');
        final selected = controller.selectBook(matthew);

        expect(selected.phase, InputPhase.enteringChapter);
        expect(selected.selectedBook, matthew);
        expect(selected.bookCodePrefix, 'МФ');
        expect(selected.chapterInput, isEmpty);
        expect(selected.verseInput, isEmpty);
        expect(selected.error, isNull);
        expect(selected.errorMessage, isNull);

        // Backspace with empty chapter unwinds 'МФ' -> 'М' selectingBook state.
        final unwound = controller.backspace();
        expect(unwound.phase, InputPhase.selectingBook);
        expect(unwound.bookCodePrefix, 'М');
        expect(unwound.matchingBooks.map((b) => b.code).toList(), <String>[
          'МХ',
          'МЛ',
          'МФ',
          'МР',
        ]);
      },
    );

    test(
      'inputDash supports verse ranges, backspace unwinding, and validation',
      () {
        const counts = <({int bookId, int chapter}), int>{
          (bookId: 19, chapter: 104): 35,
        };
        final controller = InputController(
          allBooks,
          maxVersesByChapter: counts,
        );

        // Dash ignored before enteringVerse with a verse digit.
        expect(controller.inputDash().hasVerseDash, isFalse);

        controller.inputCodeChar('П');
        controller.inputCodeChar('С');
        controller.inputDigit(1);
        controller.inputDigit(0);
        controller.inputDigit(4);
        controller.inputColon();
        expect(controller.state.phase, InputPhase.enteringVerse);
        expect(controller.state.canEnterDash, isFalse);
        expect(controller.inputDash().hasVerseDash, isFalse);

        // Enter start verse 4, then '-', then end verse 5.
        controller.inputDigit(4);
        expect(controller.state.canEnterDash, isTrue);

        final afterDash = controller.inputDash();
        expect(afterDash.hasVerseDash, isTrue);
        expect(afterDash.canEnterDash, isFalse);
        expect(afterDash.formattedDisplay, 'Псалмы 104:4-');
        expect(afterDash.canSubmit, isFalse);

        // Submitting trailing dash fails validation.
        final trailingDashResult = controller.submit();
        expect(trailingDashResult, isNull);
        expect(controller.state.error, InputError.invalidVerseNumber);

        // Entering end verse 5 clears error and allows range submit.
        final afterEndDigit = controller.inputDigit(5);
        expect(afterEndDigit.error, isNull);
        expect(afterEndDigit.endVerseNumber, 5);
        expect(afterEndDigit.formattedDisplay, 'Псалмы 104:4-5');
        expect(afterEndDigit.canSubmit, isTrue);

        final submitResult = controller.submit();
        expect(submitResult, isNotNull);
        expect(submitResult!.book.code, 'ПС');
        expect(submitResult.chapter, 104);
        expect(submitResult.verse, 4);
        expect(submitResult.endVerse, 5);

        // Backspace unwinds endVerseInput -> hasVerseDash -> verseInput.
        final unwindEnd = controller.backspace();
        expect(unwindEnd.endVerseInput, isEmpty);
        expect(unwindEnd.hasVerseDash, isTrue);
        expect(unwindEnd.formattedDisplay, 'Псалмы 104:4-');

        final unwindDash = controller.backspace();
        expect(unwindDash.hasVerseDash, isFalse);
        expect(unwindDash.verseInput, '4');
        expect(unwindDash.formattedDisplay, 'Псалмы 104:4');

        // Invalid range: endVerse <= verse (4-4) fails on submit.
        controller.inputDash();
        controller.inputDigit(4);
        final equalRange = controller.submit();
        expect(equalRange, isNull);
        expect(controller.state.error, InputError.invalidVerseNumber);

        // Exceeding chapter maxVerse on endVerse is blocked on digit entry.
        controller.backspace();
        controller.inputDigit(9);
        controller.inputDigit(9);
        expect(controller.state.endVerseInput, '9');
        expect(controller.state.error, InputError.verseOutOfRange);
      },
    );
  });
}
