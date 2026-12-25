import 'package:bib_go/domain/models/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every theme mode round-trips through palette + brightness', () {
    for (final mode in AppThemeMode.values) {
      expect(
        AppThemeModeParts.compose(mode.palette, mode.brightness),
        mode,
        reason: mode.name,
      );
    }
  });

  test('switching palette keeps brightness; AMOLED → dark for metals', () {
    expect(
      AppThemeModeParts.compose(ThemePalette.gold, ThemeBrightness.system),
      AppThemeMode.goldSystem,
    );
    expect(
      AppThemeModeParts.compose(ThemePalette.silver, ThemeBrightness.amoled),
      AppThemeMode.silverDark,
    );
    expect(AppThemeModeParts.brightnessesFor(ThemePalette.gold).length, 3);
  });

  test('shimmerAnimations defaults off and persists', () {
    expect(const AppSettings().shimmerAnimations, isFalse);
    final s = const AppSettings().copyWith(shimmerAnimations: true);
    expect(
      AppSettings.fromKeyValueMap(s.toKeyValueMap()).shimmerAnimations,
      isTrue,
    );
  });
}
