import 'dart:math';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/main.dart';
import 'package:bib_go/ui/memorization/memorization_game_screen.dart';
import 'package:bib_go/ui/memorization/memorization_hub_screen.dart';
import 'package:bib_go/ui/memorization/memorization_truths_screen.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/typography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

    // Seed 4 synthetic catalog verses under topic "future" (+ dummy non-catalog verse).
    await db.transaction((txn) async {
      for (final verse in const <Verse>[
        Verse(
          bookId: 19,
          chapter: 104,
          verse: 5,
          text: 'Синтетический маркер ПС_104_5 о прочном основании.',
        ),
        Verse(
          bookId: 21,
          chapter: 1,
          verse: 4,
          text: 'Синтетический маркер ЭК_1_4 о смене поколений.',
        ),
        Verse(
          bookId: 23,
          chapter: 35,
          verse: 1,
          text: 'Синтетический маркер ИС_35_1 о цветущей пустыне.',
        ),
        Verse(
          bookId: 23,
          chapter: 35,
          verse: 2,
          text: 'Синтетический маркер ИС_35_2 о восстановлении природы.',
        ),
        Verse(
          bookId: 66,
          chapter: 11,
          verse: 18,
          text: 'Синтетический маркер ОТК_11_18 о защите земли.',
        ),
      ]) {
        await txn.insert(BibleDatabase.versesTable, verse.toMap());
      }
    });
  });

  tearDown(() async {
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

  String expectedReferenceForDisplayedCard(WidgetTester tester) {
    const markerToRef = <String, String>{
      'ПС_104_5': 'Пс 104:5',
      'ЭК_1_4': 'Эккл 1:4',
      'ИС_35_1': 'Ис 35:1-2',
      'ОТК_11_18': 'Отк 11:18',
    };
    for (final entry in markerToRef.entries) {
      if (find
          .textContaining(entry.key, findRichText: true)
          .evaluate()
          .isNotEmpty) {
        return entry.value;
      }
    }
    fail('Could not determine displayed synthetic card reference');
  }

  testWidgets(
    'MemorizationHubScreen runs multiple-choice round with hints, summary, and SQLite persistence',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        MaterialApp(
          home: MemorizationHubScreen(
            repository: repository,
            books: allBooks,
            random: Random(1),
            nowProvider: () => 1000000,
          ),
        ),
      );
      await pumpUntilFound(
        tester,
        find.byKey(const Key('memory_overall_mastered_text')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Тренажёр стихов'), findsOneWidget);
      expect(find.text('Изучено 0 из 4'), findsOneWidget);

      await tester.tap(find.byKey(const Key('memory_topic_future')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('memory_start_round_button')));
      await tester.pumpAndSettle();

      expect(find.byType(MemorizationGameScreen), findsOneWidget);
      expect(find.text('Вопрос 1 / 4'), findsOneWidget);

      // Reveal both hints on first question
      expect(find.byKey(const Key('memory_hint_truth')), findsNothing);
      await tester.tap(find.byKey(const Key('memory_hint_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('memory_hint_truth')), findsOneWidget);

      await tester.tap(find.byKey(const Key('memory_hint_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('memory_hint_book')), findsOneWidget);

      // Complete all 4 cards by matching the displayed synthetic verse text
      for (var q = 0; q < 4; q++) {
        final expectedRef = expectedReferenceForDisplayedCard(tester);
        await tester.tap(find.widgetWithText(FilledButton, expectedRef));
        await flushFfiAndSettle(tester);

        expect(find.byKey(const Key('memory_answer_feedback')), findsOneWidget);
        expect(find.text('Верно! $expectedRef'), findsOneWidget);
        expect(
          find.byKey(const Key('memory_open_in_reader_button')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('memory_next_button')));
        await tester.pumpAndSettle();
      }

      // Summary screen shown after 4th card
      expect(find.byKey(const Key('memory_summary_accuracy')), findsOneWidget);
      expect(find.text('Результат: 4 из 4 (100%)'), findsOneWidget);
      expect(find.text('Лучшая серия: 4'), findsOneWidget);

      final savedProgress = await tester.runAsync(
        () => repository.loadMemoryProgress(),
      );
      expect(savedProgress, hasLength(4));
      for (final item in savedProgress!.values) {
        expect(item.correctCount, 1);
      }

      await tester.tap(find.byKey(const Key('memory_finish_button')));
      await tester.pumpAndSettle();
      expect(find.byType(MemorizationHubScreen), findsOneWidget);
    },
  );

  testWidgets(
    'MemorizationGameScreen keypad mode validates book, chapter, and exact verse',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      // Remove the extra 3 catalog verses so this test deterministically drills Пс 104:5
      await tester.runAsync(() async {
        await db.delete(
          BibleDatabase.versesTable,
          where: 'book_id != ?',
          whereArgs: const <Object>[19],
        );
      });

      await tester.pumpWidget(
        MaterialApp(
          home: MemorizationHubScreen(
            repository: repository,
            books: allBooks,
            nowProvider: () => 2000000,
          ),
        ),
      );
      await pumpUntilFound(
        tester,
        find.byKey(const Key('memory_overall_mastered_text')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('memory_mode_keypad')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('memory_start_round_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('memory_keypad_preview')), findsOneWidget);

      // 1) Wrong book: Бытие 1 -> Б (unique 1-letter code resolves Бытие), 1, Проверить
      await tester.tap(find.byKey(const Key('code_key_Б')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_open_key')));
      await flushFfiAndSettle(tester);

      expect(find.byKey(const Key('memory_keypad_feedback')), findsOneWidget);
      expect(find.textContaining('Неверная книга'), findsOneWidget);

      // 2) Right book, wrong chapter: Псалмы 1 -> П, С, 1, Проверить
      await tester.tap(find.byKey(const Key('code_key_П')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('code_key_С')));
      await tester.pump();
      // Single-verse card must not show the '-' dash key on NumericKeypad.
      expect(find.byKey(const Key('num_dash_key')), findsNothing);
      await tester.tap(find.byKey(const Key('num_key_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_open_key')));
      await flushFfiAndSettle(tester);

      expect(find.textContaining('Книга верна (Пс)'), findsOneWidget);

      // 3) Correct chapter & verse: 0, 4, :, 5 -> Проверить (completes Пс 104:5)
      await tester.tap(find.byKey(const Key('num_key_0')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_4')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_colon_key')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_5')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_open_key')));
      await flushFfiAndSettle(tester);

      expect(find.text('Верно! Пс 104:5'), findsOneWidget);
      final persisted = await tester.runAsync(
        () => repository.loadMemoryProgress(),
      );
      expect(persisted!['19_104_5']?.correctCount, 1);
      // Assisted due to prior wrong attempts -> box capped at 1
      expect(persisted['19_104_5']?.box, 1);
    },
  );

  testWidgets(
    'MemorizationTruthsScreen opens imported verse directly in ReaderScreen',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        MaterialApp(
          home: MemorizationHubScreen(repository: repository, books: allBooks),
        ),
      );
      await pumpUntilFound(
        tester,
        find.byKey(const Key('memory_overall_mastered_text')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('memory_truths_guide_button')));
      await tester.pumpAndSettle();

      expect(find.byType(MemorizationTruthsScreen), findsOneWidget);
      expect(find.text('34 библейские истины'), findsOneWidget);

      final chipFinder = find.byKey(const Key('truth_card_chip_19_104_5'));
      await tester.scrollUntilVisible(chipFinder, 250);
      await tester.tap(chipFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await flushFfiAndSettle(tester);

      expect(find.byType(ReaderScreen), findsOneWidget);
      expect(find.text('Псалмы 104'), findsOneWidget);
      expect(
        find.textContaining('Синтетический маркер ПС_104_5'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'BibleQuickApp opens MemorizationHubScreen cleanly from overflow menu',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(BibleQuickApp(existingDatabase: db));

      await pumpUntilFound(tester, find.byType(QuickInputScreen));

      await tester.tap(find.byKey(const Key('app_more_menu')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('menu_item_memorization')), findsOneWidget);
      await tester.tap(find.byKey(const Key('menu_item_memorization')));
      await pumpUntilFound(
        tester,
        find.byKey(const Key('memory_overall_mastered_text')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(MemorizationHubScreen), findsOneWidget);
      expect(find.text('Изучено 0 из 4'), findsOneWidget);

      await unmountApp(tester);
    },
  );

  testWidgets(
    'MemorizationGameScreen hides verse numbers when displaying 2 or more verses',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      // Replace verses table with only the 3-verse card Мф 24:3, 7-8 using
      // digit-free text so any leaked verse number would show up immediately.
      await tester.runAsync(() async {
        await db.delete(BibleDatabase.versesTable);
        await db.transaction((txn) async {
          for (final verse in const <Verse>[
            Verse(
              bookId: 40,
              chapter: 24,
              verse: 3,
              text: 'Первая часть текста.',
            ),
            Verse(
              bookId: 40,
              chapter: 24,
              verse: 7,
              text: 'Вторая часть текста.',
            ),
            Verse(
              bookId: 40,
              chapter: 24,
              verse: 8,
              text: 'Третья часть текста.',
            ),
          ]) {
            await txn.insert(BibleDatabase.versesTable, verse.toMap());
          }
        });
      });

      await tester.pumpWidget(
        MaterialApp(
          home: MemorizationHubScreen(
            repository: repository,
            books: allBooks,
            nowProvider: () => 3000000,
          ),
        ),
      );
      await pumpUntilFound(
        tester,
        find.byKey(const Key('memory_overall_mastered_text')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('memory_start_round_button')));
      await tester.pumpAndSettle();

      final verseCard = find.byKey(const Key('memory_verse_card'));
      final verseTextFinder = find.byKey(const Key('memory_verse_text'));
      expect(verseCard, findsOneWidget);
      expect(verseTextFinder, findsOneWidget);

      final displayedText = tester.widget<Text>(verseTextFinder).data!;
      expect(
        displayedText,
        'Первая часть текста. Вторая часть текста. Третья часть текста.',
      );
      expect(RegExp(r'\d').hasMatch(displayedText), isFalse);
      expect(
        tester.widget<Text>(verseTextFinder).style?.fontFamily,
        AppTypography.serifFamily,
      );

      for (final numStr in const <String>['3', '7', '8']) {
        expect(
          find.descendant(of: verseCard, matching: find.text(numStr)),
          findsNothing,
          reason:
              'Verse number $numStr should be hidden inside memory_verse_card',
        );
      }
    },
  );

  testWidgets(
    'MemorizationGameScreen keypad shows dash key for multi-verse card and accepts range',
    (WidgetTester tester) async {
      setPhoneViewport(tester);

      await tester.runAsync(() async {
        await db.transaction((txn) async {
          await txn.delete(BibleDatabase.versesTable);
          for (final verse in const <Verse>[
            Verse(
              bookId: 40,
              chapter: 24,
              verse: 3,
              text: 'Первая часть текста.',
            ),
            Verse(
              bookId: 40,
              chapter: 24,
              verse: 7,
              text: 'Вторая часть текста.',
            ),
            Verse(
              bookId: 40,
              chapter: 24,
              verse: 8,
              text: 'Третья часть текста.',
            ),
          ]) {
            await txn.insert(BibleDatabase.versesTable, verse.toMap());
          }
        });
      });

      await tester.pumpWidget(
        MaterialApp(
          home: MemorizationHubScreen(
            repository: repository,
            books: allBooks,
            nowProvider: () => 4000000,
          ),
        ),
      );
      await pumpUntilFound(
        tester,
        find.byKey(const Key('memory_overall_mastered_text')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('memory_mode_keypad')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('memory_start_round_button')));
      await tester.pumpAndSettle();

      // Enter Матфея 24:3-8 -> М, Ф switches to numeric keypad
      await tester.tap(find.byKey(const Key('code_key_М')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('code_key_Ф')));
      await tester.pump();

      final dashFinder = find.byKey(const Key('num_dash_key'));
      expect(dashFinder, findsOneWidget);
      final dashSize = tester.getSize(dashFinder);
      expect(dashSize.width, greaterThanOrEqualTo(48));
      expect(dashSize.height, greaterThanOrEqualTo(48));

      await tester.tap(find.byKey(const Key('num_key_2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_4')));
      await tester.pump();

      // Dash is disabled before any verse digit is entered.
      await tester.tap(dashFinder);
      await tester.pump();
      expect(find.textContaining('Матфея 24:-'), findsNothing);

      await tester.tap(find.byKey(const Key('num_key_3')));
      await tester.pump();
      await tester.tap(dashFinder);
      await tester.pump();
      await tester.tap(find.byKey(const Key('num_key_8')));
      await tester.pump();
      expect(find.text('Матфея 24:3-8'), findsOneWidget);

      await tester.tap(find.byKey(const Key('num_open_key')));
      await flushFfiAndSettle(tester);

      expect(find.textContaining('Верно!'), findsOneWidget);
    },
  );
}
