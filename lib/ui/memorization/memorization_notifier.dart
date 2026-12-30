import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../data/bible_repository.dart';
import '../../domain/input_controller.dart';
import '../../domain/memorization/memorization_catalog.dart';
import '../../domain/memorization/memorization_engine.dart';
import '../../domain/memorization/memory_models.dart';
import '../../domain/memorization/memory_progress.dart';
import '../../domain/models/bible_translation.dart';
import '../../domain/models/book.dart';
import '../../domain/models/verse.dart';

/// State for [MemorizationHubNotifier].
class MemorizationHubState {
  /// Creates a [MemorizationHubState].
  const MemorizationHubState({
    required this.isLoading,
    this.selectedTopic,
    this.mode = MemoryGameMode.multipleChoice,
    this.progressByCardId = const <String, MemoryProgress>{},
    this.versesByCardId = const <String, List<Verse>>{},
    this.errorMessage,
  });

  /// Initial loading state.
  const MemorizationHubState.loading() : this(isLoading: true);

  /// Whether catalog verses and saved progress are still loading.
  final bool isLoading;

  /// Active topic filter (`null` = all topics).
  final MemoryTopicId? selectedTopic;

  /// Selected quiz mode.
  final MemoryGameMode mode;

  /// Persisted spaced-repetition progress keyed by `MemoryCard.id`.
  final Map<String, MemoryProgress> progressByCardId;

  /// Loaded verses from the imported SQLite Bible keyed by `MemoryCard.id`.
  final Map<String, List<Verse>> versesByCardId;

  /// Optional non-fatal error message.
  final String? errorMessage;

