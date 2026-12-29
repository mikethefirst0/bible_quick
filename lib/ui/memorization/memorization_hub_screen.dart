import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../data/android_launcher_bridge.dart';
import '../../data/bible_repository.dart';
import '../../domain/book_catalog_translation.dart';
import '../../domain/input_controller.dart';
import '../../domain/memorization/memorization_catalog.dart';
import '../../domain/memorization/memorization_engine.dart';
import '../../domain/models/bible_translation.dart';
import '../../domain/models/book.dart';
import '../app_settings_notifier.dart';
import '../app_theme.dart';
import '../bookmarks_notifier.dart';
import '../fast_page_route.dart';
import '../haptics.dart';
import '../recent_passages_notifier.dart';
import '../tabular_figures.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/expressive_press.dart';
import '../widgets/loading_state.dart';
import '../widgets/responsive_container.dart';
import 'memorization_game_screen.dart';
import 'memorization_notifier.dart';
import 'memorization_truths_screen.dart';
import '../widgets/app_surface_motion.dart';

enum _HubMenuAction { resetProgress }

/// Landing hub for the isolated Bible verse memorization trainer.
class MemorizationHubScreen extends StatefulWidget {
  /// Creates a [MemorizationHubScreen].
  const MemorizationHubScreen({
    required this.repository,
    required this.books,
    this.maxVersesByChapter = const <({int bookId, int chapter}), int>{},
    this.bookmarksNotifier,
    this.settingsNotifier,
    this.recentPassagesNotifier,
    this.launcherBridge,
    this.random,
    this.nowProvider,
    this.onSwitchTranslation,
    this.onOpenImport,
    this.hasNwtImported = true,
    this.importedTranslations,
    super.key,
  });

  /// SQLite repository providing verses and `memory_progress`.
  final BibleRepository repository;

  /// Catalog of Bible books.
  final List<Book> books;

  /// Per-chapter maximum verse bounds forwarded to keypad quiz mode.
  final ChapterVerseCounts maxVersesByChapter;

  /// Optional shared bookmarks notifier forwarded to reader screens.
  final BookmarksNotifier? bookmarksNotifier;

  /// Optional shared app settings notifier forwarded to game & reader screens.
  final AppSettingsNotifier? settingsNotifier;

  /// Optional shared recent-passages notifier forwarded to reader screens.
  final RecentPassagesNotifier? recentPassagesNotifier;

  /// Optional Android launcher bridge forwarded to reader screens.
  final AndroidLauncherBridge? launcherBridge;

  /// Optional seeded PRNG (primarily for tests).
  final Random? random;

  /// Optional clock override in epoch milliseconds (primarily for tests).
  final int Function()? nowProvider;

  /// Optional callback invoked when switching translation inside a reader.
  final Future<bool> Function(BibleTranslation target)? onSwitchTranslation;

  /// Optional callback that opens the EPUB import screen.
  final Future<void> Function()? onOpenImport;

  /// Whether NWT verses are currently imported in the local database.
  final bool hasNwtImported;

  /// Optional set of translations currently imported in the local database.
  final Set<BibleTranslation>? importedTranslations;

  @override
  State<MemorizationHubScreen> createState() => _MemorizationHubScreenState();
}

class _MemorizationHubScreenState extends State<MemorizationHubScreen> {
  late final MemorizationHubNotifier _hubNotifier;

  BibleTranslation get _activeTranslation =>
      widget.settingsNotifier?.value.translation ?? BibleTranslation.nwt;

  @override
  void initState() {
    super.initState();
    _hubNotifier = MemorizationHubNotifier(
      widget.repository,
      translation: _activeTranslation,
    )..load();
    widget.settingsNotifier?.addListener(_handleSettingsChanged);
  }

  void _handleSettingsChanged() {
    final nextTranslation = _activeTranslation;
    if (nextTranslation != _hubNotifier.translation && mounted) {
      _hubNotifier.setTranslation(nextTranslation);
      setState(() {});
    }
  }

  @override
  void dispose() {
    widget.settingsNotifier?.removeListener(_handleSettingsChanged);
    _hubNotifier.dispose();
    super.dispose();
  }

