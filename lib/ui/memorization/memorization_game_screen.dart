import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../data/android_launcher_bridge.dart';
import '../../data/bible_repository.dart';
import '../../domain/book_catalog_translation.dart';
import '../../domain/book_code_search.dart';
import '../../domain/input_controller.dart';
import '../../domain/memorization/memorization_catalog.dart';
import '../../domain/memorization/memorization_engine.dart';
import '../../domain/memorization/memory_models.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/bible_translation.dart';
import '../../domain/models/book.dart';
import '../../domain/models/verse.dart';
import '../../domain/versification_mapper.dart';
import '../app_settings_notifier.dart';
import '../app_theme.dart';
import '../bookmarks_notifier.dart';
import '../fast_page_route.dart';
import '../haptics.dart';
import '../input_controller_notifier.dart';
import '../widgets/expressive_press.dart';
import '../reader_screen.dart';
import '../recent_passages_notifier.dart';
import '../tabular_figures.dart';
import '../typography.dart';
import '../widgets/letter_keypad.dart';
import '../widgets/numeric_keypad.dart';
import '../widgets/responsive_container.dart';
import 'memorization_notifier.dart';

/// Interactive Bible verse memorization round screen supporting both 4-choice
/// and custom-keypad reference entry without leaking the reference prematurely.
class MemorizationGameScreen extends StatefulWidget {
  /// Creates a [MemorizationGameScreen].
  const MemorizationGameScreen({
    required this.repository,
    required this.books,
    required this.hubNotifier,
    required this.roundCards,
    required this.distractorPool,
    required this.mode,
    this.maxVersesByChapter = const <({int bookId, int chapter}), int>{},
    this.topicId,
    this.bookmarksNotifier,
    this.settingsNotifier,
    this.recentPassagesNotifier,
    this.launcherBridge,
    this.random,
    this.nowProvider,
    this.onSwitchTranslation,
    this.hasNwtImported = true,
    this.importedTranslations,
    super.key,
  });

  /// SQLite repository forwarded when opening a verse in [BibleReaderPage].
  final BibleRepository repository;

  /// Catalog of Bible books.
  final List<Book> books;

  /// Per-chapter maximum verse bounds enforced in keypad input mode.
  final ChapterVerseCounts maxVersesByChapter;

  /// Shared memorization hub state manager.
  final MemorizationHubNotifier hubNotifier;

  /// Ordered cards for the current practice round.
  final List<MemoryCard> roundCards;

  /// Pool of cards eligible to serve as distractors in 4-choice mode.
  final List<MemoryCard> distractorPool;

  /// Quiz answer mode for this round.
  final MemoryGameMode mode;

  /// Topic filter active for this round (`null` = all topics).
  final MemoryTopicId? topicId;

  /// Optional shared bookmarks notifier.
  final BookmarksNotifier? bookmarksNotifier;

  /// Optional shared app settings notifier.
  final AppSettingsNotifier? settingsNotifier;

  /// Optional shared recent-passages notifier.
  final RecentPassagesNotifier? recentPassagesNotifier;

  /// Optional Android launcher bridge.
  final AndroidLauncherBridge? launcherBridge;

  /// Optional seeded PRNG (primarily for tests).
  final Random? random;

  /// Optional clock override in epoch milliseconds (primarily for tests).
  final int Function()? nowProvider;

  /// Optional callback invoked when switching translation inside a reader.
  final Future<bool> Function(BibleTranslation target)? onSwitchTranslation;

  /// Whether NWT verses are currently imported in the local database.
  final bool hasNwtImported;

  /// Optional set of translations currently imported in the local database.
  final Set<BibleTranslation>? importedTranslations;

  @override
  State<MemorizationGameScreen> createState() => _MemorizationGameScreenState();
}

class _MemorizationGameScreenState extends State<MemorizationGameScreen> {
  late MemorizationSessionNotifier _sessionNotifier;
  late final InputControllerNotifier _inputNotifier;
  late final Map<int, Book> _booksById;
  late final List<String> _letters;
  late final List<MemoryCard> _localizedDistractorPool;
  late final ScrollController _verseScrollController;

  BibleTranslation get _activeTranslation => widget.hubNotifier.translation;

  MemoryCard _localizeCard(MemoryCard card) =>
      localizeMemoryCardForTranslation(card, _activeTranslation);

