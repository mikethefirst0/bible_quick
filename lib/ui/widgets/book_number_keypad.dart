import 'package:material_ui/material_ui.dart';

import '../../domain/book_number_input.dart';
import '../../domain/models/book.dart';
import '../app_theme.dart';
import '../haptics.dart';
import '../motion.dart';
import '../tabular_figures.dart';
import 'expressive_press.dart';
import 'key_preview.dart';
import 'key_style.dart';

/// Numeric keypad for the advanced «ввод по номеру книги» mode.
///
/// Digits form the canonical book number; once it is unambiguous (e.g. «7»,
/// «19», «66») the book is chosen automatically, otherwise «Далее» confirms.
class BookNumberKeypad extends StatelessWidget {
  /// Creates a [BookNumberKeypad].
  const BookNumberKeypad({
    required this.buffer,
    required this.books,
    required this.onDigit,
    required this.onBackspace,
    required this.onConfirm,
    super.key,
  });

  /// Digits typed so far.
  final String buffer;

  /// Localized catalog (index = id - 1 is not assumed).
  final List<Book> books;

  /// Digit tap.
  final ValueChanged<int> onDigit;

  /// Removes the last digit.
  final VoidCallback onBackspace;

  /// Confirms an ambiguous prefix such as «1» (Бытие).
  final VoidCallback onConfirm;

  Book? _bookFor(int? number) {
    if (number == null) return null;
    for (final b in books) {
      if (b.id == number) return b;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tone = AppKeyStyle.pressedTone(scheme);
    final shadow = AppKeyStyle.pressedShadow(scheme);
    final allowed = BookNumberInput.allowedDigits(buffer);
    final book = _bookFor(BookNumberInput.bookNumber(buffer));

    Widget key(int digit) {
      final enabled = allowed.contains(digit);
      return Expanded(
        child: HapticPress(
          enabled: enabled,
          child: KeyPreview(
            enabled: enabled,
            label: '$digit',
            child: ExpressivePress(
              enabled: enabled,
              pressedTone: tone,
              pressedShadow: shadow,
              toneBorderRadius: AppRadii.largeAll,
              child: SizedBox(
                height: 56,
                child: FilledButton(
                  key: Key('book_num_key_$digit'),
                  onPressed: enabled ? () => onDigit(digit) : null,
                  style: AppKeyStyle.button(
                    context,
                    minimumSize: const Size(48, 56),
                    textStyle: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w600)
                        .withTabularFigures,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('$digit', semanticsLabel: 'Цифра $digit'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget row(List<int> digits) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: <Widget>[
          for (var i = 0; i < digits.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: AppKeyStyle.gap),
            key(digits[i]),
          ],
        ],
      ),
    );

    return Column(
      key: const Key('book_number_keypad'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AnimatedSwitcher(
          duration: AppMotion.fastEffectsDuration,
          switchInCurve: AppMotion.fastEffectsCurve,
          switchOutCurve: AppMotion.fastEffectsCurve,
          child: Padding(
            key: ValueKey<String>(buffer),
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            // Live region: TalkBack announces the preview after every digit.
            child: Semantics(
              liveRegion: true,
              child: Text(
                buffer.isEmpty
                    ? 'Номер книги: 1 — Бытие … 66 — Откровение'
                    : '№ $buffer · ${book?.name ?? '—'}',
                key: const Key('book_number_preview'),
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: buffer.isEmpty
                      ? scheme.onSurfaceVariant
                      : scheme.onSurface,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        row(const <int>[1, 2, 3]),
        row(const <int>[4, 5, 6]),
        row(const <int>[7, 8, 9]),
        Row(
          children: <Widget>[
            Expanded(
              child: HapticPress(
                enabled: buffer.isNotEmpty,
                child: KeyPreview(
                  enabled: buffer.isNotEmpty,
                  label: 'Стереть',
                  child: ExpressivePress(
                    enabled: buffer.isNotEmpty,
                    pressedTone: tone,
                    pressedShadow: shadow,
                    toneBorderRadius: AppRadii.largeAll,
                    child: SizedBox(
                      height: 56,
                      child: FilledButton(
                        key: const Key('book_num_backspace'),
                        onPressed: buffer.isEmpty ? null : onBackspace,
                        style: AppKeyStyle.button(
                          context,
                          kind: AppKeyKind.action,
                          minimumSize: const Size(48, 56),
                        ),
                        child: const Icon(
                          Icons.backspace_rounded,
                          size: 24,
                          semanticLabel: 'Стереть',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppKeyStyle.gap),
            key(0),
            const SizedBox(width: AppKeyStyle.gap),
            Expanded(
              child: HapticPress(
                kind: HapticKind.tap,
                enabled: book != null,
                child: KeyPreview(
                  enabled: book != null,
                  label: 'Далее',
                  child: ExpressivePress(
                    enabled: book != null,
                    pressedTone: tone,
                    toneBorderRadius: AppRadii.largeAll,
                    child: SizedBox(
                      height: 56,
                      child: FilledButton(
                        key: const Key('book_num_confirm'),
                        onPressed: book == null ? null : onConfirm,
                        style: FilledButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(48, 56),
                          overlayColor: AppPalette.transparent,
                          splashFactory: NoSplash.splashFactory,
                          shape: const RoundedRectangleBorder(
                            borderRadius: AppRadii.largeAll,
                          ),
                        ),
                        child: const Text('Далее'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