  int _nowMs() =>
      widget.nowProvider?.call() ?? DateTime.now().millisecondsSinceEpoch;

  Future<void> _openImportAndReload() async {
    await widget.onOpenImport?.call();
    if (mounted) {
      await _hubNotifier.retry();
    }
  }

  Future<void> _startRound({required bool onlyMistakes}) async {
    final state = _hubNotifier.value;
    final available = _hubNotifier.availableCardsFor(state.selectedTopic);
    if (available.isEmpty) {
      return;
    }

    final roundCards = selectRoundCards(
      availableCards: available,
      progressByCardId: state.progressByCardId,
      nowMs: _nowMs(),
      maxCount: 10,
      onlyMistakes: onlyMistakes,
      random: widget.random,
    );
    if (roundCards.isEmpty) {
      return;
    }

    final allAvailable = _hubNotifier.availableCardsFor(null);
    final distractorPool = available.length >= 4 ? available : allAvailable;

    final localizedBooks = localizeBooksForTranslation(
      widget.books,
      _activeTranslation,
    );

    await Navigator.of(context).push<void>(
      FastPageRoute<void>(
        builder: (_) => MemorizationGameScreen(
          repository: widget.repository,
          books: localizedBooks,
          maxVersesByChapter: widget.maxVersesByChapter,
          hubNotifier: _hubNotifier,
          roundCards: roundCards,
          distractorPool: distractorPool,
          mode: state.mode,
          topicId: state.selectedTopic,
          bookmarksNotifier: widget.bookmarksNotifier,
          settingsNotifier: widget.settingsNotifier,
          recentPassagesNotifier: widget.recentPassagesNotifier,
          launcherBridge: widget.launcherBridge,
          random: widget.random,
          nowProvider: widget.nowProvider,
          onSwitchTranslation: widget.onSwitchTranslation,
          hasNwtImported: widget.hasNwtImported,
          importedTranslations: widget.importedTranslations,
        ),
      ),
    );
  }

