import 'package:material_ui/material_ui.dart';

import 'expressive_press.dart';

import '../../domain/input_controller.dart';
import '../app_theme.dart';
import '../haptics.dart';
import '../motion.dart';
import '../tabular_figures.dart';

/// Touch numeric keypad for chapter and verse entry (`0`–`9`, `:`, `⌫`, `Открыть`),
/// supporting standard and mirrored left-handed layouts.
class NumericKeypad extends StatelessWidget {
  /// Creates a [NumericKeypad].
  const NumericKeypad({
    required this.state,
    required this.onDigitPressed,
    required this.onColonPressed,
    required this.onBackspace,
    required this.onSubmit,
    this.onClearAll,
    this.showDashKey = false,
    this.onDashPressed,
    this.leftHandedMode = false,
    this.submitLabel = 'Открыть',
    this.submitIcon = Icons.menu_book_outlined,
    super.key,
  });

  /// Current input state controlling enabled digits and actions.
  final InputState state;

  /// Callback invoked when an allowed digit is tapped.
  final ValueChanged<int> onDigitPressed;

  /// Callback invoked when `:` is tapped.
  final VoidCallback onColonPressed;

  /// Callback invoked when `⌫` is tapped.
  final VoidCallback onBackspace;

  /// Callback invoked when `Открыть` is tapped.
  final VoidCallback onSubmit;

  /// Callback invoked when `⌫` is long-pressed to clear all input.
  final VoidCallback? onClearAll;

  /// Whether to include a `-` key in the bottom row (for multi-verse quiz cards).
  final bool showDashKey;

  /// Callback invoked when `-` is tapped.
  final VoidCallback? onDashPressed;

  /// Whether to mirror columns horizontally for left-handed thumb reach.
  final bool leftHandedMode;

  /// Label displayed on the primary submit button (`num_open_key`).
  final String submitLabel;

  /// Icon displayed on the primary submit button (`num_open_key`).
  final IconData submitIcon;

  @override
  Widget build(BuildContext context) {
    final allowed = state.allowedDigits;
    final row1 = leftHandedMode ? const <int>[3, 2, 1] : const <int>[1, 2, 3];
    final row2 = leftHandedMode ? const <int>[6, 5, 4] : const <int>[4, 5, 6];
    final row3 = leftHandedMode ? const <int>[9, 8, 7] : const <int>[7, 8, 9];

    final colonButton = ExpressivePress(child: _buildColonButton(context));
    final zeroButton = HapticPress(
      enabled: allowed.contains(0),
      child: ExpressivePress(
        child: _buildDigitButton(context, 0, allowed.contains(0)),
      ),
    );
    final dashButton = showDashKey
        ? ExpressivePress(child: _buildDashButton(context))
        : null;
    final backspaceButton = ExpressivePress(
      child: _buildBackspaceButton(context),
    );

    final bottomRow = leftHandedMode
        ? <Widget>[
            Expanded(child: backspaceButton),
            if (dashButton != null) ...<Widget>[
              const SizedBox(width: 8),
              Expanded(child: dashButton),
            ],
            const SizedBox(width: 8),
            Expanded(child: zeroButton),
            const SizedBox(width: 8),
            Expanded(child: colonButton),
          ]
        : <Widget>[
            Expanded(child: colonButton),
            const SizedBox(width: 8),
            Expanded(child: zeroButton),
            if (dashButton != null) ...<Widget>[
              const SizedBox(width: 8),
              Expanded(child: dashButton),
            ],
            const SizedBox(width: 8),
            Expanded(child: backspaceButton),
          ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _digitRow(context, row1, allowed),
        const SizedBox(height: 8),
        _digitRow(context, row2, allowed),
        const SizedBox(height: 8),
        _digitRow(context, row3, allowed),
        const SizedBox(height: 8),
        Row(children: bottomRow),
        const SizedBox(height: 12),
        SizedBox(
          height: 56,
          child: Semantics(
            button: true,
            enabled: state.canSubmit,
            label: submitLabel,
            child: _MetalButtonFrame(
              enabled: state.canSubmit,
              child: HapticPress(
                kind: HapticKind.tap,
                enabled: state.canSubmit,
                child: ExpressivePress(
                  pressedScale: ExpressivePress.cardScale,
                  child: FilledButton.icon(
                    key: const Key('num_open_key'),
                    onPressed: state.canSubmit ? onSubmit : null,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 56),
                      backgroundColor: state.canSubmit
                          ? Colors.transparent
                          : null,
                      foregroundColor: state.canSubmit
                          ? _MetalButtonFrame.foregroundFor(context)
                          : null,
                      shadowColor: Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadii.largeAll,
                      ),
                      textStyle: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    icon: Icon(submitIcon),
                    label: Text(submitLabel),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildColonButton(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Semantics(
        button: true,
        enabled: state.canEnterColon,
        label: 'Двоеточие, переход к стиху',
        child: HapticPress(
          enabled: state.canEnterColon,
          child: FilledButton.tonal(
            key: const Key('num_colon_key'),
            onPressed: state.canEnterColon ? onColonPressed : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 56),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: AppRadii.largeAll,
              ),
              textStyle: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            child: const Text(':'),
          ),
        ),
      ),
    );
  }

  Widget _buildDashButton(BuildContext context) {
    final enabled = state.canEnterDash && onDashPressed != null;
    return SizedBox(
      height: 56,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: 'Дефис, диапазон стихов',
        child: HapticPress(
          enabled: enabled,
          child: FilledButton.tonal(
            key: const Key('num_dash_key'),
            onPressed: enabled ? onDashPressed : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 56),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: AppRadii.largeAll,
              ),
              textStyle: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            child: const Text('-'),
          ),
        ),
      ),
    );
  }

