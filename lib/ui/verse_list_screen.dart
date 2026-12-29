import 'package:material_ui/material_ui.dart';

import '../domain/verse_list.dart';
import 'app_theme.dart';
import 'fast_page_route.dart';
import 'haptics.dart';
import 'tabular_figures.dart';
import 'typography.dart';
import 'verse_list_notifier.dart';
import 'widgets/expressive_press.dart';
import 'widgets/app_surface_motion.dart';
import 'widgets/empty_state_view.dart';

/// Builds the reader for one list entry.
typedef VerseListReaderBuilder = Widget Function(
  BuildContext context,
  VerseListTarget target,
  Key key,
);

/// Prepared list of verses for a meeting or talk: add them beforehand, then
/// open them one after another with a single «Дальше» tap.
class VerseListScreen extends StatelessWidget {
  /// Creates a [VerseListScreen].
  const VerseListScreen({
    required this.notifier,
    required this.resolve,
    required this.readerBuilder,
    super.key,
  });

  /// The list being edited and played.
  final VerseListNotifier notifier;

  /// Maps an entry to the active translation; `null` hides a broken entry.
  final VerseListTarget? Function(VerseListItem item) resolve;

  /// Builds the reader shown while going through the list.
  final VerseListReaderBuilder readerBuilder;

