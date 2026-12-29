import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../haptics.dart';
import '../tabular_figures.dart';
import '../typography.dart';
import 'expressive_press.dart';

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
              HapticPress(
                child: ExpressivePress(
                  child: IconButton(
                    key: Key('${keyPrefix}_back'),
                    tooltip: backTooltip,
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.reference(theme.textTheme.titleSmall),
                ),
              ),
              ...actions,
            ],
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.sm,
              ),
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
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.sm,
                0,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 64,
                mainAxisExtent: 48,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
              ),
              itemCount: count,
              itemBuilder: (context, i) {
                final number = i + 1;
                final isMarked = marked.contains(number);
                final isSelected = selected == number;
                return HapticPress(
                  child: ExpressivePress(
                    child: Material(
                      key: Key('${keyPrefix}_tile_$number'),
                      color: isSelected
                          ? scheme.primary
                          : scheme.surfaceContainerHigh,
                      shape: const RoundedRectangleBorder(
                        borderRadius: AppRadii.mediumAll,
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => onSelected(number),
                        onLongPress: onLongPress == null
                            ? null
                            : () {
                                AppHaptics.longPress();
                                onLongPress!(number);
                              },
                        // The long press has its own AppHaptics.longPress();
                        // Material's Feedback.forLongPress vibration would
                        // duplicate it.
                        enableFeedback: false,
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
                                style: theme.textTheme.titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: isSelected
                                          ? scheme.onPrimary
                                          : null,
                                    )
                                    .withTabularFigures,
                              ),
                            ),
                            if (isMarked)
                              Positioned(
                                top: 4,
                                right: 4,
                                child: Container(
                                  key: Key('${keyPrefix}_mark_$number'),
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: scheme.onSurfaceVariant,
                                    shape: BoxShape.circle,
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
            ),
          ),
        ],
      ),
    );
  }
}
