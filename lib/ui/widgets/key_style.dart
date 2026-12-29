import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// Tone family of a keypad key (E4).
enum AppKeyKind {
  /// Ordinary typing keys (letters, numeric digits, `:`, `-`): one quiet
  /// step lighter than the page.
  neutral,

  /// Secondary quick-jump keys (`1`–`3` in the letter keypad): a deliberate
  /// gilded secondary surface from the palette instead of the pink ink
  /// container.
  secondary,

  /// The accent action (backspace): solid ink fill with an on-ink icon, so
  /// the key and its glyph clear 3:1 against every theme.
  accent,
}

/// Shared colors and button style for the character keypads (D5, E4).
///
/// One accent per screen: neutral keys sit one step lighter than the page and
/// carry a hairline outline, secondary quick-jump digits use their own gilded
/// palette pair, the backspace action wears the solid ink accent, and the
/// primary submit button keeps its own metal fill. Keys draw no ripple: the
/// pressed look is the scale + tone from `ExpressivePress`.
abstract final class AppKeyStyle {
  /// Gap between keys: the 8 dp spacing token shared by every keypad.
  static const double gap = AppSpacing.sm;

  /// Hairline width that separates a near-page key from the page behind it.
  static const double outlineWidth = 1;

  /// State-layer tone painted over a pressed key, on top of the scale.
  static Color pressedTone(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.12);

  /// Background of a neutral key: slightly lighter than the page. Light
  /// schemes lift the key to the lowest container (white over a tinted page);
  /// dark schemes use the low container, which sits above the page tone.
  static Color neutralBackground(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? scheme.surfaceContainerLow
      : scheme.surfaceContainerLowest;

  /// Foreground of a neutral key.
  static Color neutralForeground(ColorScheme scheme) => scheme.onSurface;

  /// Background of a secondary key (quick-jump digits), from the palette.
  static Color secondaryBackground(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? AppPalette.umberKeySecondary
      : AppPalette.paperKeySecondary;

  /// Foreground of a secondary key.
  static Color secondaryForeground(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? AppPalette.onUmberKeySecondary
      : AppPalette.onPaperKeySecondary;

  /// Background of an accent key (backspace): solid ink.
  static Color accentBackground(ColorScheme scheme) => scheme.primary;

  /// Foreground of an accent key: on-ink text and icon.
  static Color accentForeground(ColorScheme scheme) => scheme.onPrimary;

  /// Hairline drawn around neutral and secondary keys.
  static Color outline(ColorScheme scheme) => scheme.outlineVariant;

  /// Background of a disabled key (Material 3 disabled container).
  static Color disabledBackground(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.12);

  /// Foreground of a disabled key (Material 3 disabled label).
  static Color disabledForeground(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.38);

  /// Shared filled-key style.
  ///
  /// [kind] selects the tone family. Disabled keys get the Material 3
  /// disabled container and label. [enableFeedback] is switched off where the
  /// key has its own long-press haptics.
  static ButtonStyle button(
    BuildContext context, {
    AppKeyKind kind = AppKeyKind.neutral,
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
      side: WidgetStatePropertyAll<BorderSide>(
        kind == AppKeyKind.accent
            ? BorderSide.none
            : BorderSide(color: outline(scheme), width: outlineWidth),
      ),
      backgroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.disabled)) {
          return disabledBackground(scheme);
        }
        return switch (kind) {
          AppKeyKind.neutral => neutralBackground(scheme),
          AppKeyKind.secondary => secondaryBackground(scheme),
          AppKeyKind.accent => accentBackground(scheme),
        };
      }),
      foregroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.disabled)) {
          return disabledForeground(scheme);
        }
        return switch (kind) {
          AppKeyKind.neutral => neutralForeground(scheme),
          AppKeyKind.secondary => secondaryForeground(scheme),
          AppKeyKind.accent => accentForeground(scheme),
        };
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