  /// Returns a copy with overridden fields.
  MemorizationHubState copyWith({
    bool? isLoading,
    MemoryTopicId? selectedTopic,
    bool clearSelectedTopic = false,
    MemoryGameMode? mode,
    Map<String, MemoryProgress>? progressByCardId,
    Map<String, List<Verse>>? versesByCardId,
    String? errorMessage,
    bool clearError = false,
  }) {
    return MemorizationHubState(
      isLoading: isLoading ?? this.isLoading,
      selectedTopic: clearSelectedTopic
          ? null
          : (selectedTopic ?? this.selectedTopic),
      mode: mode ?? this.mode,
      progressByCardId: progressByCardId ?? this.progressByCardId,
      versesByCardId: versesByCardId ?? this.versesByCardId,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Reactive [ValueNotifier] backing the memorization hub and persistence.
class MemorizationHubNotifier extends ValueNotifier<MemorizationHubState> {
  /// Creates a [MemorizationHubNotifier] backed by [repository].
  MemorizationHubNotifier(
    this.repository, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) : super(const MemorizationHubState.loading()) {
    _translation = translation;
  }

  /// Repository storing imported verses and `memory_progress`.
  final BibleRepository repository;

  /// Active Bible translation used when loading verses for cards.
  BibleTranslation get translation => _translation;
  late BibleTranslation _translation;

  bool _disposed = false;
  int _loadGeneration = 0;

  /// Updates the active translation and reloads card verses from SQLite.
  Future<void> setTranslation(BibleTranslation next) async {
    if (next == _translation) {
      return;
    }
    _translation = next;
    await load();
  }

  /// Reloads data after an error or after importing Bible text.
  Future<void> retry() {
    if (_disposed) {
      return Future<void>.value();
    }
    value = value.copyWith(isLoading: true, clearError: true);
    return load();
  }

  /// Loads persisted memorization progress and imported verses for the catalog.
  Future<void> load() async {
    final generation = ++_loadGeneration;
    try {
      final progress = await repository.loadMemoryProgress();
      final verses = await repository.loadVersesForMemoryCards(
        memorizationCards,
        translation: translation,
      );
      if (_disposed || generation != _loadGeneration) {
        return;
      }
      value = value.copyWith(
        isLoading: false,
        progressByCardId: Map<String, MemoryProgress>.unmodifiable(progress),
        versesByCardId: Map<String, List<Verse>>.unmodifiable(verses),
        clearError: true,
      );
    } catch (_) {
      if (_disposed || generation != _loadGeneration) {
        return;
      }
      value = value.copyWith(
        isLoading: false,
        errorMessage: 'Не удалось загрузить данные тренажёра.',
      );
    }
  }

  /// Changes the selected topic filter (`null` selects all topics).
  void selectTopic(MemoryTopicId? topic) {
    if (topic == null) {
      value = value.copyWith(clearSelectedTopic: true);
    } else {
      value = value.copyWith(selectedTopic: topic);
    }
  }

  /// Switches between multiple-choice and keypad reference entry.
  void setMode(MemoryGameMode mode) {
    if (value.mode == mode) {
      return;
    }
    value = value.copyWith(mode: mode);
  }

  /// Cards within [topic] whose verses exist in the currently imported SQLite DB.
  List<MemoryCard> availableCardsFor(MemoryTopicId? topic) {
    final topicCards = memoryCardsForTopic(topic);
    final loaded = value.versesByCardId;
    return topicCards
        .where((card) => (loaded[card.id]?.isNotEmpty ?? false))
        .toList(growable: false);
  }

  /// Computes progress statistics for [topic] across imported cards.
  TopicProgressStats statsFor(MemoryTopicId? topic, int nowMs) {
    return computeMemoryStats(
      availableCardsFor(topic),
      value.progressByCardId,
      nowMs,
    );
  }

  /// Saves updated progress for one card into SQLite and updates state.
  Future<void> recordProgress(MemoryProgress updated) async {
    await repository.saveMemoryProgress(updated);
    if (_disposed) {
      return;
    }
    final nextMap = Map<String, MemoryProgress>.of(value.progressByCardId);
    nextMap[updated.cardId] = updated;
    value = value.copyWith(
      progressByCardId: Map<String, MemoryProgress>.unmodifiable(nextMap),
    );
  }

  /// Resets saved progress either for [topic] or for the entire catalog.
  Future<void> resetProgress({MemoryTopicId? topic}) async {
    final ids = topic == null
        ? null
        : memoryCardsForTopic(topic).map((c) => c.id);
    await repository.resetMemoryProgress(cardIds: ids);
    if (_disposed) {
      return;
    }
    if (topic == null) {
      value = value.copyWith(
        progressByCardId: const <String, MemoryProgress>{},
      );
      return;
    }
    final removeSet = ids!.toSet();
    final nextMap = Map<String, MemoryProgress>.of(value.progressByCardId)
      ..removeWhere((key, _) => removeSet.contains(key));
    value = value.copyWith(
      progressByCardId: Map<String, MemoryProgress>.unmodifiable(nextMap),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Immutable state for an active memorization quiz session.
class MemorizationSessionState {
  /// Creates a [MemorizationSessionState].
  const MemorizationSessionState({
    required this.cards,
    required this.versesByCardId,
    required this.mode,
    required this.currentIndex,
    required this.choiceOptions,
    this.hintLevel = 0,
    this.isAnswered = false,
    this.lastAnswerCorrect = false,
    this.usedHintOnCurrent = false,
    this.selectedChoiceId,
    this.keypadFeedback,
    this.keypadFeedbackIsError = false,
    this.hadWrongKeypadAttempt = false,
    this.correctCount = 0,
    this.currentStreak = 0,
    this.bestStreak = 0,
    this.missedCards = const <MemoryCard>[],
    this.isFinished = false,
    this.saveErrorMessage,
  });

  /// Ordered cards for this practice round.
  final List<MemoryCard> cards;

  /// Verse texts loaded from SQLite keyed by card ID.
  final Map<String, List<Verse>> versesByCardId;

  /// Quiz answer mode for this round.
  final MemoryGameMode mode;

  /// Zero-based index of the active card.
  final int currentIndex;

  /// Shuffled reference options when [mode] is [MemoryGameMode.multipleChoice].
  final List<MemoryCard> choiceOptions;

  /// Progressive hint level (`0` = none, `1` = topic + truth, `2` = book name).
  final int hintLevel;

  /// Whether the current question has been resolved (answered or revealed).
  final bool isAnswered;

  /// Whether the current resolved question was answered correctly.
  final bool lastAnswerCorrect;

  /// Whether a hint or partial wrong attempt was used on this question.
  final bool usedHintOnCurrent;

  /// Card ID tapped by the user in multiple-choice mode.
  final String? selectedChoiceId;

  /// Inline guidance displayed after a non-exact keypad submission.
  final String? keypadFeedback;

  /// Whether [keypadFeedback] represents an incorrect book/chapter attempt.
  final bool keypadFeedbackIsError;

  /// Tracks whether the user missed on an earlier keypad attempt for this card.
  final bool hadWrongKeypadAttempt;

  /// Total questions answered correctly in this round.
  final int correctCount;

  /// Current consecutive correct streak in this round.
  final int currentStreak;

  /// Highest streak reached during this round.
  final int bestStreak;

  /// Cards answered incorrectly or revealed during this round.
  final List<MemoryCard> missedCards;

  /// Whether all cards in [cards] have been completed.
  final bool isFinished;

  /// Non-fatal error when persisting progress for the current card failed.
  final String? saveErrorMessage;

  /// Active card for [currentIndex].
  MemoryCard get currentCard => cards[currentIndex];

  /// Ordered verses belonging to [currentCard].
  List<Verse> get currentVerses =>
      versesByCardId[currentCard.id] ?? const <Verse>[];

  /// Returns a copy with overridden fields.
  MemorizationSessionState copyWith({
    int? currentIndex,
    List<MemoryCard>? choiceOptions,
    int? hintLevel,
    bool? isAnswered,
    bool? lastAnswerCorrect,
    bool? usedHintOnCurrent,
    String? selectedChoiceId,
    bool clearSelectedChoiceId = false,
    String? keypadFeedback,
    bool clearKeypadFeedback = false,
    bool? keypadFeedbackIsError,
    bool? hadWrongKeypadAttempt,
    int? correctCount,
    int? currentStreak,
    int? bestStreak,
    List<MemoryCard>? missedCards,
    bool? isFinished,
    String? saveErrorMessage,
    bool clearSaveError = false,
  }) {
    return MemorizationSessionState(
      cards: cards,
      versesByCardId: versesByCardId,
      mode: mode,
      currentIndex: currentIndex ?? this.currentIndex,
      choiceOptions: choiceOptions ?? this.choiceOptions,
      hintLevel: hintLevel ?? this.hintLevel,
      isAnswered: isAnswered ?? this.isAnswered,
      lastAnswerCorrect: lastAnswerCorrect ?? this.lastAnswerCorrect,
      usedHintOnCurrent: usedHintOnCurrent ?? this.usedHintOnCurrent,
      selectedChoiceId: clearSelectedChoiceId
          ? null
          : (selectedChoiceId ?? this.selectedChoiceId),
      keypadFeedback: clearKeypadFeedback
          ? null
          : (keypadFeedback ?? this.keypadFeedback),
      keypadFeedbackIsError:
          keypadFeedbackIsError ?? this.keypadFeedbackIsError,
      hadWrongKeypadAttempt:
          hadWrongKeypadAttempt ?? this.hadWrongKeypadAttempt,
      correctCount: correctCount ?? this.correctCount,
      currentStreak: currentStreak ?? this.currentStreak,
      bestStreak: bestStreak ?? this.bestStreak,
      missedCards: missedCards ?? this.missedCards,
      isFinished: isFinished ?? this.isFinished,
      saveErrorMessage: clearSaveError
          ? null
          : (saveErrorMessage ?? this.saveErrorMessage),
    );
  }
}

/// Controller driving a single memorization practice round.
class MemorizationSessionNotifier
    extends ValueNotifier<MemorizationSessionState> {
  /// Creates a [MemorizationSessionNotifier].
  MemorizationSessionNotifier({
    required this.hubNotifier,
    required List<MemoryCard> cards,
    required List<MemoryCard> distractorPool,
    required MemoryGameMode mode,
    Random? random,
    int Function()? nowProvider,
  }) : assert(cards.isNotEmpty, 'A memorization round requires >= 1 card.'),
       _distractorPool = distractorPool,
       _random = random ?? Random(),
       _nowProvider =
           nowProvider ?? (() => DateTime.now().millisecondsSinceEpoch),
       super(
         MemorizationSessionState(
           cards: List<MemoryCard>.unmodifiable(cards),
           versesByCardId: hubNotifier.value.versesByCardId,
           mode: mode,
           currentIndex: 0,
           choiceOptions: mode == MemoryGameMode.multipleChoice
               ? generateChoiceOptions(
                   target: cards.first,
                   pool: distractorPool,
                   random: random,
                 )
               : const <MemoryCard>[],
         ),
       );

  /// Hub notifier used to persist per-card Leitner progress.
  final MemorizationHubNotifier hubNotifier;

  final List<MemoryCard> _distractorPool;
  final Random _random;
  final int Function() _nowProvider;

  bool _disposed = false;

  /// Reveals the next hint level (`0 -> 1` truth/topic, `1 -> 2` book name).
  void revealNextHint() {
    if (value.isAnswered || value.hintLevel >= 2) {
      return;
    }
    value = value.copyWith(
      hintLevel: value.hintLevel + 1,
      usedHintOnCurrent: true,
    );
  }

  /// Submits [picked] in multiple-choice mode and persists updated progress.
  Future<void> submitChoice(MemoryCard picked) async {
    if (value.isAnswered || value.isFinished) {
      return;
    }
    final target = value.currentCard;
    final isCorrect = picked.id == target.id;
    final nextCorrect = value.correctCount + (isCorrect ? 1 : 0);
    final nextStreak = isCorrect ? value.currentStreak + 1 : 0;
    final nextBest = max(value.bestStreak, nextStreak);
    final nextMissed = isCorrect
        ? value.missedCards
        : List<MemoryCard>.unmodifiable(<MemoryCard>[
            ...value.missedCards,
            target,
          ]);

    value = value.copyWith(
      isAnswered: true,
      lastAnswerCorrect: isCorrect,
      selectedChoiceId: picked.id,
      correctCount: nextCorrect,
      currentStreak: nextStreak,
      bestStreak: nextBest,
      missedCards: nextMissed,
    );

    await _saveOutcome(
      target,
      isCorrect: isCorrect,
      usedHint: value.usedHintOnCurrent,
    );
  }

  /// Evaluates a keypad [reference] submission against [targetBook] and the
  /// active card.
  Future<KeypadMatchQuality> submitKeypadReference(
    ScriptureReference reference,
    Book targetBook,
  ) async {
    if (value.isAnswered || value.isFinished) {
      return KeypadMatchQuality.exact;
    }

    final target = value.currentCard;
    final quality = evaluateKeypadAnswer(target, reference);
    if (quality == KeypadMatchQuality.exact) {
      final assisted = value.usedHintOnCurrent || value.hadWrongKeypadAttempt;
      final nextStreak = value.currentStreak + 1;
      value = value.copyWith(
        isAnswered: true,
        lastAnswerCorrect: true,
        usedHintOnCurrent: assisted,
        clearKeypadFeedback: true,
        keypadFeedbackIsError: false,
        correctCount: value.correctCount + 1,
        currentStreak: nextStreak,
        bestStreak: max(value.bestStreak, nextStreak),
      );
      await _saveOutcome(target, isCorrect: true, usedHint: assisted);
      return quality;
    }

    final String feedback;
    switch (quality) {
      case KeypadMatchQuality.rightBookAndChapter:
        feedback = 'Книга и глава верны! Уточните номер стиха.';
      case KeypadMatchQuality.rightBookOnly:
        feedback = 'Книга верна (${targetBook.abbr}), но глава другая.';
      case KeypadMatchQuality.wrong:
        feedback =
            'Неверная книга. Попробуйте ещё раз или нажмите «Подсказка».';
      case KeypadMatchQuality.exact:
        feedback = '';
    }

    value = value.copyWith(
      keypadFeedback: feedback,
      keypadFeedbackIsError: true,
      hadWrongKeypadAttempt: true,
    );
    return quality;
  }

  /// Reveals the correct reference and records this card as missed.
  Future<void> revealAnswer() async {
    if (value.isAnswered || value.isFinished) {
      return;
    }
    final target = value.currentCard;
    value = value.copyWith(
      isAnswered: true,
      lastAnswerCorrect: false,
      clearKeypadFeedback: true,
      keypadFeedbackIsError: false,
      currentStreak: 0,
      missedCards: List<MemoryCard>.unmodifiable(<MemoryCard>[
        ...value.missedCards,
        target,
      ]),
    );
    await _saveOutcome(target, isCorrect: false, usedHint: true);
  }

  /// Advances to the next card, or finishes the round on the last card.
  void nextQuestion() {
    if (value.isFinished) {
      return;
    }
    final nextIndex = value.currentIndex + 1;
    if (nextIndex >= value.cards.length) {
      value = value.copyWith(isFinished: true);
      return;
    }
    final nextCard = value.cards[nextIndex];
    final nextOptions = value.mode == MemoryGameMode.multipleChoice
        ? generateChoiceOptions(
            target: nextCard,
            pool: _distractorPool,
            random: _random,
          )
        : const <MemoryCard>[];
    value = value.copyWith(
      currentIndex: nextIndex,
      choiceOptions: nextOptions,
      hintLevel: 0,
      isAnswered: false,
      lastAnswerCorrect: false,
      usedHintOnCurrent: false,
      clearSelectedChoiceId: true,
      clearKeypadFeedback: true,
      keypadFeedbackIsError: false,
      hadWrongKeypadAttempt: false,
      clearSaveError: true,
    );
  }

  Future<void> _saveOutcome(
    MemoryCard card, {
    required bool isCorrect,
    required bool usedHint,
  }) async {
    final current = hubNotifier.value.progressByCardId[card.id];
    final updated = computeNextMemoryProgress(
      current,
      cardId: card.id,
      isCorrect: isCorrect,
      usedHint: usedHint,
      nowMs: _nowProvider(),
    );
    try {
      await hubNotifier.recordProgress(updated);
      if (_disposed) {
        return;
      }
      if (value.saveErrorMessage != null) {
        value = value.copyWith(clearSaveError: true);
      }
    } catch (_) {
      if (_disposed) {
        return;
      }
      value = value.copyWith(
        saveErrorMessage: 'Не удалось сохранить прогресс.',
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
