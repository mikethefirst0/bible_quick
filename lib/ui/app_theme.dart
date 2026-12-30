import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/models/app_settings.dart';
import 'app_page_transition.dart';
import 'system_ui.dart';
import 'typography.dart';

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

/// Core palette tokens: one ink accent, three tonal surface levels and the
/// fixed semantic colors that must not follow the theme.
abstract final class AppPalette {
  /// Primary ink accent on paper surfaces (default light paper theme).
  static const Color ink = Color(0xFF7A2E1E);

  /// Text and icons drawn on top of [ink].
  static const Color onInk = Color(0xFFFFF7F2);

  /// Tonal container for selected and accent states on paper.
  static const Color inkContainer = Color(0xFFF3DDD4);

  /// Text and icons drawn on top of [inkContainer].
  static const Color onInkContainer = Color(0xFF3B1208);

  /// Primary ink accent on umber (dark paper) surfaces.
  static const Color inkDark = Color(0xFFE7A392);

  /// Text and icons drawn on top of [inkDark].
  static const Color onInkDark = Color(0xFF43140A);

  /// Tonal container for selected and accent states on umber.
  static const Color inkContainerDark = Color(0xFF5B2417);

  /// Text and icons drawn on top of [inkContainerDark].
  static const Color onInkContainerDark = Color(0xFFFFDBD0);

  // Paper world: exactly three surface levels.
  /// Surface level 0 — the page itself.
  static const Color paperBase = Color(0xFFF4EDDF);

  /// Surface level 1 — cards, sheets and input cards lifted off the page.
  static const Color paperRaised = Color(0xFFFFFCF5);

  /// Surface level 2 — inputs, keys and chips that invite touch.
  static const Color paperControl = Color(0xFFE6D8BF);

  /// Deliberate secondary key surface on paper (gilded parchment for the
  /// quick-jump digit keys of the letter keypad, E4).
  static const Color paperKeySecondary = Color(0xFFEDD9AC);

  /// Text and icons drawn on top of [paperKeySecondary].
  static const Color onPaperKeySecondary = Color(0xFF3A2A0C);

  /// Panel tone between the page and raised cards.
  static const Color paperPanel = Color(0xFFF7F0E4);

  /// Primary text on paper surfaces.
  static const Color paperText = Color(0xFF231B0F);

  /// Secondary text on paper surfaces.
  static const Color paperTextSecondary = Color(0xFF5A4C3E);

  /// Outline strokes on paper surfaces.
  static const Color paperOutline = Color(0xFF8C7A5B);

  /// Hairline dividers on paper surfaces.
  static const Color paperOutlineVariant = Color(0xFFD3C4A8);

  // Umber world (dark paper): the same three surface levels.
  /// Surface level 0 — the dark page.
  static const Color umberBase = Color(0xFF14100A);

  /// Surface level 1 — dark raised cards and sheets.
  static const Color umberRaised = Color(0xFF211A11);

  /// Surface level 2 — dark inputs, keys and chips.
  static const Color umberControl = Color(0xFF32281A);

  /// Deliberate secondary key surface on umber (deep gilt bronze for the
  /// quick-jump digit keys of the letter keypad, E4).
  static const Color umberKeySecondary = Color(0xFF3C2D17);

  /// Text and icons drawn on top of [umberKeySecondary].
  static const Color onUmberKeySecondary = Color(0xFFF5E3BB);

  /// Dark panel tone between the page and raised cards.
  static const Color umberPanel = Color(0xFF1B150D);

  /// Deepest dark container behind raised cards.
  static const Color umberShadow = Color(0xFF0E0B06);

  /// Primary text on umber surfaces.
  static const Color umberText = Color(0xFFF3E7D0);

  /// Secondary text on umber surfaces.
  static const Color umberTextSecondary = Color(0xFFD5C4A3);

  /// Outline strokes on umber surfaces.
  static const Color umberOutline = Color(0xFF9C8558);

  /// Hairline dividers on umber surfaces.
  static const Color umberOutlineVariant = Color(0xFF4F4128);

  // Sepia world: a warm aged-paper page for long reading sessions.
  /// Surface level 0 — the sepia reading page.
  static const Color sepiaBase = Color(0xFFF2E3C4);

