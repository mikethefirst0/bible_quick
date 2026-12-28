import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models/app_settings.dart';
import 'app_page_transition.dart';
import 'system_ui.dart';

/// Gradient stops describing a polished metal surface used by
/// selected states, the primary action, and the current verse.
@immutable
class MetalPalette extends ThemeExtension<MetalPalette> {
  /// Creates a [MetalPalette].
  const MetalPalette({required this.colors, required this.glint});

  /// Base metal gradient, dark -> light -> dark.
  final List<Color> colors;

  /// Specular highlight color of the moving glint.
  final Color glint;

  /// Warm polished gold.
  static const MetalPalette gold = MetalPalette(
    colors: <Color>[
      Color(0xFF7A5310),
      Color(0xFFC9962B),
      Color(0xFFF6DE8D),
      Color(0xFFB8862A),
      Color(0xFF6E4A0E),
    ],
    glint: Color(0xFFFFF7D6),
  );

  /// Cool polished silver.
  static const MetalPalette silver = MetalPalette(
    colors: <Color>[
      Color(0xFF5E6670),
      Color(0xFF9EA7B1),
      Color(0xFFEFF3F7),
      Color(0xFF9199A3),
      Color(0xFF4F565E),
    ],
    glint: Color(0xFFFFFFFF),
  );

  /// Metal tinted from a [ColorScheme] for non-metal themes.
  factory MetalPalette.fromScheme(ColorScheme scheme) {
    final dark = Color.lerp(scheme.primary, Colors.black, 0.35)!;
    final light = Color.lerp(scheme.primary, Colors.white, 0.6)!;
    return MetalPalette(
      colors: <Color>[dark, scheme.primary, light, scheme.primary, dark],
      glint: Colors.white,
    );
  }

  @override
  MetalPalette copyWith({List<Color>? colors, Color? glint}) =>
      MetalPalette(colors: colors ?? this.colors, glint: glint ?? this.glint);

  @override
  MetalPalette lerp(ThemeExtension<MetalPalette>? other, double t) {
    if (other is! MetalPalette || other.colors.length != colors.length) {
      return this;
    }
    return MetalPalette(
      colors: <Color>[
        for (var i = 0; i < colors.length; i++)
          Color.lerp(colors[i], other.colors[i], t)!,
      ],
      glint: Color.lerp(glint, other.glint, t)!,
    );
  }
}

/// Shared corner-radius scale for quiet chrome.
abstract final class AppRadii {
  static const double small = 8;
  static const double medium = 12;
  static const double large = 16;
  static const double extraLarge = 20;
  static const double sheet = 28;

  static const BorderRadius smallAll = BorderRadius.all(Radius.circular(small));
  static const BorderRadius mediumAll = BorderRadius.all(
    Radius.circular(medium),
  );
  static const BorderRadius largeAll = BorderRadius.all(
    Radius.circular(large),
  );
  static const BorderRadius extraLargeAll = BorderRadius.all(
    Radius.circular(extraLarge),
  );
  static const BorderRadius sheetAll = BorderRadius.all(
    Radius.circular(sheet),
  );
  static const BorderRadius sheetTop = BorderRadius.vertical(
    top: Radius.circular(sheet),
  );
}

/// Material 3 themes: Light, Dark, AMOLED, Gold and Silver.
abstract final class AppTheme {
  static const Color _seedColor = Colors.indigo;