  Future<void> _openTruthsGuide() async {
    final localizedBooks = localizeBooksForTranslation(
      widget.books,
      _activeTranslation,
    );
    await Navigator.of(context).push<void>(
      FastPageRoute<void>(
        builder: (_) => MemorizationTruthsScreen(
          repository: widget.repository,
          books: localizedBooks,
          hubNotifier: _hubNotifier,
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

  Future<void> _confirmResetProgress() async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Сбросить прогресс?'),
        content: const Text(
          'Статистика запоминания и интервалы повторения по всем стихам будут очищены.',
        ),
        actions: <Widget>[
          ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Отмена'),
            ),
          ),
          ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: FilledButton(
              key: const Key('memory_confirm_reset_button'),
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Сбросить'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    await _hubNotifier.resetProgress();
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Прогресс тренажёра сброшен')),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.workspace_premium_rounded, size: 24),
            SizedBox(width: 8),
            Flexible(child: Text('Тренажёр стихов')),
          ],
        ),
        actions: <Widget>[
          PopupMenuButton<_HubMenuAction>(
            key: const Key('memory_hub_menu'),
            tooltip: 'Меню тренажёра',
            onSelected: (action) {
              if (action == _HubMenuAction.resetProgress) {
                _confirmResetProgress();
              }
            },
            itemBuilder: (context) => const <PopupMenuEntry<_HubMenuAction>>[
              PopupMenuItem<_HubMenuAction>(
                key: Key('memory_reset_progress'),
                value: _HubMenuAction.resetProgress,
                child: Text('Сбросить прогресс'),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: ResponsiveContainer(
          maxWidth: 820,
          child: ValueListenableBuilder<MemorizationHubState>(
            valueListenable: _hubNotifier,
            builder: (context, state, _) {
              if (state.isLoading) {
                return DelayedLoading(
                  semanticLabel: 'Загрузка тренажёра',
                  builder: (context) => _MemorizationHubSkeleton(
                    key: const Key('memory_hub_skeleton'),
                    theme: theme,
                  ),
                );
              }

              if (state.errorMessage != null) {
                return EmptyStateView(
                  icon: Icons.cloud_off_rounded,
                  title: 'Тренажёр не загрузился',
                  message: 'Не удалось прочитать сохранённый прогресс. Попробуйте ещё раз.',
                  actionLabel: 'Повторить',
                  actionKey: const Key('memory_retry_button'),
                  onAction: _hubNotifier.retry,
                );
              }

              final nowMs = _nowMs();
              final overallStats = _hubNotifier.statsFor(null, nowMs);
              final selectedStats = _hubNotifier.statsFor(
                state.selectedTopic,
                nowMs,
              );

              return ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.lg,
                  AppSpacing.xxl,
                ),
                children: <Widget>[
                  _buildSummaryCard(
                    overallStats,
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  if (overallStats.total == 0) ...<Widget>[
                    const SizedBox(height: 12),
                    Card(
                      key: const Key('memory_no_verses_banner'),
                      color: colorScheme.surfaceContainerHigh,
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'В списке пока нет стихов',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'В выбранном переводе не нашлось стихов для '
                              'тренажёра. Импортируйте EPUB или смените '
                              'перевод.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 16),
                            ExpressivePress(
                              pressedScale: ExpressivePress.cardScale,
                              child: widget.onOpenImport != null
                                  ? FilledButton.tonal(
                                      key: const Key('memory_import_button'),
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(48, 48),
                                      ),
                                      onPressed: _openImportAndReload,
                                      child: const Text('Импортировать EPUB'),
                                    )
                                  : OutlinedButton(
                                      key: const Key(
                                        'memory_no_verses_retry_button',
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        minimumSize: const Size(48, 48),
                                      ),
                                      onPressed: _hubNotifier.retry,
                                      child: const Text('Проверить снова'),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Режим ответа',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: HapticPress(
                          child: ChoiceChip(
                            key: const Key('memory_mode_choice'),
                            label: const Center(child: Text('Выбор из 4')),
                            selected:
                                state.mode == MemoryGameMode.multipleChoice,
                            onSelected: (_) => _hubNotifier.setMode(
                              MemoryGameMode.multipleChoice,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: HapticPress(
                          child: ChoiceChip(
                            key: const Key('memory_mode_keypad'),
                            label: const Center(child: Text('Ввод ссылки')),
                            selected: state.mode == MemoryGameMode.keypadInput,
                            onSelected: (_) => _hubNotifier.setMode(
                              MemoryGameMode.keypadInput,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ExpressivePress(
                    pressedScale: ExpressivePress.cardScale,
                    child: FilledButton.icon(
                      key: const Key('memory_start_round_button'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 52),
                      ),
                      onPressed: selectedStats.total > 0
                          ? () => _startRound(onlyMistakes: false)
                          : null,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(
                        state.selectedTopic == null
                            ? 'Начать тренировку'
                            : 'Тренировать: ${memoryTopicById(state.selectedTopic!).title}',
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
                            key: const Key('memory_mistakes_button'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: selectedStats.mistakes > 0
                                ? () => _startRound(onlyMistakes: true)
                                : null,
                            icon: const Icon(Icons.error_outline_rounded),
                            label: Text('Ошибки (${selectedStats.mistakes})'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ExpressivePress(
                          pressedScale: ExpressivePress.cardScale,
                          child: OutlinedButton.icon(
                            key: const Key('memory_truths_guide_button'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: _openTruthsGuide,
                            icon: const Icon(Icons.menu_book_rounded),
                            label: const Text('34 истины'),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Темы',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildTopicTile(
                    key: const Key('memory_topic_all'),
                    title: 'Все темы',
                    stats: overallStats,
                    selected: state.selectedTopic == null,
                    onTap: () => _hubNotifier.selectTopic(null),
                    theme: theme,
                    colorScheme: colorScheme,
                  ),
                  for (final topic in memoryTopics) ...<Widget>[
                    const SizedBox(height: 8),
                    _buildTopicTile(
                      key: Key('memory_topic_${topic.id.name}'),
                      title: topic.title,
                      stats: _hubNotifier.statsFor(topic.id, nowMs),
                      selected: state.selectedTopic == topic.id,
                      onTap: () => _hubNotifier.selectTopic(topic.id),
                      theme: theme,
                      colorScheme: colorScheme,
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCard(
    TopicProgressStats stats, {
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    final fraction = stats.total > 0 ? stats.mastered / stats.total : 0.0;

    return Card(
      key: const Key('memory_summary_card'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Изучено ${stats.mastered} из ${stats.total}',
              key: const Key('memory_overall_mastered_text'),
              style: theme.textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.w700)
                  .withTabularFigures,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: fraction),
            const SizedBox(height: 8),
            Text(
              'Пройдено: ${stats.studied} · К повторению: ${stats.due}',
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: colorScheme.onSurfaceVariant)
                  .withTabularFigures,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopicTile({
    required Key key,
    required String title,
    required TopicProgressStats stats,
    required bool selected,
    required VoidCallback onTap,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    final fraction = stats.total > 0 ? stats.mastered / stats.total : 0.0;

    return HapticPress(
      child: ExpressivePress(
        pressedScale: ExpressivePress.cardScale,
        child: Card(
          color: selected ? colorScheme.primaryContainer : null,
          child: InkWell(
            key: key,
            borderRadius: AppRadii.mediumAll,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.md,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: selected
                                  ? colorScheme.onPrimaryContainer
                                  : colorScheme.onSurface,
                            ),
                          ),
                        ),
                        Text(
                          '${stats.mastered} / ${stats.total}',
                          style: theme.textTheme.labelMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? colorScheme.onPrimaryContainer
                                    : colorScheme.onSurfaceVariant,
                              )
                              .withTabularFigures,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: fraction,
                      color: selected
                          ? colorScheme.primary
                          : colorScheme.outline,
                      backgroundColor: colorScheme.surfaceContainerHighest,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Quiet skeleton mirroring the memorization hub layout.
class _MemorizationHubSkeleton extends StatelessWidget {
  const _MemorizationHubSkeleton({super.key, required this.theme});

  final ThemeData theme;

  static const int _topicCount = 4;

  @override
  Widget build(BuildContext context) {
    final titleLargeLine = skeletonLineHeight(
      context,
      theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
    );
    final bodySmallLine = skeletonLineHeight(
      context,
      theme.textTheme.bodySmall,
    );
    final titleSmallLine = skeletonLineHeight(
      context,
      theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    );
    final titleMediumLine = skeletonLineHeight(
      context,
      theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    );
    final topicTitleLine = skeletonLineHeight(
      context,
      theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    );

    Widget lineSlot(double slotHeight, double factor) {
      final barHeight = (slotHeight * 0.55).clamp(10.0, 18.0);
      return SizedBox(
        height: slotHeight,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: factor,
            child: SkeletonBox(height: barHeight),
          ),
        ),
      );
    }

    return SkeletonShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          AppSpacing.xxl,
        ),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  lineSlot(titleLargeLine, 0.55),
                  const SizedBox(height: 8),
                  const SkeletonBox(height: 4),
                  const SizedBox(height: 8),
                  lineSlot(bodySmallLine, 0.7),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          lineSlot(titleSmallLine, 0.32),
          const SizedBox(height: 8),
          Row(
            children: const <Widget>[
              Expanded(
                child: SkeletonBox(height: 48, borderRadius: AppRadii.largeAll),
              ),
              SizedBox(width: 8),
              Expanded(
                child: SkeletonBox(height: 48, borderRadius: AppRadii.largeAll),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const SkeletonBox(height: 52, borderRadius: AppRadii.largeAll),
          const SizedBox(height: 12),
          Row(
            children: const <Widget>[
              Expanded(
                child: SkeletonBox(height: 48, borderRadius: AppRadii.largeAll),
              ),
              SizedBox(width: 12),
              Expanded(
                child: SkeletonBox(height: 48, borderRadius: AppRadii.largeAll),
              ),
            ],
          ),
          const SizedBox(height: 20),
          lineSlot(titleMediumLine, 0.24),
          const SizedBox(height: 8),
          for (var index = 0; index < _topicCount; index++) ...<Widget>[
            if (index > 0) const SizedBox(height: 8),
            Card(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(child: lineSlot(topicTitleLine, 0.42)),
                          const SizedBox(width: 12),
                          const SkeletonBox(width: 44, height: 14),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const SkeletonBox(height: 4),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
