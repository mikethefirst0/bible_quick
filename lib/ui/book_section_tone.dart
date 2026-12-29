import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/book_sections.dart';

/// Theme-aware tonal colours for one canonical [BookSection].
///
/// The container keeps the tonal level of the theme's control surface while
/// taking the section's hue, so light and dark themes both get calm, coloured
/// groups instead of fixed colours. [onContainer] and [accent] are guaranteed
/// to meet WCAG AA (4.5:1) against their backgrounds.
@immutable
class BookSectionTone {
  /// Creates a [BookSectionTone].
  const BookSectionTone({
    required this.container,
    required this.onContainer,
    required this.accent,
  });

  /// Background of section tiles and code badges.
  final Color container;

  /// Text and marks drawn on [container].
  final Color onContainer;

  /// Readable accent for group headers on the page surfaces.
  final Color accent;

  /// Minimum contrast ratio required for text and meaningful colour cues.
  static const double minContrast = 4.5;

  /// Derives the section tone from the active Material [scheme].
  factory BookSectionTone.fromScheme(ColorScheme scheme, BookSection section) {
    final hue = HSLColor.fromColor(section.hue).hue;
    final base = HSLColor.fromColor(scheme.surfaceContainerHigh);
    final isDark = scheme.surfaceContainerHigh.computeLuminance() < 0.35;

    final double containerLightness;
    if (isDark) {
      containerLightness = math
          .max(base.lightness, 0.24)
          .clamp(0.24, 0.42)
          .toDouble();
    } else {
      containerLightness = (base.lightness - 0.02).clamp(0.70, 0.88).toDouble();
    }
    final initialContainer = HSLColor.fromAHSL(
      1,
      hue,
      isDark ? 0.42 : 0.38,
      containerLightness,
    ).toColor();
    final onContainer = scheme.onSurface;
    final container = _tuneForText(initialContainer, onContainer);
    final accent = _readableAccent(hue, isDark, <Color>[
      scheme.surface,
      scheme.surfaceContainerLow,
      scheme.surfaceContainerHigh,
    ]);
    return BookSectionTone(
      container: container,
      onContainer: onContainer,
      accent: accent,
    );
  }

  /// Reads the tone for [section] from the nearest [Theme].
  static BookSectionTone of(BuildContext context, BookSection section) {
    return BookSectionTone.fromScheme(Theme.of(context).colorScheme, section);
  }

  /// Contrast ratio between [a] and [b] following WCAG relative luminance.
  static double contrastRatio(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  /// Moves the container lightness away from [text] until AA is reached.
  static Color _tuneForText(Color container, Color text) {
    if (contrastRatio(text, container) >= minContrast) return container;
    final hsl = HSLColor.fromColor(container);
    for (var step = 1; step <= 100; step++) {
      final delta = step / 100;
      final darker = hsl.lightness - delta;
      if (darker >= 0) {
        final candidate = hsl.withLightness(darker).toColor();
        if (contrastRatio(text, candidate) >= minContrast) return candidate;
      }
      final lighter = hsl.lightness + delta;
      if (lighter <= 1) {
        final candidate = hsl.withLightness(lighter).toColor();
        if (contrastRatio(text, candidate) >= minContrast) return candidate;
      }
    }
    return container;
  }

  /// Picks a saturated accent light enough (dark themes) or dark enough
  /// (light themes) to read on every page surface.
  static Color _readableAccent(
    double hue,
    bool isDark,
    List<Color> backgrounds,
  ) {
    bool passes(Color candidate) {
      for (final bg in backgrounds) {
        if (contrastRatio(candidate, bg) < minContrast) return false;
      }
      return true;
    }

    if (isDark) {
      for (var i = 0; i <= 40; i++) {
        final candidate = HSLColor.fromAHSL(
          1,
          hue,
          0.72,
          0.60 + i * 0.01,
        ).toColor();
        if (passes(candidate)) return candidate;
      }
      return HSLColor.fromAHSL(1, hue, 0.15, 1).toColor();
    }
    for (var i = 0; i <= 40; i++) {
      final candidate = HSLColor.fromAHSL(
        1,
        hue,
        0.72,
        0.45 - i * 0.01,
      ).toColor();
      if (passes(candidate)) return candidate;
    }
    return HSLColor.fromAHSL(1, hue, 0.15, 0).toColor();
  }
}
