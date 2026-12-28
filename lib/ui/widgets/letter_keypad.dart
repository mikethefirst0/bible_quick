import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'expressive_press.dart';

import '../../domain/input_controller.dart';
import 'metallic_shimmer.dart';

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
  static const double _compactMinWidth = 318.0;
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
        final horizontalGap = useSixColumns ? 6.0 : 8.0;
        final verticalGap = 6.0;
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
                  child: FilledButton.icon(
                    key: const Key('confirm_book_button'),
                    onPressed: onConfirmBook == null
                        ? null
                        : () {
                            HapticFeedback.selectionClick();
                            onConfirmBook!();
                          },
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.check),
                    label: Text('Выбрать: ${state.exactBookMatch!.name}'),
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
                          ? _buildBackspace(hasPrefix, keyHeight)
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

  Widget _buildBackspace(bool hasPrefix, double keyHeight) {
    return SizedBox(
      height: keyHeight,
      child: Semantics(
        button: true,
        label: 'Стереть символ, удержание очищает ввод',
        child: OutlinedButton(
          key: const Key('code_backspace_key'),
          onPressed: hasPrefix
              ? () {
                  HapticFeedback.selectionClick();
                  onBackspace();
                }
              : null,
          onLongPress: hasPrefix && onClearAll != null
              ? () {
                  HapticFeedback.mediumImpact();
                  onClearAll!();
                }
              : null,
          style: OutlinedButton.styleFrom(
            minimumSize: Size(48, keyHeight),
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: hasPrefix
              ? const MetallicIcon(
                  Icons.backspace_outlined,
                  size: 24,
                  phase: 0.3,
                )
              : const Icon(Icons.backspace_outlined, size: 24),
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
    return ExpressivePress(
      child: SizedBox(
        height: height,
        child: Semantics(
          button: true,
          enabled: enabled,
          label: 'Клавиша кода $label',
          child: FilledButton.tonal(
            key: Key('code_key_$label'),
            onPressed: enabled
                ? () {
                    HapticFeedback.selectionClick();
                    onCharPressed(label);
                  }
                : null,
            style: FilledButton.styleFrom(
              minimumSize: Size(48, height),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              textStyle:
                  textStyle ??
                  theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            child: Text(label),
          ),
        ),
      ),
    );
  }
}