  Widget _buildBackspaceButton(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Semantics(
        button: true,
        label: 'Стереть, долгое нажатие очищает всё',
        child: HapticPress(
          child: OutlinedButton(
            key: const Key('num_backspace_key'),
            onPressed: onBackspace,
            onLongPress: onClearAll != null
                ? () {
                    AppHaptics.longPress();
                    onClearAll!();
                  }
                : null,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 56),
              padding: EdgeInsets.zero,
              // The long press has its own AppHaptics.longPress(); Material's
              // Feedback.forLongPress vibration would duplicate it.
              enableFeedback: false,
              shape: RoundedRectangleBorder(
                borderRadius: AppRadii.largeAll,
              ),
            ),
            child: const Icon(Icons.backspace_outlined, size: 22),
          ),
        ),
      ),
    );
  }

  Widget _digitRow(BuildContext context, List<int> digits, Set<int> allowed) {
    return Row(
      children: <Widget>[
        for (var i = 0; i < digits.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: HapticPress(
              enabled: allowed.contains(digits[i]),
              child: ExpressivePress(
                child: _buildDigitButton(
                  context,
                  digits[i],
                  allowed.contains(digits[i]),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDigitButton(BuildContext context, int digit, bool enabled) {
    return SizedBox(
      height: 56,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: 'Цифра $digit',
        child: FilledButton.tonal(
          key: Key('num_key_$digit'),
          onPressed: enabled ? () => onDigitPressed(digit) : null,
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 56),
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadii.largeAll,
            ),
            textStyle: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w600)
                .withTabularFigures,
          ),
          child: Text('$digit'),
        ),
      ),
    );
  }
}

/// Polished-metal gradient backdrop for the primary submit button.
class _MetalButtonFrame extends StatelessWidget {
  const _MetalButtonFrame({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  static MetalPalette _metal(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<MetalPalette>() ??
        MetalPalette.fromScheme(theme.colorScheme);
  }

  /// Readable label color on top of the metal gradient.
  static Color foregroundFor(BuildContext context) {
    final mid = _metal(context).colors[2];
    return mid.computeLuminance() > 0.45
        ? const Color(0xFF231A06)
        : Colors.white;
  }

  @override
  Widget build(BuildContext context) {
    if (!enabled) {
      return child;
    }
    final c = _metal(context).colors;
    return AnimatedContainer(
      duration: AppMotion.defaultEffectsDuration,
      curve: AppMotion.defaultEffectsCurve,
      decoration: BoxDecoration(
        borderRadius: AppRadii.largeAll,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[c[1], c[2], c[3]],
        ),
      ),
      child: child,
    );
  }
}
