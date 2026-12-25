import 'dart:math';

import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/memorization/memorization_engine.dart';
import 'package:bib_go/domain/memorization/memory_models.dart';
import 'package:bib_go/domain/memorization/memory_progress.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const psalms = Book(
    id: 19,
    code: 'ПС',
    name: 'Псалмы',
    chapters: 150,
    abbr: 'Пс',
  );
  const matthew = Book(
    id: 40,
    code: 'МФ',
    name: 'Матфея',
    chapters: 28,
    abbr: 'Мф',
  );

  const multiVerseCard = MemoryCard(
    id: '40_24_3-7-8',
    bookId: 40,
    chapter: 24,
    verses: <int>[3, 7, 8],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[1],
    truthSummaries: <String>['Истина 1'],
  );

  const secondMatthewCard = MemoryCard(
    id: '40_5_5',
    bookId: 40,
    chapter: 5,
    verses: <int>[5],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[5],
    truthSummaries: <String>['Истина 5'],
  );

  const psalmCard = MemoryCard(
    id: '19_104_5',
    bookId: 19,
    chapter: 104,
    verses: <int>[5],
    topicIds: <MemoryTopicId>[MemoryTopicId.future],
    truthNumbers: <int>[2],
    truthSummaries: <String>['Истина 2'],
  );

  const corCard = MemoryCard(
    id: '46_11_3',
    bookId: 46,
    chapter: 11,
    verses: <int>[3],
    topicIds: <MemoryTopicId>[MemoryTopicId.jesus],
    truthNumbers: <int>[20],
    truthSummaries: <String>['Истина 20'],
  );

  const godCard = MemoryCard(
    id: '19_83_18',
    bookId: 19,
    chapter: 83,
    verses: <int>[18],
    topicIds: <MemoryTopicId>[MemoryTopicId.god],
    truthNumbers: <int>[10],
    truthSummaries: <String>['Истина 10'],
  );

  group('MemoryProgress & Leitner transitions', () {
    test('round-trips SQLite map and evaluates helper getters', () {
      const initial = MemoryProgress(
        cardId: '40_24_3-7-8',
        box: 3,
        correctCount: 4,
        wrongCount: 1,
        streak: 2,
        lastReviewedAt: 1000,
        nextReviewAt: 5000,
      );

      final restored = MemoryProgress.fromMap(initial.toMap());
      expect(restored, equals(initial));
      expect(restored.isMastered, isTrue);
      expect(restored.hasUnresolvedMistake, isFalse);
      expect(restored.isDueAt(4999), isFalse);
      expect(restored.isDueAt(5000), isTrue);

      const mistake = MemoryProgress(
        cardId: '40_5_5',
        box: 0,
        wrongCount: 1,
        lastReviewedAt: 1000,
        nextReviewAt: 1000,
      );
      expect(mistake.hasUnresolvedMistake, isTrue);
      expect(mistake.isMastered, isFalse);
    });

    test(
      'computeNextMemoryProgress promotes, caps assisted, and resets on wrong',
      () {
        const baseNow = 1000000;

        // Clean progression 0 -> 1 -> 2 -> 3 -> 4 -> 5 -> 5
        var progress = computeNextMemoryProgress(
          null,
          cardId: '40_5_5',
          isCorrect: true,
          usedHint: false,
          nowMs: baseNow,
        );
        expect(progress.box, 1);
        expect(progress.correctCount, 1);
        expect(progress.streak, 1);
        expect(progress.nextReviewAt, baseNow + 4 * 60 * 60 * 1000);

        for (var expectedBox = 2; expectedBox <= 5; expectedBox++) {
          progress = computeNextMemoryProgress(
            progress,
            cardId: '40_5_5',
            isCorrect: true,
            usedHint: false,
            nowMs: baseNow,
          );
          expect(progress.box, expectedBox);
        }

        // Capped at box 5
        progress = computeNextMemoryProgress(
          progress,
          cardId: '40_5_5',
          isCorrect: true,
          usedHint: false,
          nowMs: baseNow,
        );
        expect(progress.box, 5);
        expect(progress.streak, 6);

        // Assisted answer does not promote past current box (and raises 0 -> 1)
        final assistedFromTwo = computeNextMemoryProgress(
          const MemoryProgress(
            cardId: '40_5_5',
            box: 2,
            correctCount: 2,
            streak: 2,
          ),
          cardId: '40_5_5',
          isCorrect: true,
          usedHint: true,
          nowMs: baseNow,
        );
        expect(assistedFromTwo.box, 2);
        expect(assistedFromTwo.correctCount, 3);
        expect(assistedFromTwo.streak, 3);

        final assistedFromZero = computeNextMemoryProgress(
          null,
          cardId: '40_5_5',
          isCorrect: true,
          usedHint: true,
          nowMs: baseNow,
        );
        expect(assistedFromZero.box, 1);

        // Wrong answer resets box & streak and increments wrongCount
        final failed = computeNextMemoryProgress(
          progress,
          cardId: '40_5_5',
          isCorrect: false,
          usedHint: false,
          nowMs: baseNow,
        );
        expect(failed.box, 0);
        expect(failed.streak, 0);
        expect(failed.wrongCount, 1);
        expect(failed.nextReviewAt, baseNow);
      },
    );
  });

  group('evaluateKeypadAnswer', () {
    test('accepts any verse inside target card and grades partial matches', () {
      expect(
        evaluateKeypadAnswer(
          multiVerseCard,
          const ScriptureReference(book: matthew, chapter: 24, verse: 3),
        ),
        KeypadMatchQuality.exact,
      );
      expect(
        evaluateKeypadAnswer(
          multiVerseCard,
          const ScriptureReference(book: matthew, chapter: 24, verse: 7),
        ),
        KeypadMatchQuality.exact,
      );
      expect(
        evaluateKeypadAnswer(
          multiVerseCard,
          const ScriptureReference(book: matthew, chapter: 24, verse: 8),
        ),
        KeypadMatchQuality.exact,
      );
      expect(
        evaluateKeypadAnswer(
          multiVerseCard,
          const ScriptureReference(book: matthew, chapter: 24, verse: 10),
        ),
        KeypadMatchQuality.rightBookAndChapter,
      );
      expect(
        evaluateKeypadAnswer(
          multiVerseCard,
          const ScriptureReference(book: matthew, chapter: 24),
        ),
        KeypadMatchQuality.rightBookAndChapter,
      );
      expect(
        evaluateKeypadAnswer(
          multiVerseCard,
          const ScriptureReference(book: matthew, chapter: 5, verse: 3),
        ),
        KeypadMatchQuality.rightBookOnly,
      );
      expect(
        evaluateKeypadAnswer(
          multiVerseCard,
          const ScriptureReference(book: psalms, chapter: 24, verse: 3),
        ),
        KeypadMatchQuality.wrong,
      );
    });
  });

  group('selectRoundCards, generateChoiceOptions, and computeMemoryStats', () {
    test('selectRoundCards orders mistakes -> due -> unseen -> future', () {
      const now = 10000;
      final cards = <MemoryCard>[
        corCard, // future (latest)
        psalmCard, // future (earlier)
        godCard, // unseen
        secondMatthewCard, // due
        multiVerseCard, // mistake
      ];
      final progress = <String, MemoryProgress>{
        multiVerseCard.id: const MemoryProgress(
          cardId: '40_24_3-7-8',
          box: 0,
          wrongCount: 1,
          lastReviewedAt: 5000,
          nextReviewAt: 5000,
        ),
        secondMatthewCard.id: const MemoryProgress(
          cardId: '40_5_5',
          box: 1,
          correctCount: 1,
          lastReviewedAt: 1000,
          nextReviewAt: 9000,
        ),
        psalmCard.id: const MemoryProgress(
          cardId: '19_104_5',
          box: 2,
          correctCount: 2,
          lastReviewedAt: 9000,
          nextReviewAt: 12000,
        ),
        corCard.id: const MemoryProgress(
          cardId: '46_11_3',
          box: 3,
          correctCount: 3,
          lastReviewedAt: 9000,
          nextReviewAt: 20000,
        ),
      };

      final round = selectRoundCards(
        availableCards: cards,
        progressByCardId: progress,
        nowMs: now,
        maxCount: 5,
        random: Random(42),
      );
      expect(round.map((c) => c.id).toList(), <String>[
        multiVerseCard.id,
        secondMatthewCard.id,
        godCard.id,
        psalmCard.id,
        corCard.id,
      ]);

      final onlyMistakes = selectRoundCards(
        availableCards: cards,
        progressByCardId: progress,
        nowMs: now,
        onlyMistakes: true,
        random: Random(42),
      );
      expect(onlyMistakes.map((c) => c.id).toList(), <String>[
        multiVerseCard.id,
      ]);
    });

    test(
      'generateChoiceOptions always includes target and handles small pools',
      () {
        final pool = <MemoryCard>[
          multiVerseCard,
          secondMatthewCard,
          psalmCard,
          corCard,
          godCard,
        ];
        final options = generateChoiceOptions(
          target: multiVerseCard,
          pool: pool,
          optionCount: 4,
          random: Random(7),
        );

        expect(options, hasLength(4));
        expect(options, contains(multiVerseCard));
        expect(options.map((c) => c.id).toSet(), hasLength(4));

        // Tiny pool returns available unique options including target
        final tinyOptions = generateChoiceOptions(
          target: multiVerseCard,
          pool: const <MemoryCard>[multiVerseCard, psalmCard],
          optionCount: 4,
          random: Random(7),
        );
        expect(tinyOptions, hasLength(2));
        expect(tinyOptions, contains(multiVerseCard));
      },
    );

    test('computeMemoryStats counts studied, mastered, due, and mistakes', () {
      const now = 10000;
      final cards = <MemoryCard>[
        multiVerseCard, // mistake + studied
        secondMatthewCard, // due + studied
        corCard, // mastered + not due + studied
        godCard, // unseen
      ];
      final progress = <String, MemoryProgress>{
        multiVerseCard.id: const MemoryProgress(
          cardId: '40_24_3-7-8',
          box: 0,
          wrongCount: 2,
          lastReviewedAt: 5000,
          nextReviewAt: 5000,
        ),
        secondMatthewCard.id: const MemoryProgress(
          cardId: '40_5_5',
          box: 1,
          correctCount: 1,
          lastReviewedAt: 2000,
          nextReviewAt: 9500,
        ),
        corCard.id: const MemoryProgress(
          cardId: '46_11_3',
          box: 4,
          correctCount: 4,
          lastReviewedAt: 9000,
          nextReviewAt: 50000,
        ),
      };

      final stats = computeMemoryStats(cards, progress, now);
      expect(stats.total, 4);
      expect(stats.studied, 3);
      expect(stats.mastered, 1);
      expect(stats.due, 2);
      expect(stats.mistakes, 1);
    });

    test(
      'formatMemoryPromptText joins verses cleanly without verse numbers',
      () {
        expect(formatMemoryPromptText(const <Verse>[]), '');

        expect(
          formatMemoryPromptText(const <Verse>[
            Verse(
              bookId: 19,
              chapter: 104,
              verse: 5,
              text: '  Первый текст.  ',
            ),
          ]),
          'Первый текст.',
        );

        expect(
          formatMemoryPromptText(const <Verse>[
            Verse(
              bookId: 23,
              chapter: 35,
              verse: 1,
              text: 'Возрадуется пустыня.',
            ),
            Verse(
              bookId: 23,
              chapter: 35,
              verse: 2,
              text: 'Она пышно расцветёт.',
            ),
          ]),
          'Возрадуется пустыня. Она пышно расцветёт.',
        );

        final multiPrompt = formatMemoryPromptText(const <Verse>[
          Verse(
            bookId: 40,
            chapter: 24,
            verse: 3,
            text: 'Какой будет признак.',
          ),
          Verse(
            bookId: 40,
            chapter: 24,
            verse: 7,
            text: 'Народ поднимется на народ.',
          ),
          Verse(
            bookId: 40,
            chapter: 24,
            verse: 8,
            text: 'Всё это начало бедствий.',
          ),
        ]);
        expect(
          multiPrompt,
          'Какой будет признак. Народ поднимется на народ. Всё это начало бедствий.',
        );
        expect(RegExp(r'\d').hasMatch(multiPrompt), isFalse);
      },
    );
  });
}
