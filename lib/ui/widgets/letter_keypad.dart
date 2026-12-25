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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hasPrefix = state.bookCodePrefix.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final useSixColumns =
            letters.length > _columns * 5 &&
            constraints.maxWidth >= _compactMinWidth;
        final columns = useSixColumns ? _compactColumns : _columns;
        final horizontalGap = useSixColumns ? 6.0 : 8.0;
        final verticalGap = useSixColumns ? 4.0 : 8.0;
        final keyHeight = useSixColumns ? 48.0 : 52.0;

        final rows = <List<String>>[];
        for (var i = 0; i < letters.length; i += columns) {
          final end = (i + columns).clamp(0, letters.length);
          rows.add(letters.sublist(i, end));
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
            Row(
              children: <Widget>[
                for (final d in _bookDigits) ...<Widget>[
                  Expanded(
                    child: _buildCodeButton(
                      context,
                      label: d,
                      enabled: state.allowedCodeKeys.contains(d),
                      height: keyHeight,
                    ),
                  ),
                  SizedBox(width: horizontalGap),
                ],
                Expanded(
                  flex: columns - _bookDigits.length,
                  child: SizedBox(
                    height: keyHeight,
                    child: Semantics(
                      button: true,
                      label: 'Стереть символ, удержание очищает ввод',
                      child: OutlinedButton.icon(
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
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: hasPrefix
                            ? const MetallicIcon(
                                Icons.backspace_outlined,
                                size: 20,
                                phase: 0.3,
                              )
                            : const Icon(Icons.backspace_outlined, size: 20),
                        label: const Text('Стереть'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: verticalGap),
            for (var r = 0; r < rows.length; r++) ...<Widget>[
              Row(
                children: <Widget>[
                  for (var c = 0; c < columns; c++) ...<Widget>[
                    if (c > 0) SizedBox(width: horizontalGap),
                    Expanded(
                      child: c < rows[r].length
                          ? _buildCodeButton(
                              context,
                              label: rows[r][c],
                              enabled: state.allowedCodeKeys.contains(
                                rows[r][c],
                              ),
                              height: keyHeight,
                              textStyle: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            )
                          : SizedBox(height: keyHeight),
                    ),
                  ],
                ],
              ),
              if (r + 1 < rows.length) SizedBox(height: verticalGap),
            ],
          ],
        );
      },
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
            child: enabled
                ? MetallicShimmer(
                    phase: (label.codeUnitAt(0) % 10) / 10,
                    child: Text(label),
                  )
                : Text(label),
          ),
        ),
      ),
    );
  }
}
