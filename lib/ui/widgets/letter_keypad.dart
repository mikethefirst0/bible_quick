import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import '../haptics.dart';
import '../tabular_figures.dart';
import 'expressive_press.dart';
import 'key_preview.dart';
import 'key_style.dart';

import '../../domain/input_controller.dart';

/// Touch keypad of book-code digits (`1`, `2`, `3`), Cyrillic letters, and backspace.
class LetterKeypad extends StatelessWidget {
  /// Creates a [LetterKeypad].
  const LetterKeypad({
    required this.state,
    required this.letters,
    required this.onCharPressed,
    required this.onBackspace,
    this.onClearAll,
    this.onConfirmBook,
    super.key,
  });

  /// Current input state controlling enabled keys.
  final InputState state;

  /// Ordered Cyrillic letters available for book-code entry.
  final List<String> letters;

  /// Callback invoked when an active code key is tapped.
  final ValueChanged<String> onCharPressed;

  /// Callback invoked when backspace is tapped.
  final VoidCallback onBackspace;

  /// Callback invoked when backspace is long-pressed to clear all input.
  final VoidCallback? onClearAll;

  /// Callback invoked when confirming an ambiguous exact book match.
  final VoidCallback? onConfirmBook;

  static const int _columns = 5;
  static const int _compactColumns = 6;
  // Six columns need 6 * 48 dp keys plus 5 * 8 dp gaps to keep 48 dp targets.
  static const double _compactMinWidth = 328.0;
  static const List<String> _bookDigits = <String>['1', '2', '3'];
  static const String _backspaceCell = '\u232B';
  static const int _letterSlots = 20;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasPrefix = state.bookCodePrefix.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        // Six compact columns whenever the width allows.
        final useSixColumns = constraints.maxWidth >= _compactMinWidth;
        final columns = useSixColumns ? _compactColumns : _columns;
        const horizontalGap = AppKeyStyle.gap;
        const verticalGap = AppKeyStyle.gap;
        const keyHeight = 56.0;
        final letterStyle = theme.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
        );

        // Fixed grid of [_letterSlots] letter cells, then three tail cells,
        // then backspace in the bottom-right corner. The tail shows the book digits
        // 1-3 while nothing is typed (digits only start a code); once a prefix
        // exists it shows continuation-only letters (У, Х, Ц…) instead. With
        // 20 letters and six columns this is exactly four full rows, and no
        // key moves while typing.
        final List<String> cells;
        final overflow = letters.length > _letterSlots
            ? letters.sublist(_letterSlots)
            : const <String>[];
        if (overflow.length <= _bookDigits.length) {
          final tail = hasPrefix || overflow.isNotEmpty
              ? <String>[
                  ...overflow,
                  for (var i = overflow.length; i < _bookDigits.length; i++)
                    hasPrefix ? '' : _bookDigits[i],
                ]
              : _bookDigits;
          cells = <String>[
            for (var i = 0; i < _letterSlots; i++)
              i < letters.length ? letters[i] : '',
            ...tail,
            _backspaceCell,
          ];
        } else {
          // Larger alphabets: letters flow, fixed keys pinned at the end.
          var letterCells = letters.length;
          final remainder = (letterCells + 1 + _bookDigits.length) % columns;
          if (remainder != 0) {
            letterCells += columns - remainder;
          }
          cells = <String>[
            ...letters,
            for (var i = letters.length; i < letterCells; i++) '',
            ..._bookDigits,
            _backspaceCell,
          ];
        }
        final rows = <List<String>>[];
        for (var i = 0; i < cells.length; i += columns) {
          final end = (i + columns).clamp(0, cells.length);
          rows.add(cells.sublist(i, end));
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (state.canConfirmBook &&
                state.matchingBooks.length > 1) ...<Widget>[
              SizedBox(
                height: 48,
                child: Semantics(
                  button: true,
                  label: 'Выбрать книгу ${state.exactBookMatch!.name}',
                  child: HapticPress(
                    kind: HapticKind.tap,
                    enabled: onConfirmBook != null,
                    child: FilledButton.icon(
                      key: const Key('confirm_book_button'),
                      onPressed: onConfirmBook,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      icon: const Icon(Icons.check_rounded),
                      label: Text('Выбрать: ${state.exactBookMatch!.name}'),
                    ),
                  ),
                ),
              ),
              SizedBox(height: verticalGap),
            ],
            for (var r = 0; r < rows.length; r++) ...<Widget>[
              Row(
                children: <Widget>[
                  for (var c = 0; c < columns; c++) ...<Widget>[
                    if (c > 0) SizedBox(width: horizontalGap),
                    Expanded(
                      child: c >= rows[r].length || rows[r][c].isEmpty
                          ? const SizedBox(height: keyHeight)
                          : rows[r][c] == _backspaceCell
                          ? _buildBackspace(context, hasPrefix, keyHeight)
                          : _buildCodeButton(
                              context,
                              label: rows[r][c],
                              enabled: state.allowedCodeKeys.contains(
                                rows[r][c],
                              ),
                              height: keyHeight,
                              textStyle: letterStyle,
                            ),
                    ),
                  ],
                ],
              ),
              if (r < rows.length - 1) SizedBox(height: verticalGap),
            ],
          ],
        );
      },
    );
  }

  Widget _buildBackspace(BuildContext context, bool hasPrefix, double keyHeight) {
    final scheme = Theme.of(context).colorScheme;
    final shadow = AppKeyStyle.pressedShadow(scheme);
    final hasClearAll = onClearAll != null;
    return SizedBox(
      height: keyHeight,
      child: Semantics(
        button: true,
        label: 'Стереть символ, удержание очищает ввод',
        child: HapticPress(
          enabled: hasPrefix,
          child: KeyPreview(
            enabled: hasPrefix,
            label: hasClearAll ? 'Очистить всё' : 'Стереть',
            child: ExpressivePress(
              enabled: hasPrefix,
              pressedTone: AppKeyStyle.pressedTone(scheme),
              pressedShadow: shadow,
              toneBorderRadius: AppRadii.mediumAll,
              child: FilledButton(
                key: const Key('code_backspace_key'),
                onPressed: hasPrefix ? onBackspace : null,
                onLongPress: hasPrefix && hasClearAll
                    ? () {
                        AppHaptics.longPress();
                        onClearAll!();
                      }
                    : null,
                style: AppKeyStyle.button(
                  context,
                  kind: AppKeyKind.action,
                  // The long press has its own AppHaptics.longPress();
                  // Material's Feedback.forLongPress would duplicate it.
                  enableFeedback: false,
                  minimumSize: Size(48, keyHeight),
                  borderRadius: AppRadii.mediumAll,
                ),
                child: const Icon(Icons.backspace_rounded, size: 24),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCodeButton(
    BuildContext context, {
    required String label,
    required bool enabled,
    double height = 52,
    TextStyle? textStyle,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDigit = _bookDigits.contains(label);
    final style = isDigit
        ? theme.textTheme.titleLarge
              ?.copyWith(fontWeight: FontWeight.w700)
              .withTabularFigures
        : textStyle ??
              theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              );
    return HapticPress(
      enabled: enabled,
      child: KeyPreview(
        enabled: enabled,
        label: label,
        child: ExpressivePress(
          enabled: enabled,
          pressedTone: AppKeyStyle.pressedTone(scheme),
          pressedShadow: AppKeyStyle.pressedShadow(scheme),
          toneBorderRadius: AppRadii.mediumAll,
          child: SizedBox(
            height: height,
            child: Semantics(
              button: true,
              enabled: enabled,
              label: 'Клавиша кода $label',
              child: FilledButton(
                key: Key('code_key_$label'),
                onPressed: enabled ? () => onCharPressed(label) : null,
                style: AppKeyStyle.button(
                  context,
                  kind: isDigit ? AppKeyKind.secondary : AppKeyKind.neutral,
                  minimumSize: Size(48, height),
                  borderRadius: AppRadii.mediumAll,
                  textStyle: style,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
