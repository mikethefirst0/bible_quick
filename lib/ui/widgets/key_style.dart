import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';

/// Tone family of a keypad key (E4, G4).
enum AppKeyKind {
  /// Ordinary typing keys (letters, numeric digits, `:`, `-`): one quiet
  /// step lighter than the page.
  neutral,

  /// Secondary quick-jump keys (`1`–`3` in the letter keypad): the calm
  /// deeper step of the same tonal ladder, without the old saturated gilded
  /// fill.
  secondary,

  /// The delete action (backspace): the same tonal family — the deeper step
  /// while enabled, a quiet typing-key tone with a muted but legible icon
  /// while disabled.
  action,
}

/// Shared colors and button style for the character keypads (D5, E4, G4).
///
/// One accent per screen: keys are borderless tonal shapes on the three-level
/// surface ladder — neutral keys sit one step lighter than the page, while
/// the quick-jump digits and an enabled backspace use the deeper control step
/// — and the primary submit button keeps its own metal fill. Keys draw no
/// ripple and no resting shadow: the pressed look is the scale + tone from
/// `ExpressivePress` plus a soft shadow that appears only while pressed.
abstract final class AppKeyStyle {
  /// Gap between keys: the 8 dp spacing token shared by every keypad.
  static const double gap = AppSpacing.sm;

  /// State-layer tone painted over a pressed key, on top of the scale.
  static Color pressedTone(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.12);

  /// Soft shadow painted under a key only while it is pressed (G4); resting
  /// keys stay flat tonal shapes.
  static List<BoxShadow> pressedShadow(ColorScheme scheme) => <BoxShadow>[
    BoxShadow(
      color: scheme.shadow.withValues(alpha: 0.20),
      blurRadius: 8,
      offset: const Offset(0, 2),
    ),
  ];

  /// Background of a neutral key: slightly lighter than the page. Light
  /// schemes lift the key to the lowest container (white over a tinted page);
  /// dark schemes use the low container, which sits above the page tone.
  static Color neutralBackground(ColorScheme scheme) =>
      scheme.brightness == Brightness.dark
      ? scheme.surfaceContainerLow
      : scheme.surfaceContainerLowest;

  /// Foreground of a neutral key.
  static Color neutralForeground(ColorScheme scheme) => scheme.onSurface;

  /// Background of a secondary key (quick-jump digits): the calm deeper step
  /// of the tonal ladder (surfaceContainerHigh), quieter than the old gilded
  /// fill (G4).
  static Color secondaryBackground(ColorScheme scheme) =>
      scheme.surfaceContainerHigh;

  /// Foreground of a secondary key.
  static Color secondaryForeground(ColorScheme scheme) => scheme.onSurface;

  /// Background of an enabled action key (backspace): the deeper tonal step,
  /// in the same family as the typing keys.
  static Color actionBackground(ColorScheme scheme) =>
      scheme.surfaceContainerHigh;

  /// Foreground of an enabled action key: on-surface icon, which clears
  /// 4.5:1 on [actionBackground] in every theme.
  static Color actionForeground(ColorScheme scheme) => scheme.onSurface;

  /// Background of a disabled action key: the quiet neutral key tone, so the
  /// idle backspace stays a calm tonal key instead of a grey overlay.
  static Color actionDisabledBackground(ColorScheme scheme) =>
      neutralBackground(scheme);

  /// Foreground of a disabled action key: the muted on-surface variant, which
  /// still clears 4.5:1 on [actionDisabledBackground] in every theme (G4).
  static Color actionDisabledForeground(ColorScheme scheme) =>
      scheme.onSurfaceVariant;

  /// Background of a disabled key (Material 3 disabled container).
  static Color disabledBackground(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.12);

  /// Foreground of a disabled key (Material 3 disabled label).
  static Color disabledForeground(ColorScheme scheme) =>
      scheme.onSurface.withValues(alpha: 0.38);

  /// Shared filled-key style.
  ///
  /// [kind] selects the tone family. Keys are borderless tonal shapes (G4).
  /// Disabled keys get the Material 3 disabled container and label, except
  /// the action key (backspace), which stays in the tonal family with a
  /// legible icon. [enableFeedback] is switched off where the key has its own
  /// long-press haptics.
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
      side: const WidgetStatePropertyAll<BorderSide>(BorderSide.none),
      backgroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.disabled)) {
          return kind == AppKeyKind.action
              ? actionDisabledBackground(scheme)
              : disabledBackground(scheme);
        }
        return switch (kind) {
          AppKeyKind.neutral => neutralBackground(scheme),
          AppKeyKind.secondary => secondaryBackground(scheme),
          AppKeyKind.action => actionBackground(scheme),
        };
      }),
      foregroundColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
        if (states.contains(WidgetState.disabled)) {
          return kind == AppKeyKind.action
              ? actionDisabledForeground(scheme)
              : disabledForeground(scheme);
        }
        return switch (kind) {
          AppKeyKind.neutral => neutralForeground(scheme),
          AppKeyKind.secondary => secondaryForeground(scheme),
          AppKeyKind.action => actionForeground(scheme),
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
