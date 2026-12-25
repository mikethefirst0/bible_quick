import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Grid of numbered tiles used in «выбор книги из списка» mode to pick a
/// chapter or a verse with one tap instead of typing digits.
class NumberGridKeypad extends StatelessWidget {
  /// Creates a [NumberGridKeypad].
  const NumberGridKeypad({
    required this.keyPrefix,
    required this.title,
    required this.itemLabel,
    required this.count,
    required this.hue,
    required this.onSelected,
    required this.onBack,
    required this.backTooltip,
    this.onLongPress,
    this.hint,
    this.actions = const <Widget>[],
    this.marked = const <int>{},
    this.selected,
    super.key,
  });

  /// Prefix of widget keys: `<prefix>_keypad`, `<prefix>_tile_<n>`,
  /// `<prefix>_back`.
  final String keyPrefix;

  /// Header text, e.g. «Бт · глава».
  final String title;

  /// Accessibility noun for a tile, e.g. «Глава» or «Стих».
  final String itemLabel;

  /// Number of tiles (`1..count`).
  final int count;

  /// Section accent blended into the tile background.
  final Color hue;

  /// Called with the tapped number (1-based).
  final ValueChanged<int> onSelected;

  /// Optional long-press action for a tile.
  final ValueChanged<int>? onLongPress;

  /// Optional one-line tip under the header (e.g. the long-press gesture).
  final String? hint;

  /// Returns to the previous step.
  final VoidCallback onBack;

  /// Tooltip of the back arrow.
  final String backTooltip;

  /// Extra header buttons shown on the right.
  final List<Widget> actions;

  /// Numbers that get a small «recently opened» dot.
  final Set<int> marked;

  /// Number drawn as the chosen start of a range, if any.
  final int? selected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => _buildGrid(
        context,
        // Fill the space the parent offers; inside an unbounded scroll view
        // fall back to half of the screen.
        box.maxHeight.isFinite
            ? box.maxHeight
            : MediaQuery.sizeOf(context).height * 0.5,
      ),
    );
  }

  Widget _buildGrid(BuildContext context, double maxHeight) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ConstrainedBox(
      key: Key('${keyPrefix}_keypad'),
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                key: Key('${keyPrefix}_back'),
                tooltip: backTooltip,
                onPressed: () {
                  HapticFeedback.selectionClick();
                  onBack();
                },
                icon: const Icon(Icons.arrow_back),
              ),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              ...actions,
            ],
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Text(
                hint!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          Flexible(
            child: GridView.builder(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 64,
                mainAxisExtent: 48,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              itemCount: count,
              itemBuilder: (context, i) {
                final number = i + 1;
                final isMarked = marked.contains(number);
                final isSelected = selected == number;
                return Material(
                  key: Key('${keyPrefix}_tile_$number'),
                  color: isSelected
                      ? scheme.primary
                      : Color.alphaBlend(
                          hue.withValues(alpha: 0.14),
                          scheme.surfaceContainerHigh,
                        ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onSelected(number);
                    },
                    onLongPress: onLongPress == null
                        ? null
                        : () {
                            HapticFeedback.mediumImpact();
                            onLongPress!(number);
                          },
                    child: Stack(
                      children: <Widget>[
                        Center(
                          child: Text(
                            '$number',
                            semanticsLabel: isSelected
                                ? '$itemLabel $number, начало диапазона'
                                : isMarked
                                ? '$itemLabel $number, недавно открывали'
                                : '$itemLabel $number',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: isSelected ? scheme.onPrimary : null,
                            ),
                          ),
                        ),
                        if (isMarked)
                          Positioned(
                            top: 5,
                            right: 5,
                            child: Container(
                              key: Key('${keyPrefix}_mark_$number'),
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: scheme.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
