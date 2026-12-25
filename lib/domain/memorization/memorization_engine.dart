import 'dart:math';

import '../input_controller.dart';
import '../models/verse.dart';
import 'memory_models.dart';
import 'memory_progress.dart';

/// Memorization quiz mode.
enum MemoryGameMode {
  /// Choose the matching scripture reference among up to 4 buttons.
  multipleChoice,

  /// Enter the book, chapter, and verse using the custom app keypad.
  keypadInput,
}

/// Result quality when checking a keypad [ScriptureReference] answer.
enum KeypadMatchQuality {
  /// Matches the target book, chapter, and one of the card's verses.
  exact,

  /// Matches the target book and chapter, but verse is missing or out of range.
  rightBookAndChapter,

  /// Matches only the target book, wrong chapter.
  rightBookOnly,

  /// Wrong book.
  wrong,
}

/// Aggregated mastery statistics for a topic or overall catalog.
class TopicProgressStats {
  /// Creates a [TopicProgressStats].
  const TopicProgressStats({
    required this.total,
    required this.mastered,
    required this.studied,
    required this.due,
    required this.mistakes,
  });

  /// Total number of cards available in scope.
  final int total;

  /// Cards with `box >= 3`.
  final int mastered;

  /// Cards reviewed at least once.
  final int studied;

  /// Previously studied cards currently due for review.
  final int due;

  /// Cards with unresolved mistakes (`wrongCount > 0 && box == 0`).
  final int mistakes;
}

const List<int> _leitnerIntervalsMs = <int>[
  0,
  4 * 60 * 60 * 1000, // 4 hours
  24 * 60 * 60 * 1000, // 1 day
  3 * 24 * 60 * 60 * 1000, // 3 days
  7 * 24 * 60 * 60 * 1000, // 7 days
  30 * 24 * 60 * 60 * 1000, // 30 days
];

/// Evaluates a user's keypad [answer] against [target] without penalizing
/// choosing any verse contained in a multi-verse [MemoryCard].
KeypadMatchQuality evaluateKeypadAnswer(
  MemoryCard target,
  ScriptureReference answer,
) {
  if (answer.book.id != target.bookId) {
    return KeypadMatchQuality.wrong;
  }
  if (answer.chapter != target.chapter) {
    return KeypadMatchQuality.rightBookOnly;
  }
  final verse = answer.verse;
  final endVerse = answer.endVerse;
  if (verse != null &&
      target.verses.contains(verse) &&
      (endVerse == null || target.verses.contains(endVerse))) {
    return KeypadMatchQuality.exact;
  }
  return KeypadMatchQuality.rightBookAndChapter;
}

/// Computes updated Leitner spaced-repetition progress for [cardId].
MemoryProgress computeNextMemoryProgress(
  MemoryProgress? current, {
  required String cardId,
  required bool isCorrect,
  required bool usedHint,
  required int nowMs,
}) {
  final base = current ?? MemoryProgress(cardId: cardId);
  if (!isCorrect) {
    return base.copyWith(
      cardId: cardId,
      box: 0,
      wrongCount: base.wrongCount + 1,
      streak: 0,
      lastReviewedAt: nowMs,
      nextReviewAt: nowMs,
    );
  }

  final nextBox = usedHint ? max(1, base.box) : min(5, base.box + 1);
  final intervalMs = _leitnerIntervalsMs[nextBox];
  return base.copyWith(
    cardId: cardId,
    box: nextBox,
    correctCount: base.correctCount + 1,
    streak: base.streak + 1,
    lastReviewedAt: nowMs,
    nextReviewAt: nowMs + intervalMs,
  );
}

