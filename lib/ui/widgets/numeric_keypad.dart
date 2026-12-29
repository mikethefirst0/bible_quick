import 'package:material_ui/material_ui.dart';

import 'expressive_press.dart';
import 'key_preview.dart';
import 'key_style.dart';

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
    this.submitIcon = Icons.menu_book_rounded,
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

    final scheme = Theme.of(context).colorScheme;
    final tone = AppKeyStyle.pressedTone(scheme);
    final shadow = AppKeyStyle.pressedShadow(scheme);
    final dashEnabled = state.canEnterDash && onDashPressed != null;
    final zeroEnabled = allowed.contains(0);
    final colonButton = KeyPreview(
      enabled: state.canEnterColon,
      label: ':',
      child: ExpressivePress(
        enabled: state.canEnterColon,
        pressedTone: tone,
        pressedShadow: shadow,
        toneBorderRadius: AppRadii.largeAll,
        child: _buildColonButton(context),
      ),
    );
    final zeroButton = _digitKey(context, 0, zeroEnabled, tone, shadow);
    final dashButton = showDashKey
        ? KeyPreview(
            enabled: dashEnabled,
            label: '-',
            child: ExpressivePress(
              enabled: dashEnabled,
              pressedTone: tone,
              pressedShadow: shadow,
              toneBorderRadius: AppRadii.largeAll,
              child: _buildDashButton(context),
            ),
          )
        : null;
    final backspaceButton = KeyPreview(
      label: onClearAll != null ? 'Очистить всё' : 'Стереть',
      child: ExpressivePress(
        pressedTone: tone,
        pressedShadow: shadow,
        toneBorderRadius: AppRadii.largeAll,
        child: _buildBackspaceButton(context),
      ),
    );

    final bottomRow = leftHandedMode
        ? <Widget>[
            Expanded(child: backspaceButton),
            if (dashButton != null) ...<Widget>[
              const SizedBox(width: AppKeyStyle.gap),
              Expanded(child: dashButton),
            ],
            const SizedBox(width: AppKeyStyle.gap),
            Expanded(child: zeroButton),
            const SizedBox(width: AppKeyStyle.gap),
            Expanded(child: colonButton),
          ]
        : <Widget>[
            Expanded(child: colonButton),
            const SizedBox(width: AppKeyStyle.gap),
            Expanded(child: zeroButton),
            if (dashButton != null) ...<Widget>[
              const SizedBox(width: AppKeyStyle.gap),
              Expanded(child: dashButton),
            ],
            const SizedBox(width: AppKeyStyle.gap),
            Expanded(child: backspaceButton),
          ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _digitRow(context, row1, allowed),
        const SizedBox(height: AppKeyStyle.gap),
        _digitRow(context, row2, allowed),
        const SizedBox(height: AppKeyStyle.gap),
        _digitRow(context, row3, allowed),
        const SizedBox(height: AppKeyStyle.gap),
        Row(children: bottomRow),
        const SizedBox(height: AppKeyStyle.gap),
        SizedBox(
          height: 56,
          child: Semantics(
            button: true,
            enabled: state.canSubmit,
            label: submitLabel,
            child: _MetalButtonFrame(
              enabled: state.canSubmit,
              child: KeyPreview(
                enabled: state.canSubmit,
                label: submitLabel,
                child: HapticPress(
                  kind: HapticKind.tap,
                  enabled: state.canSubmit,
                  child: ExpressivePress(
                    enabled: state.canSubmit,
                    pressedScale: ExpressivePress.cardScale,
                    pressedTone: tone,
                    toneBorderRadius: AppRadii.largeAll,
                    child: FilledButton.icon(
                      key: const Key('num_open_key'),
                      onPressed: state.canSubmit ? onSubmit : null,
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 56),
                        backgroundColor: state.canSubmit
                            ? AppPalette.transparent
                            : null,
                        foregroundColor: state.canSubmit
                            ? _MetalButtonFrame.foregroundFor(context)
                            : null,
                        overlayColor: AppPalette.transparent,
                        splashFactory: NoSplash.splashFactory,
                        shadowColor: AppPalette.transparent,
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadii.largeAll,
                        ),
                        textStyle: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      icon: Icon(submitIcon),
                      label: Text(submitLabel),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _digitKey(
    BuildContext context,
    int digit,
    bool enabled,
    Color tone,
    List<BoxShadow> shadow,
  ) {
    return HapticPress(
      enabled: enabled,
      child: KeyPreview(
        enabled: enabled,
        label: '$digit',
        child: ExpressivePress(
          enabled: enabled,
          pressedTone: tone,
          pressedShadow: shadow,
          toneBorderRadius: AppRadii.largeAll,
          child: _buildDigitButton(context, digit, enabled),
        ),
      ),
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
          child: FilledButton(
            key: const Key('num_colon_key'),
            onPressed: state.canEnterColon ? onColonPressed : null,
            style: AppKeyStyle.button(
              context,
              minimumSize: const Size(48, 56),
              textStyle: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(':'),
            ),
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
          child: FilledButton(
            key: const Key('num_dash_key'),
            onPressed: enabled ? onDashPressed : null,
            style: AppKeyStyle.button(
              context,
              minimumSize: const Size(48, 56),
              textStyle: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('-'),
            ),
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
          child: FilledButton(
            key: const Key('num_backspace_key'),
            onPressed: onBackspace,
            onLongPress: onClearAll != null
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
              minimumSize: const Size(48, 56),
            ),
            child: const Icon(Icons.backspace_rounded, size: 24),
          ),
        ),
      ),
    );
  }

  Widget _digitRow(BuildContext context, List<int> digits, Set<int> allowed) {
    final scheme = Theme.of(context).colorScheme;
    final tone = AppKeyStyle.pressedTone(scheme);
    final shadow = AppKeyStyle.pressedShadow(scheme);
    return Row(
      children: <Widget>[
        for (var i = 0; i < digits.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(width: AppKeyStyle.gap),
          Expanded(
            child: _digitKey(
              context,
              digits[i],
              allowed.contains(digits[i]),
              tone,
              shadow,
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
        child: FilledButton(
          key: Key('num_key_$digit'),
          onPressed: enabled ? () => onDigitPressed(digit) : null,
          style: AppKeyStyle.button(
            context,
            minimumSize: const Size(48, 56),
            textStyle: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w600)
                .withTabularFigures,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('$digit'),
          ),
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
        ? AppPalette.onLightMetal
        : AppPalette.white;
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