  /// Surface level 1 — raised cards and sheets on sepia paper.
  static const Color sepiaRaised = Color(0xFFF9EFD9);

  /// Surface level 2 — inputs, keys and chips on sepia paper.
  static const Color sepiaControl = Color(0xFFE4D0A8);

  /// Panel tone between the sepia page and raised cards.
  static const Color sepiaPanel = Color(0xFFF6EBD2);

  /// Primary text on sepia paper.
  static const Color sepiaText = Color(0xFF2E2114);

  /// Secondary text on sepia paper.
  static const Color sepiaTextSecondary = Color(0xFF64492F);

  /// Outline strokes on sepia paper.
  static const Color sepiaOutline = Color(0xFF8B7250);

  /// Hairline dividers on sepia paper.
  static const Color sepiaOutlineVariant = Color(0xFFD3BD93);

  /// Deep rust ink accent on sepia paper.
  static const Color sepiaAccent = Color(0xFF8A3A1C);

  /// Text and icons drawn on top of [sepiaAccent].
  static const Color sepiaOnAccent = Color(0xFFFFF7F0);

  /// Tonal container for selected and accent states on sepia paper.
  static const Color sepiaAccentContainer = Color(0xFFE8CFA9);

  /// Text and icons drawn on top of [sepiaAccentContainer].
  static const Color sepiaOnAccentContainer = Color(0xFF3A1B0C);

  /// Tonal container for highlighted verses on sepia paper.
  static const Color sepiaHighlightContainer = Color(0xFFDFC9A0);

  /// Text drawn on top of [sepiaHighlightContainer].
  static const Color sepiaOnHighlightContainer = Color(0xFF2E2114);

  /// Pure black page of the AMOLED theme.
  static const Color amoledBlack = Color(0xFF000000);

  /// Raised card tone of the AMOLED theme.
  static const Color amoledRaised = Color(0xFF121212);

  /// Control tone of the AMOLED theme.
  static const Color amoledControl = Color(0xFF181818);

  // Fixed colors that do not follow the active theme.
  /// Fully transparent.
  static const Color transparent = Color(0x00000000);

  /// Pure white for QR codes and marks drawn on metal.
  static const Color white = Color(0xFFFFFFFF);

  /// Dark label drawn on light metal surfaces.
  static const Color onLightMetal = Color(0xFF231A06);

  /// Warm evening-reading tint over the reader.
  static const Color warmReaderFilter = Color(0x26FF9A3C);

  /// Transparent stop of the metallic glint sweep.
  static const Color glintClear = Color(0x00FFFFFF);

  // Marker highlights: translucent display tint and solid swatch.
  /// Yellow marker tint on a light background.
  static const Color highlightYellowLight = Color(0x88FFF176);

  /// Yellow marker tint on a dark background.
  static const Color highlightYellowDark = Color(0x66FBC02D);

  /// Green marker tint on a light background.
  static const Color highlightGreenLight = Color(0x88A5D6A7);

  /// Green marker tint on a dark background.
  static const Color highlightGreenDark = Color(0x664CAF50);

  /// Blue marker tint on a light background.
  static const Color highlightBlueLight = Color(0x8890CAF9);

  /// Blue marker tint on a dark background.
  static const Color highlightBlueDark = Color(0x6642A5F5);

  /// Pink marker tint on a light background.
  static const Color highlightPinkLight = Color(0x88F48FB1);

  /// Pink marker tint on a dark background.
  static const Color highlightPinkDark = Color(0x66EC407A);

  /// Purple marker tint on a light background.
  static const Color highlightPurpleLight = Color(0x88CE93D8);

  /// Purple marker tint on a dark background.
  static const Color highlightPurpleDark = Color(0x66AB47BC);

  /// Solid yellow swatch.
  static const Color highlightYellowSwatch = Color(0xFFFBC02D);

  /// Solid green swatch.
  static const Color highlightGreenSwatch = Color(0xFF43A047);

  /// Solid blue swatch.
  static const Color highlightBlueSwatch = Color(0xFF1E88E5);

  /// Solid pink swatch.
  static const Color highlightPinkSwatch = Color(0xFFD81B60);

  /// Solid purple swatch.
  static const Color highlightPurpleSwatch = Color(0xFF8E24AA);
}