/// Selects up to [maxCount] cards for a practice round prioritized by:
/// 1) unresolved mistakes (`box == 0 && wrongCount > 0`),
/// 2) due cards (`nextReviewAt <= nowMs`),
/// 3) unseen cards (`lastReviewedAt == 0`),
/// 4) future cards ordered earliest `nextReviewAt` first.
///
/// When [onlyMistakes] is `true`, only bucket (1) is returned.
List<MemoryCard> selectRoundCards({
  required List<MemoryCard> availableCards,
  required Map<String, MemoryProgress> progressByCardId,
  required int nowMs,
  int maxCount = 10,
  bool onlyMistakes = false,
  Random? random,
}) {
  if (availableCards.isEmpty || maxCount <= 0) {
    return const <MemoryCard>[];
  }
  final rng = random ?? Random();

  final mistakes = <MemoryCard>[];
  final due = <MemoryCard>[];
  final unseen = <MemoryCard>[];
  final future = <MemoryCard>[];

  for (final card in availableCards) {
    final progress = progressByCardId[card.id];
    if (progress != null && progress.hasUnresolvedMistake) {
      mistakes.add(card);
    } else if (onlyMistakes) {
      continue;
    } else if (progress == null || progress.lastReviewedAt == 0) {
      unseen.add(card);
    } else if (progress.isDueAt(nowMs)) {
      due.add(card);
    } else {
      future.add(card);
    }
  }

  mistakes.shuffle(rng);
  if (onlyMistakes) {
    return mistakes.take(maxCount).toList(growable: false);
  }

  due.shuffle(rng);
  unseen.shuffle(rng);
  future.sort((a, b) {
    final aNext = progressByCardId[a.id]?.nextReviewAt ?? 0;
    final bNext = progressByCardId[b.id]?.nextReviewAt ?? 0;
    return aNext.compareTo(bNext);
  });

  final selected = <MemoryCard>[];
  for (final bucket in <List<MemoryCard>>[mistakes, due, unseen, future]) {
    for (final card in bucket) {
      if (selected.length >= maxCount) {
        return List<MemoryCard>.unmodifiable(selected);
      }
      selected.add(card);
    }
  }
  return List<MemoryCard>.unmodifiable(selected);
}

/// Builds up to [optionCount] shuffled reference choices including [target] and
/// distinct distractors (preferring same-book or same-topic cards when available).
List<MemoryCard> generateChoiceOptions({
  required MemoryCard target,
  required List<MemoryCard> pool,
  int optionCount = 4,
  Random? random,
}) {
  if (optionCount <= 1 || pool.length <= 1) {
    return <MemoryCard>[target];
  }

  final rng = random ?? Random();
  final desiredDistractors = optionCount - 1;

  bool isDistinctFromChosen(MemoryCard candidate, List<MemoryCard> chosen) {
    if (candidate.id == target.id) {
      return false;
    }
    for (final item in chosen) {
      if (item.id == candidate.id) {
        return false;
      }
      if (item.bookId == candidate.bookId &&
          item.chapter == candidate.chapter &&
          item.firstVerse == candidate.firstVerse) {
        return false;
      }
    }
    return true;
  }

  final chosen = <MemoryCard>[target];
  final candidates = pool.where((c) => isDistinctFromChosen(c, chosen)).toList()
    ..shuffle(rng);

  final related = candidates
      .where(
        (c) =>
            c.bookId == target.bookId ||
            c.topicIds.any(target.topicIds.contains),
      )
      .toList(growable: false);
  final unrelated = candidates
      .where(
        (c) =>
            c.bookId != target.bookId &&
            !c.topicIds.any(target.topicIds.contains),
      )
      .toList(growable: false);

  final orderedPool = <MemoryCard>[
    // Include 1-2 plausible distractors from the same book/topic first.
    ...related.take(2),
    ...unrelated,
    ...related.skip(2),
  ];

  for (final candidate in orderedPool) {
    if (chosen.length - 1 >= desiredDistractors) {
      break;
    }
    if (isDistinctFromChosen(candidate, chosen)) {
      chosen.add(candidate);
    }
  }

  chosen.shuffle(rng);
  return List<MemoryCard>.unmodifiable(chosen);
}

/// Computes summary stats across [cards] using [progressByCardId] at [nowMs].
TopicProgressStats computeMemoryStats(
  List<MemoryCard> cards,
  Map<String, MemoryProgress> progressByCardId,
  int nowMs,
) {
  var mastered = 0;
  var studied = 0;
  var due = 0;
  var mistakes = 0;

  for (final card in cards) {
    final progress = progressByCardId[card.id];
    if (progress == null) {
      continue;
    }
    if (progress.lastReviewedAt > 0) {
      studied++;
      if (progress.isDueAt(nowMs)) {
        due++;
      }
    }
    if (progress.isMastered) {
      mastered++;
    }
    if (progress.hasUnresolvedMistake) {
      mistakes++;
    }
  }

  return TopicProgressStats(
    total: cards.length,
    mastered: mastered,
    studied: studied,
    due: due,
    mistakes: mistakes,
  );
}

/// Formats one or more [verses] into plain prompt text for a memorization card
/// without verse numbers so multi-verse passages never leak reference hints.
String formatMemoryPromptText(List<Verse> verses) {
  return verses
      .map((v) => v.text.trim())
      .where((text) => text.isNotEmpty)
      .join(' ');
}