  void _play(BuildContext context, int index) {
    AppHaptics.tap();
    Navigator.of(context).push<void>(
      FastPageRoute<void>(
        builder: (_) => VerseListPlayerPage(
          items: notifier.value,
          initialIndex: index,
          resolve: resolve,
          readerBuilder: readerBuilder,
        ),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context) async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Очистить список?'),
        content: const Text('Все стихи будут убраны из списка.'),
        actions: <Widget>[
          ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Отмена'),
            ),
          ),
          ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: FilledButton(
              key: const Key('verse_list_clear_confirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Очистить'),
            ),
          ),
        ],
      ),
    );
    if (ok == true) await notifier.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<List<VerseListItem>>(
      valueListenable: notifier,
      builder: (context, items, _) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Список стихов'),
            actions: <Widget>[
              if (items.isNotEmpty)
                IconButton(
                  key: const Key('verse_list_clear_button'),
                  tooltip: 'Очистить список',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(Icons.delete_sweep_rounded),
                  onPressed: () => _confirmClear(context),
                ),
            ],
          ),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(
                  child: items.isEmpty
                      ? const EmptyStateView(
                          icon: Icons.format_list_numbered_rounded,
                          title: 'Список пока пуст',
                          titleKey: Key('verse_list_empty'),
                          message:
                              'Добавьте стихи к собранию или речи — здесь '
                              'они выстроятся по порядку.',
                        )
                      : ReorderableListView.builder(
                          key: const Key('verse_list_items'),
                          buildDefaultDragHandles: false,
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          itemCount: items.length,
                          onReorderItem: notifier.move,
                          itemBuilder: (context, index) {
                            final target = resolve(items[index]);
                            return ExpressivePress(
                              key: ValueKey<String>('${items[index]}#$index'),
                              pressedScale: ExpressivePress.cardScale,
                              child: ListTile(
                                contentPadding: const EdgeInsets.only(
                                  left: AppSpacing.lg,
                                  right: AppSpacing.xs,
                                ),
                                leading: CircleAvatar(
                                  radius: 16,
                                  child: Text(
                                    '${index + 1}',
                                    style: theme
                                        .textTheme
                                        .labelLarge
                                        ?.withTabularFigures,
                                  ),
                                ),
                                title: Text(
                                  target == null
                                      ? 'Нет в этом переводе'
                                      : verseListLabel(target, fullName: true),
                                  key: Key('verse_list_item_$index'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTypography.reference(null),
                                ),
                                onTap: target == null
                                    ? null
                                    : () => _play(context, index),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    IconButton(
                                      key: Key('verse_list_remove_$index'),
                                      tooltip: 'Убрать из списка',
                                      icon: const Icon(Icons.close_rounded),
                                      onPressed: () => notifier.removeAt(index),
                                    ),
                                    ReorderableDragStartListener(
                                      index: index,
                                      child: const Padding(
                                        padding: EdgeInsets.all(AppSpacing.md),
                                        child: Icon(Icons.drag_handle_rounded),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.xs,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: ExpressivePress(
                          pressedScale: ExpressivePress.cardScale,
                          child: items.isEmpty
                              ? FilledButton.icon(
                                  key: const Key('verse_list_add_button'),
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed: () =>
                                      Navigator.of(context).pop(true),
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('Добавить'),
                                )
                              : OutlinedButton.icon(
                                  key: const Key('verse_list_add_button'),
                                  onPressed: () =>
                                      Navigator.of(context).pop(true),
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('Добавить'),
                                ),
                        ),
                      ),
                      if (items.isNotEmpty) ...<Widget>[
                        const SizedBox(width: 12),
                        Expanded(
                          child: ExpressivePress(
                            pressedScale: ExpressivePress.cardScale,
                            child: FilledButton.icon(
                              key: const Key('verse_list_start_button'),
                              onPressed: () => _play(context, 0),
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text('Начать'),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Reader with a bottom bar that walks through the prepared list.
class VerseListPlayerPage extends StatefulWidget {
  /// Creates a [VerseListPlayerPage].
  const VerseListPlayerPage({
    required this.items,
    required this.initialIndex,
    required this.resolve,
    required this.readerBuilder,
    super.key,
  });

  /// Snapshot of the list being played.
  final List<VerseListItem> items;

  /// Entry shown first.
  final int initialIndex;

  /// Maps an entry to the active translation.
  final VerseListTarget? Function(VerseListItem item) resolve;

  /// Builds the reader for the current entry.
  final VerseListReaderBuilder readerBuilder;

  @override
  State<VerseListPlayerPage> createState() => _VerseListPlayerPageState();
}

class _VerseListPlayerPageState extends State<VerseListPlayerPage> {
  late final ValueNotifier<int> _index = ValueNotifier<int>(
    widget.initialIndex.clamp(0, widget.items.length - 1),
  );

  @override
  void dispose() {
    _index.dispose();
    super.dispose();
  }

  void _go(int index) {
    AppHaptics.selection();
    _index.value = index;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ValueListenableBuilder<int>(
      valueListenable: _index,
      builder: (context, index, _) {
        final total = widget.items.length;
        final target = widget.resolve(widget.items[index]);
        final isLast = index == total - 1;
        final next = isLast ? null : widget.resolve(widget.items[index + 1]);
        return Scaffold(
          body: target == null
              ? const Center(child: Text('Этого места нет в текущем переводе'))
              : widget.readerBuilder(context, target, ValueKey<int>(index)),
          bottomNavigationBar: Material(
            color: scheme.surfaceContainerHigh,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xs,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: <Widget>[
                    ExpressivePress(
                      pressedScale: ExpressivePress.cardScale,
                      child: IconButton(
                        key: const Key('verse_list_prev_button'),
                        tooltip: 'Предыдущий стих списка',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onPressed: index == 0 ? null : () => _go(index - 1),
                        icon: const Icon(Icons.chevron_left_rounded),
                      ),
                    ),
                    Text(
                      '${index + 1} из $total',
                      key: const Key('verse_list_position'),
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant)
                          .withTabularFigures,
                    ),
                    const SizedBox(width: 12),
                    // The button takes the rest of the row; a long book
                    // name is cut with an ellipsis instead of overflowing.
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        // Without it the bar grows to the whole screen.
                        heightFactor: 1,
                        child: ExpressivePress(
                          pressedScale: ExpressivePress.cardScale,
                          child: FilledButton(
                            key: const Key('verse_list_next_button'),
                            onPressed: isLast
                                ? () => Navigator.of(context).pop()
                                : () => _go(index + 1),
                            child: Text(
                              isLast
                                  ? 'Готово'
                                  : next == null
                                  ? 'Дальше'
                                  : 'Дальше: ${verseListLabel(next)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