/// Three tonal surface levels shared by every theme.
///
/// Level 0 is the page, level 1 holds cards and sheets, level 2 holds inputs,
/// keys and chips. Depth comes from tone, not from drop shadows.
@immutable
class AppSurfaces extends ThemeExtension<AppSurfaces> {
  /// Creates [AppSurfaces].
  const AppSurfaces({
    required this.base,
    required this.raised,
    required this.control,
  });

  /// Level 0 — the page background.
  final Color base;

  /// Level 1 — cards, sheets and lists lifted off the page.
  final Color raised;

  /// Level 2 — inputs, keys and chips that invite touch.
  final Color control;

  /// Derives the three levels from a Material [scheme].
  factory AppSurfaces.fromScheme(ColorScheme scheme) => AppSurfaces(
    base: scheme.surface,
    raised: scheme.surfaceContainerLow,
    control: scheme.surfaceContainerHigh,
  );

  /// Reads the surfaces of the nearest [Theme], falling back to its scheme.
  static AppSurfaces of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppSurfaces>() ??
        AppSurfaces.fromScheme(theme.colorScheme);
  }

  @override
  AppSurfaces copyWith({Color? base, Color? raised, Color? control}) =>
      AppSurfaces(
        base: base ?? this.base,
        raised: raised ?? this.raised,
        control: control ?? this.control,
      );

  @override
  AppSurfaces lerp(ThemeExtension<AppSurfaces>? other, double t) {
    if (other is! AppSurfaces) {
      return this;
    }
    return AppSurfaces(
      base: Color.lerp(base, other.base, t)!,
      raised: Color.lerp(raised, other.raised, t)!,
      control: Color.lerp(control, other.control, t)!,
    );
  }
}

/// 4/8 spacing scale and the shared paddings built from it.
abstract final class AppSpacing {
  /// 4 dp — smallest step on the grid.
  static const double xs = 4;

  /// 8 dp.
  static const double sm = 8;

  /// 12 dp.
  static const double md = 12;

  /// 16 dp — default page gutter and card padding.
  static const double lg = 16;

  /// 20 dp.
  static const double xl = 20;

  /// 24 dp.
  static const double xxl = 24;

  /// 32 dp.
  static const double xxxl = 32;

  /// Vertical rhythm scale between stacked blocks: 16 / 12 / 8 dp.
  ///
  /// Section gap — page edges: the top gutter under the app bar matches the
  /// 16 dp horizontal gutter.
  static const double sectionGap = lg;

  /// Group gap — between blocks that belong together: the verse card and the
  /// chips row, or the input header and the keyboard.
  static const double groupGap = md;

  /// Control gap — between tightly coupled controls: chips → input card →
  /// scheme row, and the bottom gutter above the system bar.
  static const double controlGap = sm;

  /// Standard page gutter.
  static const EdgeInsets page = EdgeInsets.symmetric(horizontal: lg);

  /// Default card padding.
  static const EdgeInsets card = EdgeInsets.all(lg);

  /// Modal sheet body padding.
  static const EdgeInsets sheet = EdgeInsets.fromLTRB(xl, xs, xl, xxl);

  /// Reader scroll padding: 16 dp sides with a bottom-safe gap.
  static EdgeInsets reader(double bottomInset) =>
      EdgeInsets.fromLTRB(lg, sm, lg, sm + bottomInset);
}

/// Elevation scale. Tonal surfaces carry most of the depth; shadows are rare.
abstract final class AppElevation {
  /// No shadow — flat tonal surface (app bar, cards, bottom sheets).
  static const double flat = 0;

  /// A floating control (snackbar).
  static const double raised = 1;

  /// A popup or overlay (menus, tooltips).
  static const double overlay = 3;

  /// A modal dialog.
  static const double modal = 6;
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
  static const BorderRadius largeAll = BorderRadius.all(Radius.circular(large));
  static const BorderRadius extraLargeAll = BorderRadius.all(
    Radius.circular(extraLarge),
  );
  static const BorderRadius sheetAll = BorderRadius.all(Radius.circular(sheet));
  static const BorderRadius sheetTop = BorderRadius.vertical(
    top: Radius.circular(sheet),
  );
}

/// Standard sizes for chrome icons, so one bar never mixes weights/sizes.
abstract final class AppIconSize {
  /// 24 dp — app bar and toolbar icons.
  static const double standard = AppSpacing.xxl;
}

