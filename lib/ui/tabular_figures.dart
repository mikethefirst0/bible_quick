import 'package:material_ui/material_ui.dart';

/// Typography helpers for numbers that change while the screen is visible.
extension TabularFigures on TextStyle? {
  /// Returns a copy of this style with tabular (fixed-width) figures so digits
  /// do not jitter when a counter, timer or verse number changes.
  TextStyle? get withTabularFigures {
    final style = this;
    if (style == null) return null;
    return style.copyWith(
      fontFeatures: <FontFeature>[
        const FontFeature.tabularFigures(),
        ...?style.fontFeatures,
      ],
    );
  }
}