  static ThemeData _build(
    ColorScheme scheme, {
    MetalPalette? metal,
    Color? scaffold,
  }) {
    const radius = AppRadii.largeAll;
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: scaffold ?? scheme.surface,
      canvasColor: scaffold ?? scheme.surface,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      extensions: <ThemeExtension<dynamic>>[
        metal ?? MetalPalette.fromScheme(scheme),
      ],
      appBarTheme: AppBarTheme(
        backgroundColor: scaffold ?? scheme.surface,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: AppSystemUi.overlayStyleFor(scheme.brightness),
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Roboto',
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: radius),
        clipBehavior: Clip.antiAlias,
      ),
      chipTheme: ChipThemeData(
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.largeAll),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: radius),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        showDragHandle: true,
        backgroundColor: scheme.surfaceContainerLow,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.sheetTop),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      pageTransitionsTheme: appPageTransitionsTheme,
    );
  }

  /// Light Material 3 theme using clean Cyrillic-friendly typography.
  static ThemeData lightTheme() => _build(
    ColorScheme.fromSeed(seedColor: _seedColor, brightness: Brightness.light),
  );

  /// Standard dark Material 3 theme.
  static ThemeData darkTheme() => _build(
    ColorScheme.fromSeed(seedColor: _seedColor, brightness: Brightness.dark),
  );

  /// Pure black (`#000000`) AMOLED dark theme for OLED power savings.
  static ThemeData amoledTheme() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: _seedColor,
          brightness: Brightness.dark,
        ).copyWith(
          surface: Colors.black,
          surfaceContainerLowest: Colors.black,
          surfaceContainerLow: const Color(0xFF0A0A0A),
          surfaceContainer: const Color(0xFF121212),
          surfaceContainerHigh: const Color(0xFF181818),
          surfaceContainerHighest: const Color(0xFF202020),
        );
    return _build(scheme, scaffold: Colors.black).copyWith(
      bottomAppBarTheme: const BottomAppBarThemeData(
        color: Colors.black,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: const Color(0xFF121212),
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.largeAll),
      ),
    );
  }

  /// Light "gilded edition" theme: warm parchment with gold accents.
  static ThemeData goldLightTheme() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFFB8862A),
          brightness: Brightness.light,
        ).copyWith(
          primary: const Color(0xFF8A6116),
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFFF6E3B4),
          onPrimaryContainer: const Color(0xFF3A2804),
          secondary: const Color(0xFF7A6545),
          secondaryContainer: const Color(0xFFF1E4CA),
          onSecondaryContainer: const Color(0xFF2E2310),
          tertiary: const Color(0xFF9C6B00),
          tertiaryContainer: const Color(0xFFFFE6A6),
          onTertiaryContainer: const Color(0xFF332200),
          surface: const Color(0xFFFBF6EC),
          onSurface: const Color(0xFF231B0F),
          onSurfaceVariant: const Color(0xFF55483A),
          surfaceContainerLowest: const Color(0xFFFFFDF8),
          surfaceContainerLow: const Color(0xFFF6EFE1),
          surfaceContainer: const Color(0xFFF1E8D7),
          surfaceContainerHigh: const Color(0xFFEBE1CD),
          surfaceContainerHighest: const Color(0xFFE4D8C1),
          outline: const Color(0xFF8C7A5B),
          outlineVariant: const Color(0xFFD9CBB0),
        );
    return _build(scheme, metal: MetalPalette.gold);
  }

  /// Dark "gilded edition" theme: deep umber surfaces with gold accents.
  static ThemeData goldDarkTheme() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFFC9962B),
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xFFE6C068),
          onPrimary: const Color(0xFF3A2804),
          primaryContainer: const Color(0xFF5C430F),
          onPrimaryContainer: const Color(0xFFFFE6A8),
          secondary: const Color(0xFFD9BE86),
          secondaryContainer: const Color(0xFF4A3A1C),
          onSecondaryContainer: const Color(0xFFF5E2BA),
          tertiary: const Color(0xFFF2D27A),
          tertiaryContainer: const Color(0xFF6B4E12),
          onTertiaryContainer: const Color(0xFFFFF0C7),
          surface: const Color(0xFF14100A),
          onSurface: const Color(0xFFF3E7D0),
          onSurfaceVariant: const Color(0xFFD5C4A3),
          surfaceContainerLowest: const Color(0xFF0E0B06),
          surfaceContainerLow: const Color(0xFF1C160D),
          surfaceContainer: const Color(0xFF221B10),
          surfaceContainerHigh: const Color(0xFF2B2214),
          surfaceContainerHighest: const Color(0xFF362B19),
          outline: const Color(0xFF9C8558),
          outlineVariant: const Color(0xFF4F4128),
        );
    return _build(scheme, metal: MetalPalette.gold);
  }

  /// Light "silver edition" theme: pearl surfaces with steel accents.
  static ThemeData silverLightTheme() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF7D8894),
          brightness: Brightness.light,
        ).copyWith(
          primary: const Color(0xFF4E5B68),
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFFDCE3EA),
          onPrimaryContainer: const Color(0xFF1E2731),
          secondary: const Color(0xFF66707B),
          secondaryContainer: const Color(0xFFE3E8ED),
          tertiary: const Color(0xFF5A6E82),
          tertiaryContainer: const Color(0xFFD5E2EF),
          onTertiaryContainer: const Color(0xFF14212E),
          surface: const Color(0xFFF6F7F9),
          onSurface: const Color(0xFF1B1F24),
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: const Color(0xFFEFF1F4),
          surfaceContainer: const Color(0xFFE9ECEF),
          surfaceContainerHigh: const Color(0xFFE2E6EA),
          surfaceContainerHighest: const Color(0xFFDADFE4),
          outlineVariant: const Color(0xFFC6CCD3),
        );
    return _build(scheme, metal: MetalPalette.silver);
  }

  /// Dark "silver edition" theme: graphite surfaces with platinum accents.
  static ThemeData silverDarkTheme() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF9EA7B1),
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xFFC9D2DC),
          onPrimary: const Color(0xFF1C232B),
          primaryContainer: const Color(0xFF3A434D),
          onPrimaryContainer: const Color(0xFFE6ECF2),
          secondary: const Color(0xFFB4BCC5),
          secondaryContainer: const Color(0xFF353C44),
          onSecondaryContainer: const Color(0xFFE1E6EB),
          tertiary: const Color(0xFFD8E2EC),
          tertiaryContainer: const Color(0xFF46525E),
          onTertiaryContainer: const Color(0xFFF0F5FA),
          surface: const Color(0xFF111316),
          onSurface: const Color(0xFFE4E7EB),
          onSurfaceVariant: const Color(0xFFBCC2C9),
          surfaceContainerLowest: const Color(0xFF0B0C0E),
          surfaceContainerLow: const Color(0xFF181B1F),
          surfaceContainer: const Color(0xFF1E2226),
          surfaceContainerHigh: const Color(0xFF262A2F),
          surfaceContainerHighest: const Color(0xFF30353B),
          outline: const Color(0xFF8A929B),
          outlineVariant: const Color(0xFF41474E),
        );
    return _build(scheme, metal: MetalPalette.silver);
  }

  /// Theme built from a wallpaper-derived [scheme] (Material You).
  static ThemeData fromDynamicScheme(ColorScheme scheme) =>
      _build(scheme.harmonized());

  /// Maps [AppThemeMode] to Flutter's [ThemeMode].
  static ThemeMode resolveThemeMode(AppThemeMode mode) {
    return switch (mode) {
      AppThemeMode.system ||
      AppThemeMode.wallpaper ||
      AppThemeMode.goldSystem ||
      AppThemeMode.silverSystem => ThemeMode.system,
      AppThemeMode.light ||
      AppThemeMode.goldLight ||
      AppThemeMode.silverLight => ThemeMode.light,
      AppThemeMode.dark ||
      AppThemeMode.amoled ||
      AppThemeMode.goldDark ||
      AppThemeMode.silverDark => ThemeMode.dark,
    };
  }

  /// Light-slot theme for [mode].
  static ThemeData resolveLightTheme(AppThemeMode mode) {
    return switch (mode) {
      AppThemeMode.goldLight || AppThemeMode.goldSystem => goldLightTheme(),
      AppThemeMode.silverLight ||
      AppThemeMode.silverSystem => silverLightTheme(),
      _ => lightTheme(),
    };
  }

  /// Dark-slot theme for [mode].
  static ThemeData resolveDarkTheme(AppThemeMode mode) {
    return switch (mode) {
      AppThemeMode.amoled => amoledTheme(),
      AppThemeMode.goldDark || AppThemeMode.goldSystem => goldDarkTheme(),
      AppThemeMode.silverDark || AppThemeMode.silverSystem => silverDarkTheme(),
      _ => darkTheme(),
    };
  }
}