/// Decorative watercolour wave sheet behind the idle home page (E6).
///
/// The waves are a quiet paper cue, never a layer under content: the sheet
/// sits at a low opacity and fades to fully transparent before the content
/// block (recent chips, input card, keypad) begins, so text drawn on the page
/// keeps its contrast.
abstract final class AppBackgroundPattern {
  /// Peak opacity of the wave sheet over the page (was 0.35 before E6).
  static const double opacity = 0.16;

  /// Fraction of the decorated height where the dissolve starts.
  static const double fadeStart = 0.08;

  /// Fraction of the decorated height where the sheet is fully transparent.
  static const double fadeEnd = 0.32;

  /// Vertical dissolve applied with [BlendMode.dstIn]: opaque down to
  /// [fadeStart], transparent from [fadeEnd] to the bottom edge.
  static const LinearGradient fadeMask = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      Color(0xFFFFFFFF),
      Color(0xFFFFFFFF),
      Color(0x00FFFFFF),
      Color(0x00FFFFFF),
    ],
    stops: <double>[0.0, fadeStart, fadeEnd, 1.0],
  );
}

/// Tokens for the calm reading themes (I5): page, raised and control tones,
/// text, outline and one restrained ink accent. [AppTheme] turns each set into
/// a full Material 3 theme, so the reader and the theme picker swatches share
/// one source of truth.
@immutable
class ReaderThemeTokens {
  const ReaderThemeTokens({
    required this.brightness,
    required this.base,
    required this.raised,
    required this.panel,
    required this.control,
    required this.text,
    required this.textSecondary,
    required this.outline,
    required this.outlineVariant,
    required this.accent,
    required this.onAccent,
    required this.accentContainer,
    required this.onAccentContainer,
    required this.highlightContainer,
    required this.onHighlightContainer,
  });

  /// Scheme brightness of this reading page.
  final Brightness brightness;

  /// Surface level 0 — the reading page.
  final Color base;

  /// Surface level 1 — cards, sheets and menus.
  final Color raised;

  /// Panel tone between [base] and [raised].
  final Color panel;

  /// Surface level 2 — inputs, keys and chips.
  final Color control;

  /// Primary verse and heading text.
  final Color text;

  /// Secondary labels, book names and reference digits.
  final Color textSecondary;

  /// Outline strokes on the reading page.
  final Color outline;

  /// Hairline dividers on the reading page.
  final Color outlineVariant;

  /// Verse numbers, links and selected states.
  final Color accent;

  /// Text and icons drawn on top of [accent].
  final Color onAccent;

  /// Tonal container for selected and accent states.
  final Color accentContainer;

  /// Text and icons drawn on top of [accentContainer].
  final Color onAccentContainer;

  /// Tonal container for highlighted verses.
  final Color highlightContainer;

  /// Text drawn on top of [highlightContainer].
  final Color onHighlightContainer;

  /// «Лён»: neutral warm linen, quieter than sepia.
  static const ReaderThemeTokens linen = ReaderThemeTokens(
    brightness: Brightness.light,
    base: Color(0xFFEDE8DE),
    raised: Color(0xFFF7F3EB),
    panel: Color(0xFFF2EDE4),
    control: Color(0xFFDCD4C6),
    text: Color(0xFF25231E),
    textSecondary: Color(0xFF565045),
    outline: Color(0xFF857B69),
    outlineVariant: Color(0xFFC9C0AF),
    accent: Color(0xFF5C4033),
    onAccent: Color(0xFFFFF8F2),
    accentContainer: Color(0xFFDDD0BD),
    onAccentContainer: Color(0xFF33261C),
    highlightContainer: Color(0xFFD8CEBE),
    onHighlightContainer: Color(0xFF25231E),
  );

  /// «Камень»: cool stone grey.
  static const ReaderThemeTokens stone = ReaderThemeTokens(
    brightness: Brightness.light,
    base: Color(0xFFE8E7E3),
    raised: Color(0xFFF4F3F0),
    panel: Color(0xFFEEEDE9),
    control: Color(0xFFD6D4CE),
    text: Color(0xFF222325),
    textSecondary: Color(0xFF54565A),
    outline: Color(0xFF7D8186),
    outlineVariant: Color(0xFFC2C4C6),
    accent: Color(0xFF3F5A63),
    onAccent: Color(0xFFF5FAFB),
    accentContainer: Color(0xFFCFDDE0),
    onAccentContainer: Color(0xFF1A2D33),
    highlightContainer: Color(0xFFD5DCE0),
    onHighlightContainer: Color(0xFF222325),
  );

