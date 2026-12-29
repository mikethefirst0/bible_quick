import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';

/// App-wide system bar styling for edge-to-edge layouts.
///
/// The app draws behind transparent status and navigation bars. Backgrounds
/// and scrolling content may extend under the bars, while tappable UI stays
/// inside [SafeArea] or equivalent padding.
abstract final class AppSystemUi {
  /// Key of the root [AnnotatedRegion] applied by [wrap].
  static const ValueKey<String> rootRegionKey = ValueKey<String>(
    'app_system_ui_root',
  );

  /// System overlay style for [brightness]: transparent bars with icon
  /// brightness matching the active app theme.
  static SystemUiOverlayStyle overlayStyleFor(Brightness brightness) {
    final iconBrightness = brightness == Brightness.dark
        ? Brightness.light
        : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: AppPalette.transparent,
      statusBarIconBrightness: iconBrightness,
      statusBarBrightness: brightness,
      systemNavigationBarColor: AppPalette.transparent,
      systemNavigationBarDividerColor: AppPalette.transparent,
      systemNavigationBarIconBrightness: iconBrightness,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
    );
  }

  /// Enables [SystemUiMode.edgeToEdge] so the app draws under the system bars.
  static Future<void> enableEdgeToEdge() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  /// Wraps app content with a root [AnnotatedRegion] whose overlay style
  /// follows the active theme brightness.
  static Widget wrap(BuildContext context, Widget? child) {
    final brightness = Theme.of(context).brightness;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      key: rootRegionKey,
      value: overlayStyleFor(brightness),
      child: child ?? const SizedBox.shrink(),
    );
  }
}
