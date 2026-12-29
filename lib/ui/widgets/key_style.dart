import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// Shared colors and button style for the character keypads (D5).
///
/// One accent per screen: neutral keys use the tonal container, accent actions
/// (book digits `1`–`3` in the letter keypad and backspace) use the ink
/// container, and the primary submit button keeps its own metal fill. Keys
/// draw no ripple: the pressed look is the scale + tone from `ExpressivePress`.
abstract final class AppKeyStyle {
  /// State-layer tone painted over a pressed key, on top of the scale.
  static Color pressedTone(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.12);

  /// Background of an accent key: ink container (book digits, backspace).
  static Color accentBackground(ColorScheme scheme) => scheme.primaryContainer;

  /// Foreground of an accent key.
  static Color accentForeground(ColorScheme scheme) =>
      scheme.onPrimaryContainer;

  /// Background of a neutral tonal key (letters, digits, `:`, `-`).
  static Color neutralBackground(ColorScheme scheme) =>
      scheme.secondaryContainer;

  /// Foreground of a neutral tonal key.
  static Color neutralForeground(ColorScheme scheme) =>
      scheme.onSecondaryContainer;

  /// Background of a disabled key (Material 3 disabled container).
  static Color disabledBackground(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.12);

  /// Foreground of a disabled key (Material 3 disabled label).
  static Color disabledForeground(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.38);

  /// Shared filled-key style.
  ///
  /// [accent] selects the ink container; otherwise the tonal neutral container
  /// is used. Disabled keys get the Material 3 disabled container and label.
  /// [enableFeedback] is switched off where the key has its own long-press
  /// haptics.
  static ButtonStyle button(
    BuildContext context, {
    bool accent = false,
    bool enableFeedback = true,
    Size minimumSize = const Size(48, 56),
    BorderRadius borderRadius = AppRadii.largeAll,
    TextStyle? textStyle,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ButtonStyle(
      minimumSize: WidgetStatePropertyAll<Size>(minimumSize),
      padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(EdgeInsets.zero),
      shape: WidgetStatePropertyAll<OutlinedBorder>(
        RoundedRectangleBorder(borderRadius: borderRadius),
      ),
      backgroundColor: WidgetStateProperty.resolveWith((
        Set<WidgetState> states,
      ) {
        if (states.contains(WidgetState.disabled)) {
          return disabledBackground(scheme);
        }
        return accent ? accentBackground(scheme) : neutralBackground(scheme);
      }),
      foregroundColor: WidgetStateProperty.resolveWith((
        Set<WidgetState> states,
      ) {
        if (states.contains(WidgetState.disabled)) {
          return disabledForeground(scheme);
        }
        return accent ? accentForeground(scheme) : neutralForeground(scheme);
      }),
      overlayColor: const WidgetStatePropertyAll<Color>(AppPalette.transparent),
      splashFactory: NoSplash.splashFactory,
      elevation: const WidgetStatePropertyAll<double>(0),
      enableFeedback: enableFeedback,
      textStyle: textStyle == null
          ? null
          : WidgetStatePropertyAll<TextStyle>(textStyle),
    );
  }
}