  /// «Ночные чернила»: deep blue-black page.
  static const ReaderThemeTokens nightInk = ReaderThemeTokens(
    brightness: Brightness.dark,
    base: Color(0xFF0E131A),
    raised: Color(0xFF161D27),
    panel: Color(0xFF121923),
    control: Color(0xFF202B3A),
    text: Color(0xFFE6ECF3),
    textSecondary: Color(0xFFB6C2D0),
    outline: Color(0xFF7C8C9E),
    outlineVariant: Color(0xFF344255),
    accent: Color(0xFF9DB9D8),
    onAccent: Color(0xFF0D1A29),
    accentContainer: Color(0xFF2A3D55),
    onAccentContainer: Color(0xFFDCE9F8),
    highlightContainer: Color(0xFF24344A),
    onHighlightContainer: Color(0xFFE6ECF3),
  );

  /// «Лес»: deep forest green page.
  static const ReaderThemeTokens forest = ReaderThemeTokens(
    brightness: Brightness.dark,
    base: Color(0xFF0F1712),
    raised: Color(0xFF17231B),
    panel: Color(0xFF131D17),
    control: Color(0xFF223026),
    text: Color(0xFFE6EEE4),
    textSecondary: Color(0xFFB8C8B7),
    outline: Color(0xFF7A927F),
    outlineVariant: Color(0xFF36483B),
    accent: Color(0xFFA8C99A),
    onAccent: Color(0xFF10200F),
    accentContainer: Color(0xFF2A3E2C),
    onAccentContainer: Color(0xFFDAEBD5),
    highlightContainer: Color(0xFF243628),
    onHighlightContainer: Color(0xFFE6EEE4),
  );
}

/// Material 3 themes: Light, Dark, AMOLED, Gold and Silver.
abstract final class AppTheme {
  static const Color _seedColor = Colors.indigo;