  @override
  void initState() {
    super.initState();
    final localizedBooks = localizeBooksForTranslation(
      widget.books,
      _activeTranslation,
    );
    _booksById = <int, Book>{for (final book in localizedBooks) book.id: book};
    _letters = BookCodeSearch.extractBookCodeLetters(localizedBooks);
    _verseScrollController = ScrollController();
    _inputNotifier = InputControllerNotifier(
      InputController(
        localizedBooks,
        maxVersesByChapter: widget.maxVersesByChapter,
      ),
    );
    _localizedDistractorPool = widget.distractorPool
        .map(_localizeCard)
        .toList(growable: false);
    _sessionNotifier = _createSession(
      widget.roundCards.map(_localizeCard).toList(growable: false),
    );
  }

  MemorizationSessionNotifier _createSession(List<MemoryCard> localizedCards) {
    return MemorizationSessionNotifier(
      hubNotifier: widget.hubNotifier,
      cards: localizedCards,
      distractorPool: _localizedDistractorPool,
      mode: widget.mode,
      random: widget.random,
      nowProvider: widget.nowProvider,
    );
  }

  void _restartWithCards(List<MemoryCard> cards) {
    if (cards.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    _sessionNotifier.dispose();
    _inputNotifier.clear();
    setState(() {
      _sessionNotifier = _createSession(cards);
    });
  }

  void _playFreshRound() {
    final nowMs =
        widget.nowProvider?.call() ?? DateTime.now().millisecondsSinceEpoch;
    final available = widget.hubNotifier.availableCardsFor(widget.topicId);
    final freshCards = selectRoundCards(
      availableCards: available,
      progressByCardId: widget.hubNotifier.value.progressByCardId,
      nowMs: nowMs,
      maxCount: 10,
      random: widget.random,
    );
    _restartWithCards(freshCards.map(_localizeCard).toList(growable: false));
  }

  Future<void> _handleChoicePressed(MemoryCard option) async {
    AppHaptics.selection();
    await _sessionNotifier.submitChoice(option);
  }

  Future<void> _handleKeypadSubmit() async {
    final reference = _inputNotifier.submit();
    if (reference == null) {
      return;
    }
    final targetCard = _sessionNotifier.value.currentCard;
    final targetBook = _booksById[targetCard.bookId];
    if (targetBook == null) {
      return;
    }

    final quality = await _sessionNotifier.submitKeypadReference(
      reference,
      targetBook,
    );
    if (!mounted) {
      return;
    }
    if (quality == KeypadMatchQuality.wrong) {
      AppHaptics.reject();
      _inputNotifier.clear();
    } else if (quality == KeypadMatchQuality.exact) {
      AppHaptics.confirm();
      _inputNotifier.clear();
    } else {
      AppHaptics.selection();
    }
  }

  void _handleNextQuestion() {
    _inputNotifier.clear();
    if (_verseScrollController.hasClients) {
      _verseScrollController.jumpTo(0);
    }
    _sessionNotifier.nextQuestion();
  }

  Future<void> _openInReader(MemoryCard card) async {
    final book = _booksById[card.bookId];
    if (book == null) {
      return;
    }
    AppHaptics.tap();
    final canonical = convertVerseReference(
      VerseRef(bookId: book.id, chapter: card.chapter, verse: card.firstVerse),
      from: _activeTranslation,
      to: BibleTranslation.nwt,
    );
    await widget.recentPassagesNotifier?.record(
      bookId: canonical.bookId,
      chapter: canonical.chapter,
      verse: canonical.verse,
    );
    if (!mounted) {
      return;
    }
    await Navigator.of(context).push<void>(
      FastPageRoute<void>(
        builder: (_) => BibleReaderPage(
          repository: widget.repository,
          book: book,
          initialChapter: card.chapter,
          highlightedVerse: card.firstVerse,
          bookmarksNotifier: widget.bookmarksNotifier,
          settingsNotifier: widget.settingsNotifier,
          recentPassagesNotifier: widget.recentPassagesNotifier,
          launcherBridge: widget.launcherBridge,
          onSwitchTranslation: widget.onSwitchTranslation,
          hasNwtImported: widget.hasNwtImported,
          importedTranslations: widget.importedTranslations,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _verseScrollController.dispose();
    _inputNotifier.dispose();
    _sessionNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final settings = widget.settingsNotifier?.value ?? const AppSettings();

    return ValueListenableBuilder<MemorizationSessionState>(
      valueListenable: _sessionNotifier,
      builder: (context, state, _) {
        if (state.isFinished) {
          return Scaffold(
            appBar: AppBar(title: const Text('Итоги раунда')),
            body: SafeArea(
              child: ResponsiveContainer(
                maxWidth: 820,
                child: _buildSummaryBody(context, state, theme, colorScheme),
              ),
            ),
          );
        }

        final targetCard = state.currentCard;
        final targetBook = _booksById[targetCard.bookId]!;
        final progressValue =
            (state.currentIndex + (state.isAnswered ? 1 : 0)) /
            state.cards.length;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              'Вопрос ${state.currentIndex + 1} / ${state.cards.length}',
              key: const Key('memory_progress_title'),
              style: theme.textTheme.titleLarge?.withTabularFigures,
            ),
            actions: <Widget>[
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.md),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(Icons.check_circle_outline_rounded, size: 20),
                      const SizedBox(width: 4),
                      Text(
                        '${state.correctCount}',
                        key: const Key('memory_score_badge'),
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)
                            .withTabularFigures,
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.local_fire_department_rounded, size: 20),
                      const SizedBox(width: 4),
                      Text(
                        '${state.currentStreak}',
                        key: const Key('memory_streak_badge'),
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w700)
                            .withTabularFigures,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: ResponsiveContainer(
              maxWidth: 820,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  LinearProgressIndicator(value: progressValue),
                  if (state.saveErrorMessage != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        0,
                      ),
                      child: Text(
                        state.saveErrorMessage!,
                        key: const Key('memorization_save_error'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.error,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _verseScrollController,
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.md,
                        AppSpacing.lg,
                        AppSpacing.sm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          _buildVerseCard(
                            verses: state.currentVerses,
                            settings: settings,
                            colorScheme: colorScheme,
                          ),
                          if (state.hintLevel >= 1) ...<Widget>[
                            const SizedBox(height: 12),
                            _buildTruthHintCard(
                              targetCard,
                              theme: theme,
                              colorScheme: colorScheme,
                            ),
                          ],
                          if (state.hintLevel >= 2) ...<Widget>[
                            const SizedBox(height: 8),
                            _buildBookHintCard(
                              targetBook,
                              theme: theme,
                              colorScheme: colorScheme,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.xs,
                      AppSpacing.md,
                      AppSpacing.md,
                    ),
                    child: state.isAnswered
                        ? _buildAnsweredArea(
                            context,
                            state: state,
                            targetCard: targetCard,
                            targetBook: targetBook,
                            theme: theme,
                            colorScheme: colorScheme,
                          )
                        : state.mode == MemoryGameMode.multipleChoice
                        ? _buildMultipleChoiceArea(
                            state: state,
                            colorScheme: colorScheme,
                          )
                        : _buildKeypadArea(
                            state: state,
                            leftHandedMode: settings.leftHandedMode,
                            theme: theme,
                            colorScheme: colorScheme,
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildVerseCard({
    required List<Verse> verses,
    required AppSettings settings,
    required ColorScheme colorScheme,
  }) {
    final verseStyle = AppTypography.verse(
      family: settings.fontFamily,
      fontSize: settings.fontSize,
      lineHeight: settings.lineHeight,
      color: colorScheme.onSurface,
    );
    final promptText = formatMemoryPromptText(verses);

    return Card(
      key: const Key('memory_verse_card'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: promptText.isEmpty
            ? const Text('Стихи не найдены в импортированной Библии')
            : Text(
                promptText,
                key: const Key('memory_verse_text'),
                style: verseStyle,
              ),
      ),
    );
  }

  Widget _buildTruthHintCard(
    MemoryCard card, {
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    final topicTitles = card.topicIds
        .map((id) => memoryTopicById(id).title)
        .join(' · ');

    return Card(
      key: const Key('memory_hint_truth'),
      color: colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Тема: $topicTitles',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              card.truthSummaries.join(' / '),
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBookHintCard(
    Book targetBook, {
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    return Card(
      key: const Key('memory_hint_book'),
      color: colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.book_rounded,
              size: 18,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Книга: ${targetBook.name}',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnsweredArea(
    BuildContext context, {
    required MemorizationSessionState state,
    required MemoryCard targetCard,
    required Book targetBook,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    final abbrRef = targetCard.formatReference(targetBook);
    final isLast = state.currentIndex + 1 >= state.cards.length;
    final containerColor = state.lastAnswerCorrect
        ? colorScheme.primaryContainer
        : colorScheme.errorContainer;
    final onContainerColor = state.lastAnswerCorrect
        ? colorScheme.onPrimaryContainer
        : colorScheme.onErrorContainer;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Card(
          key: const Key('memory_answer_feedback'),
          color: containerColor,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      state.lastAnswerCorrect
                          ? Icons.check_circle_rounded
                          : Icons.info_outline_rounded,
                      color: onContainerColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        state.lastAnswerCorrect
                            ? 'Верно! $abbrRef'
                            : 'Ответ: $abbrRef',
                        style: AppTypography.reference(
                          theme.textTheme.titleMedium,
                        ).copyWith(
                          color: onContainerColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${targetBook.name} ${targetCard.chapter}:${formatMemoryVerseNumbers(targetCard.verses)}',
                  style: AppTypography.reference(
                    theme.textTheme.labelLarge,
                  ).copyWith(color: onContainerColor),
                ),
                const SizedBox(height: 4),
                Text(
                  targetCard.truthSummaries.join(' / '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: onContainerColor,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: <Widget>[
            Expanded(
              child: ExpressivePress(
                pressedScale: ExpressivePress.cardScale,
                child: OutlinedButton.icon(
                  key: const Key('memory_open_in_reader_button'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () => _openInReader(targetCard),
                  icon: const Icon(Icons.menu_book_rounded),
                  label: const Text('В Библии'),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ExpressivePress(
                pressedScale: ExpressivePress.cardScale,
                child: FilledButton.icon(
                  key: const Key('memory_next_button'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _handleNextQuestion,
                  icon: Icon(isLast ? Icons.done_all_rounded : Icons.arrow_forward_rounded),
                  label: Text(isLast ? 'Итоги' : 'Дальше'),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMultipleChoiceArea({
    required MemorizationSessionState state,
    required ColorScheme colorScheme,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Align(
          alignment: Alignment.centerRight,
          child: ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: OutlinedButton.icon(
              key: const Key('memory_hint_button'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: state.hintLevel < 2
                  ? _sessionNotifier.revealNextHint
                  : null,
              icon: const Icon(Icons.lightbulb_outline_rounded),
              label: Text(
                state.hintLevel == 0
                    ? 'Подсказка'
                    : state.hintLevel == 1
                    ? 'Ещё подсказка'
                    : 'Все подсказки открыты',
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < state.choiceOptions.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 8),
          _buildChoiceButton(
            index: i,
            option: state.choiceOptions[i],
            colorScheme: colorScheme,
          ),
        ],
      ],
    );
  }

  Widget _buildChoiceButton({
    required int index,
    required MemoryCard option,
    required ColorScheme colorScheme,
  }) {
    final book = _booksById[option.bookId]!;
    final label = option.formatReference(book);

    return SizedBox(
      height: 52,
      child: ExpressivePress(
        pressedScale: ExpressivePress.cardScale,
        child: FilledButton(
          key: Key('memory_choice_$index'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 52),
            backgroundColor: colorScheme.surfaceContainerHigh,
            foregroundColor: colorScheme.onSurface,
            shape: RoundedRectangleBorder(borderRadius: AppRadii.largeAll),
          ),
          onPressed: () => _handleChoicePressed(option),
          child: Text(
            label,
            style: AppTypography.reference(
              Theme.of(context).textTheme.titleMedium,
            ).copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildKeypadArea({
    required MemorizationSessionState state,
    required bool leftHandedMode,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    return ValueListenableBuilder<InputState>(
      valueListenable: _inputNotifier,
      builder: (context, inputState, _) {
        final preview = inputState.livePreview;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Container(
                    key: const Key('memory_keypad_preview'),
                    height: 48,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                    ),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: AppRadii.mediumAll,
                    ),
                    child: Text(
                      preview.isEmpty ? 'Выберите код книги...' : preview,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: preview.isEmpty
                            ? colorScheme.onSurfaceVariant
                            : colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.outlined(
                  key: const Key('memory_hint_button'),
                  tooltip: 'Подсказка',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: state.hintLevel < 2
                      ? _sessionNotifier.revealNextHint
                      : null,
                  icon: const Icon(Icons.lightbulb_outline_rounded),
                ),
                const SizedBox(width: 4),
                ExpressivePress(
                  pressedScale: ExpressivePress.cardScale,
                  child: TextButton(
                    key: const Key('memory_reveal_button'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () async {
                      _inputNotifier.clear();
                      await _sessionNotifier.revealAnswer();
                    },
                    child: const Text('Ответ'),
                  ),
                ),
              ],
            ),
            if (state.keypadFeedback != null) ...<Widget>[
              const SizedBox(height: 8),
              Container(
                key: const Key('memory_keypad_feedback'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                decoration: BoxDecoration(
                  color: colorScheme.errorContainer,
                  borderRadius: AppRadii.mediumAll,
                ),
                child: Text(
                  state.keypadFeedback!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            if (inputState.selectedBook == null)
              LetterKeypad(
                state: inputState,
                letters: _letters,
                onCharPressed: _inputNotifier.inputCodeChar,
                onBackspace: _inputNotifier.backspace,
                onClearAll: _inputNotifier.clear,
                onConfirmBook: _inputNotifier.confirmBook,
              )
            else
              NumericKeypad(
                state: inputState,
                leftHandedMode: leftHandedMode,
                showDashKey: state.currentCard.verses.length >= 2,
                submitLabel: 'Проверить',
                submitIcon: Icons.check_rounded,
                onDigitPressed: _inputNotifier.inputDigit,
                onColonPressed: _inputNotifier.inputColon,
                onDashPressed: _inputNotifier.inputDash,
                onBackspace: _inputNotifier.backspace,
                onClearAll: _inputNotifier.clear,
                onSubmit: _handleKeypadSubmit,
              ),
          ],
        );
      },
    );
  }

  Widget _buildSummaryBody(
    BuildContext context,
    MemorizationSessionState state,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final total = state.cards.length;
    final pct = total > 0 ? ((state.correctCount * 100) / total).round() : 0;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Результат: ${state.correctCount} из $total ($pct%)',
                  key: const Key('memory_summary_accuracy'),
                  style: theme.textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700)
                      .withTabularFigures,
                ),
                const SizedBox(height: 8),
                Text(
                  'Лучшая серия: ${state.bestStreak}',
                  key: const Key('memory_summary_streak'),
                  style: theme.textTheme.titleMedium
                      ?.copyWith(color: colorScheme.onSurfaceVariant)
                      .withTabularFigures,
                ),
              ],
            ),
          ),
        ),
        if (state.missedCards.isNotEmpty) ...<Widget>[
          const SizedBox(height: 16),
          Text(
            'Для повторения (${state.missedCards.length})',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700)
                .withTabularFigures,
          ),
          const SizedBox(height: 8),
          for (final card in state.missedCards)
            if (_booksById[card.bookId] case final Book book)
              Card(
                margin: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: ExpressivePress(
                  pressedScale: ExpressivePress.cardScale,
                  child: ListTile(
                    key: Key('memory_missed_tile_${card.id}'),
                    minTileHeight: 48,
                    leading: const Icon(Icons.menu_book_rounded),
                    title: Text(card.formatReference(book)),
                    subtitle: Text(
                      card.truthSummaries.join(' / '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _openInReader(card),
                  ),
                ),
              ),
        ],
        const SizedBox(height: 16),
        if (state.missedCards.isNotEmpty) ...<Widget>[
          ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: FilledButton.icon(
              key: const Key('memory_retry_mistakes_button'),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
              onPressed: () => _restartWithCards(state.missedCards),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Повторить ошибки'),
            ),
          ),
          const SizedBox(height: 12),
        ],
        ExpressivePress(
          pressedScale: ExpressivePress.cardScale,
          child: FilledButton.tonalIcon(
            key: const Key('memory_play_again_button'),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
            onPressed: _playFreshRound,
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Ещё раунд'),
          ),
        ),
        const SizedBox(height: 12),
        ExpressivePress(
          pressedScale: ExpressivePress.cardScale,
          child: OutlinedButton(
            key: const Key('memory_finish_button'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('К темам'),
          ),
        ),
      ],
    );
  }
}
