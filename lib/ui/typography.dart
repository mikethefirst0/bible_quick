import 'package:material_ui/material_ui.dart';

import '../domain/models/app_settings.dart';
import 'tabular_figures.dart';

/// Single typography scale of the app (D2).
///
/// Two families only: sans ([sansFamily], platform Roboto) for every UI
/// surface, and the bundled OFL serif ([serifFamily], PT Serif) for Scripture
/// text and its chapter headings. UI sizes are defined once here and reach
/// widgets through [textTheme], so screens never invent their own scale.
/// Bible references use [reference] to get tabular digits.
abstract final class AppTypography {
  /// Platform sans family used for all interface text.
  static const String sansFamily = 'Roboto';

  /// Bundled SIL OFL serif family used for Scripture text.
  static const String serifFamily = 'PT Serif';

  /// Material 3 UI scale (sp, line height as a multiplier, tracking in em).
  /// Kept aligned with `Typography.material2021` so default layout metrics do
  /// not shift; only the family is pinned to [sansFamily].
  static const TextStyle displayLarge = TextStyle(
    fontFamily: sansFamily,
    fontSize: 57,
    height: 1.12,
    fontWeight: FontWeight.w400,
    letterSpacing: -0.25,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle displayMedium = TextStyle(
    fontFamily: sansFamily,
    fontSize: 45,
    height: 1.16,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle displaySmall = TextStyle(
    fontFamily: sansFamily,
    fontSize: 36,
    height: 1.22,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle headlineLarge = TextStyle(
    fontFamily: sansFamily,
    fontSize: 32,
    height: 1.25,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle headlineMedium = TextStyle(
    fontFamily: sansFamily,
    fontSize: 28,
    height: 1.29,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle headlineSmall = TextStyle(
    fontFamily: sansFamily,
    fontSize: 24,
    height: 1.33,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle titleLarge = TextStyle(
    fontFamily: sansFamily,
    fontSize: 22,
    height: 1.27,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle titleMedium = TextStyle(
    fontFamily: sansFamily,
    fontSize: 16,
    height: 1.5,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.15,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle titleSmall = TextStyle(
    fontFamily: sansFamily,
    fontSize: 14,
    height: 1.43,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.1,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle bodyLarge = TextStyle(
    fontFamily: sansFamily,
    fontSize: 16,
    height: 1.5,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.5,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle bodyMedium = TextStyle(
    fontFamily: sansFamily,
    fontSize: 14,
    height: 1.43,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.25,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle bodySmall = TextStyle(
    fontFamily: sansFamily,
    fontSize: 12,
    height: 1.33,
    fontWeight: FontWeight.w400,
    letterSpacing: 0.4,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle labelLarge = TextStyle(
    fontFamily: sansFamily,
    fontSize: 14,
    height: 1.43,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.1,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle labelMedium = TextStyle(
    fontFamily: sansFamily,
    fontSize: 12,
    height: 1.33,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// See [displayLarge].
  static const TextStyle labelSmall = TextStyle(
    fontFamily: sansFamily,
    fontSize: 11,
    height: 1.45,
    fontWeight: FontWeight.w500,
    letterSpacing: 0.5,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// App bar title role: sans, slightly tighter than [titleLarge].
  static const TextStyle appBarTitleBase = TextStyle(
    fontFamily: sansFamily,
    fontSize: 20,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Builds the theme text theme for [scheme] from the scale above.
  static TextTheme textTheme(ColorScheme scheme) {
    final color = scheme.onSurface;
    TextStyle tint(TextStyle style) => style.copyWith(color: color);
    return TextTheme(
      displayLarge: tint(displayLarge),
      displayMedium: tint(displayMedium),
      displaySmall: tint(displaySmall),
      headlineLarge: tint(headlineLarge),
      headlineMedium: tint(headlineMedium),
      headlineSmall: tint(headlineSmall),
      titleLarge: tint(titleLarge),
      titleMedium: tint(titleMedium),
      titleSmall: tint(titleSmall),
      bodyLarge: tint(bodyLarge),
      bodyMedium: tint(bodyMedium),
      bodySmall: tint(bodySmall),
      labelLarge: tint(labelLarge),
      labelMedium: tint(labelMedium),
      labelSmall: tint(labelSmall),
    );
  }

  /// App bar title style for [color].
  static TextStyle appBarTitle(Color color) =>
      appBarTitleBase.copyWith(color: color);

  /// Resolves the stored Scripture typeface preference to a font family.
  static String readingFamily(ReaderFontFamily family) =>
      family == ReaderFontFamily.serif ? serifFamily : sansFamily;

  /// Reading measure in em: ~60–70 characters per line for serif prose
  /// (average Cyrillic glyph advance is roughly 0.5–0.55 em).
  static const double readingMeasureEm = 34.0;

  /// Width of the reader column: [preferredWidth] capped by [readingMeasureEm]
  /// at the effective font size so lines stay 60–70 characters long.
  static double readingWidth({
    required double fontSize,
    required double preferredWidth,
    TextScaler textScaler = TextScaler.noScaling,
  }) {
    final measure = textScaler.scale(fontSize) * readingMeasureEm;
    return measure < preferredWidth ? measure : preferredWidth;
  }

  /// Scripture body style sized by reader settings.
  static TextStyle verse({
    required ReaderFontFamily family,
    required double fontSize,
    required double lineHeight,
    Color? color,
  }) => TextStyle(
    fontFamily: readingFamily(family),
    fontSize: fontSize,
    height: lineHeight,
    fontWeight: FontWeight.w400,
    color: color,
    leadingDistribution: TextLeadingDistribution.even,
  );

  /// Styles an existing UI style as Scripture text: bundled serif family by
  /// default, or the reader's selected typeface when [family] is passed.
  static TextStyle scripture({
    TextStyle? base,
    ReaderFontFamily family = ReaderFontFamily.serif,
    double? fontSize,
    double? height,
    Color? color,
    FontWeight? fontWeight,
    FontStyle? fontStyle,
  }) => (base ?? const TextStyle()).copyWith(
    fontFamily: readingFamily(family),
    fontSize: fontSize,
    height: height,
    color: color,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
  );

  /// Reference style (book abbreviation, `chapter:verse`): tabular digits so
  /// labels keep their width while the numbers change.
  static TextStyle reference(TextStyle? base) =>
      (base ?? const TextStyle()).withTabularFigures ?? const TextStyle();
}