  static ThemeData _build(
    ColorScheme scheme, {
    MetalPalette? metal,
    Color? scaffold,
    AppSurfaces? surfaces,
  }) {
    final resolvedSurfaces = surfaces ?? AppSurfaces.fromScheme(scheme);
    final page = scaffold ?? resolvedSurfaces.base;
    final textTheme = AppTypography.textTheme(scheme);
    final isDark = scheme.brightness == Brightness.dark;
    const radius = AppRadii.largeAll;
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      fontFamily: AppTypography.sansFamily,
      textTheme: textTheme,
      scaffoldBackgroundColor: page,
      canvasColor: page,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      extensions: <ThemeExtension<dynamic>>[
        metal ?? MetalPalette.fromScheme(scheme),
        resolvedSurfaces,
      ],
      appBarTheme: AppBarTheme(
        backgroundColor: page,
        surfaceTintColor: AppPalette.transparent,
        systemOverlayStyle: AppSystemUi.overlayStyleFor(scheme.brightness),
        scrolledUnderElevation: AppElevation.flat,
        centerTitle: false,
        titleTextStyle: AppTypography.appBarTitle(scheme.onSurface),
      ),
      cardTheme: CardThemeData(
        elevation: AppElevation.flat,
        color: resolvedSurfaces.raised,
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
        fillColor: resolvedSurfaces.control,
        border: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide.none,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        showDragHandle: true,
        backgroundColor: resolvedSurfaces.raised,
        elevation: AppElevation.flat,
        modalElevation: AppElevation.flat,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.sheetTop),
      ),
      dialogTheme: DialogThemeData(
        elevation: AppElevation.modal,
        backgroundColor: resolvedSurfaces.control,
        surfaceTintColor: AppPalette.transparent,
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant),
      // Dark themes keep overlays on real tonal surfaces: the default M3
      // inverse surface would turn every snackbar and tooltip into a pale
      // cream slab over the dark page.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: AppElevation.raised,
        shape: RoundedRectangleBorder(borderRadius: radius),
        backgroundColor: isDark ? resolvedSurfaces.control : null,
        actionTextColor: isDark ? scheme.primary : null,
        contentTextStyle: isDark
            ? textTheme.bodyMedium?.copyWith(color: scheme.onSurface)
            : null,
      ),
      tooltipTheme: isDark
          ? TooltipThemeData(
              decoration: BoxDecoration(
                color: resolvedSurfaces.control,
                borderRadius: AppRadii.smallAll,
                border: Border.all(color: scheme.outlineVariant),
              ),
              textStyle: textTheme.bodySmall?.copyWith(color: scheme.onSurface),
            )
          : null,
      popupMenuTheme: PopupMenuThemeData(
        color: resolvedSurfaces.raised,
        surfaceTintColor: AppPalette.transparent,
        elevation: AppElevation.overlay,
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
          surface: AppPalette.amoledBlack,
          surfaceContainerLowest: AppPalette.amoledBlack,
          surfaceContainerLow: const Color(0xFF0A0A0A),
          surfaceContainer: AppPalette.amoledRaised,
          surfaceContainerHigh: AppPalette.amoledControl,
          surfaceContainerHighest: const Color(0xFF202020),
        );
    return _build(
      scheme,
      scaffold: AppPalette.amoledBlack,
      surfaces: const AppSurfaces(
        base: AppPalette.amoledBlack,
        raised: AppPalette.amoledRaised,
        control: AppPalette.amoledControl,
      ),
    ).copyWith(
      bottomAppBarTheme: const BottomAppBarThemeData(
        color: AppPalette.amoledBlack,
        surfaceTintColor: AppPalette.transparent,
      ),
    );
  }

  /// Light "gilded edition" theme: warm paper, one deep red-brown ink accent
  /// and three tonal surface levels; the gold metal stays as the brand glint.
  static ThemeData goldLightTheme() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppPalette.ink,
          brightness: Brightness.light,
        ).copyWith(
          primary: AppPalette.ink,
          onPrimary: AppPalette.onInk,
          primaryContainer: AppPalette.inkContainer,
          onPrimaryContainer: AppPalette.onInkContainer,
          secondary: const Color(0xFF7A5C3E),
          secondaryContainer: AppPalette.paperControl,
          onSecondaryContainer: const Color(0xFF2E2310),
          tertiary: const Color(0xFF8A6116),
          tertiaryContainer: const Color(0xFFFFE6A6),
          onTertiaryContainer: const Color(0xFF332200),
          surface: AppPalette.paperBase,
          onSurface: AppPalette.paperText,
          onSurfaceVariant: AppPalette.paperTextSecondary,
          surfaceContainerLowest: AppPalette.paperRaised,
          surfaceContainerLow: AppPalette.paperRaised,
          surfaceContainer: AppPalette.paperPanel,
          surfaceContainerHigh: AppPalette.paperControl,
          surfaceContainerHighest: AppPalette.paperRaised,
          outline: AppPalette.paperOutline,
          outlineVariant: AppPalette.paperOutlineVariant,
        );
    return _build(scheme, metal: MetalPalette.gold);
  }

  /// Dark "gilded edition" theme: deep umber paper, one warm ink accent and
  /// three tonal surface levels; the gold metal stays as the brand glint.
  static ThemeData goldDarkTheme() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppPalette.inkDark,
          brightness: Brightness.dark,
        ).copyWith(
          primary: AppPalette.inkDark,
          onPrimary: AppPalette.onInkDark,
          primaryContainer: AppPalette.inkContainerDark,
          onPrimaryContainer: AppPalette.onInkContainerDark,
          secondary: const Color(0xFFD9BE86),
          secondaryContainer: AppPalette.umberControl,
          onSecondaryContainer: const Color(0xFFF5E2BA),
          tertiary: const Color(0xFFF2D27A),
          tertiaryContainer: const Color(0xFF6B4E12),
          onTertiaryContainer: const Color(0xFFFFF0C7),
          surface: AppPalette.umberBase,
          onSurface: AppPalette.umberText,
          onSurfaceVariant: AppPalette.umberTextSecondary,
          surfaceContainerLowest: AppPalette.umberShadow,
          surfaceContainerLow: AppPalette.umberRaised,
          surfaceContainer: AppPalette.umberPanel,
          surfaceContainerHigh: AppPalette.umberControl,
          surfaceContainerHighest: AppPalette.umberRaised,
          outline: AppPalette.umberOutline,
          outlineVariant: AppPalette.umberOutlineVariant,
        );
    return _build(scheme, metal: MetalPalette.gold);
  }

  /// Sepia reading theme: warm aged paper, dark umber text and rust ink accent.
  static ThemeData sepiaTheme() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: AppPalette.sepiaAccent,
          brightness: Brightness.light,
        ).copyWith(
          primary: AppPalette.sepiaAccent,
          onPrimary: AppPalette.sepiaOnAccent,
          primaryContainer: AppPalette.sepiaAccentContainer,
          onPrimaryContainer: AppPalette.sepiaOnAccentContainer,
          secondary: AppPalette.sepiaTextSecondary,
          secondaryContainer: AppPalette.sepiaHighlightContainer,
          onSecondaryContainer: AppPalette.sepiaOnHighlightContainer,
          tertiary: const Color(0xFF8A6116),
          tertiaryContainer: const Color(0xFFFFE6A6),
          onTertiaryContainer: const Color(0xFF332200),
          surface: AppPalette.sepiaBase,
          onSurface: AppPalette.sepiaText,
          onSurfaceVariant: AppPalette.sepiaTextSecondary,
          surfaceContainerLowest: AppPalette.sepiaRaised,
          surfaceContainerLow: AppPalette.sepiaRaised,
          surfaceContainer: AppPalette.sepiaPanel,
          surfaceContainerHigh: AppPalette.sepiaControl,
          surfaceContainerHighest: AppPalette.sepiaRaised,
          outline: AppPalette.sepiaOutline,
          outlineVariant: AppPalette.sepiaOutlineVariant,
        );
    return _build(scheme, metal: MetalPalette.gold);
  }

  /// Builds a calm reading theme from its token set (I5).
  static ThemeData _calmReadingTheme(ReaderThemeTokens tokens) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: tokens.accent,
          brightness: tokens.brightness,
        ).copyWith(
          primary: tokens.accent,
          onPrimary: tokens.onAccent,
          primaryContainer: tokens.accentContainer,
          onPrimaryContainer: tokens.onAccentContainer,
          secondary: tokens.textSecondary,
          secondaryContainer: tokens.highlightContainer,
          onSecondaryContainer: tokens.onHighlightContainer,
          surface: tokens.base,
          onSurface: tokens.text,
          onSurfaceVariant: tokens.textSecondary,
          surfaceContainerLowest: tokens.raised,
          surfaceContainerLow: tokens.raised,
          surfaceContainer: tokens.panel,
          surfaceContainerHigh: tokens.control,
          surfaceContainerHighest: tokens.raised,
          outline: tokens.outline,
          outlineVariant: tokens.outlineVariant,
        );
    return _build(
      scheme,
      surfaces: AppSurfaces(
        base: tokens.base,
        raised: tokens.raised,
        control: tokens.control,
      ),
      metal: MetalPalette.gold,
    );
  }

  /// «Лён»: neutral warm linen reading page.
  static ThemeData linenTheme() => _calmReadingTheme(ReaderThemeTokens.linen);

  /// «Камень»: cool stone grey reading page.
  static ThemeData stoneTheme() => _calmReadingTheme(ReaderThemeTokens.stone);

  /// «Ночные чернила»: deep blue-black reading page.
  static ThemeData nightInkTheme() =>
      _calmReadingTheme(ReaderThemeTokens.nightInk);

  /// «Лес»: deep forest green reading page.
  static ThemeData forestTheme() => _calmReadingTheme(ReaderThemeTokens.forest);

  /// Resolves the reader page theme for [mode]; [ReaderThemeMode.auto] keeps
  /// the surrounding application [base] theme.
  static ThemeData resolveReaderTheme(ReaderThemeMode mode, ThemeData base) {
    return switch (mode) {
      ReaderThemeMode.auto => base,
      ReaderThemeMode.paper => goldLightTheme(),
      ReaderThemeMode.sepia => sepiaTheme(),
      ReaderThemeMode.dark => goldDarkTheme(),
      ReaderThemeMode.linen => linenTheme(),
      ReaderThemeMode.stone => stoneTheme(),
      ReaderThemeMode.nightInk => nightInkTheme(),
      ReaderThemeMode.forest => forestTheme(),
    };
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
