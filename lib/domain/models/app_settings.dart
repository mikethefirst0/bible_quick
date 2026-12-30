import 'bible_translation.dart';
import 'home_verse.dart';

/// Application theme selection.
enum AppThemeMode {
  /// Follow the operating system light/dark setting.
  system,

  /// Always use light Material 3 theme.
  light,

  /// Always use standard dark Material 3 theme.
  dark,

  /// Pure black (`#000000`) AMOLED dark theme for reading.
  amoled,

  /// Light parchment theme with polished gold accents (default).
  goldLight,

  /// Dark umber theme with polished gold accents.
  goldDark,

  /// Light pearl theme with polished silver accents.
  silverLight,

  /// Dark graphite theme with polished silver accents.
  silverDark,

  /// Material You palette from the wallpaper (Android 12+), else default.
  wallpaper,

  /// Gold palette following the system light/dark setting.
  goldSystem,

  /// Silver palette following the system light/dark setting.
  silverSystem,
}

/// Colour family shown as the first row of theme chips.
enum ThemePalette {
  /// Gold accents.
  gold,

  /// Silver accents.
  silver,

  /// Plain Material 3.
  standard,

  /// Material You wallpaper colours.
  wallpaper,
}

/// Brightness shown as the second, dependent row of theme options.
enum ThemeBrightness {
  /// Follow the OS.
  system,

  /// Light.
  light,

  /// Dark.
  dark,

  /// Pure black (standard palette only).
  amoled,
}

/// Splits [AppThemeMode] into palette + brightness and back.
extension AppThemeModeParts on AppThemeMode {
  /// Palette of this mode.
  ThemePalette get palette => switch (this) {
    AppThemeMode.goldLight ||
    AppThemeMode.goldDark ||
    AppThemeMode.goldSystem => ThemePalette.gold,
    AppThemeMode.silverLight ||
    AppThemeMode.silverDark ||
    AppThemeMode.silverSystem => ThemePalette.silver,
    AppThemeMode.wallpaper => ThemePalette.wallpaper,
    _ => ThemePalette.standard,
  };

  /// Brightness of this mode.
  ThemeBrightness get brightness => switch (this) {
    AppThemeMode.light ||
    AppThemeMode.goldLight ||
    AppThemeMode.silverLight => ThemeBrightness.light,
    AppThemeMode.dark ||
    AppThemeMode.goldDark ||
    AppThemeMode.silverDark => ThemeBrightness.dark,
    AppThemeMode.amoled => ThemeBrightness.amoled,
    _ => ThemeBrightness.system,
  };

  /// Brightness options available for [palette].
  static List<ThemeBrightness> brightnessesFor(ThemePalette palette) =>
      switch (palette) {
        ThemePalette.standard => ThemeBrightness.values,
        ThemePalette.wallpaper => const <ThemeBrightness>[
          ThemeBrightness.system,
        ],
        _ => const <ThemeBrightness>[
          ThemeBrightness.system,
          ThemeBrightness.light,
          ThemeBrightness.dark,
        ],
      };

  /// Combines [palette] and [brightness]; AMOLED falls back to dark
  /// for metal palettes.
  static AppThemeMode compose(
    ThemePalette palette,
    ThemeBrightness brightness,
  ) {
    final b =
        brightness == ThemeBrightness.amoled && palette != ThemePalette.standard
        ? ThemeBrightness.dark
        : brightness;
    return switch (palette) {
      ThemePalette.wallpaper => AppThemeMode.wallpaper,
      ThemePalette.gold => switch (b) {
        ThemeBrightness.light => AppThemeMode.goldLight,
        ThemeBrightness.system => AppThemeMode.goldSystem,
        _ => AppThemeMode.goldDark,
      },
      ThemePalette.silver => switch (b) {
        ThemeBrightness.light => AppThemeMode.silverLight,
        ThemeBrightness.system => AppThemeMode.silverSystem,
        _ => AppThemeMode.silverDark,
      },
      ThemePalette.standard => switch (b) {
        ThemeBrightness.light => AppThemeMode.light,
        ThemeBrightness.dark => AppThemeMode.dark,
        ThemeBrightness.amoled => AppThemeMode.amoled,
        ThemeBrightness.system => AppThemeMode.system,
      },
    };
  }
}

/// Typeface preference for Bible verse text in the reader.
enum ReaderFontFamily {
  /// Clean sans-serif (`Roboto`) with crisp Cyrillic glyphs.
  roboto,

  /// Bundled book-style serif typeface (`PT Serif`, SIL OFL).
  serif,
}

/// Reading page theme, independent from the surrounding app chrome.
enum ReaderThemeMode {
  /// Follow the active application theme.
  auto,

  /// Light paper page with ink accent.
  paper,

  /// Warm sepia page for long reading sessions.
  sepia,

  /// Dark umber page with warm ink accent.
  dark,

  /// Neutral warm linen page, quieter than sepia.
  linen,

  /// Cool stone grey page.
  stone,

  /// Deep blue-black page for night reading.
  nightInk,

  /// Deep forest green page for low-light reading.
  forest,
}

/// Persisted user preferences for input, reading, and appearance.
class AppSettings {
  /// Creates an [AppSettings] snapshot with validated bounds.
  const AppSettings({
    this.fontSize = defaultFontSize,
    this.lineHeight = defaultLineHeight,
    this.themeMode = defaultThemeMode,
    this.readerTheme = defaultReaderTheme,
    this.fontFamily = defaultFontFamily,
    this.keepScreenOn = false,
    this.autoOpenVerse = true,
    this.leftHandedMode = false,
    this.translation = BibleTranslation.nwt,
    this.extendedMode = false,
    this.readingWidth = defaultReadingWidth,
    this.warmFilter = false,
    this.bookNumberInput = false,
    this.bookGridInput = false,
    this.shimmerAnimations = false,
    this.hapticsEnabled = true,
    this.frequentBooksExpanded = false,
    this.notebookAutoVerseText = true,
    this.notebookLiveLinks = true,
    this.homeVerseSource = HomeVerseSource.lastRead,
    this.favouriteVerse,
  });

  /// Restores settings from SQLite `app_settings` string key-value rows.
  factory AppSettings.fromKeyValueMap(Map<String, String> map) {
    final parsedFontSize =
        double.tryParse(map[_keyFontSize] ?? '') ?? defaultFontSize;
    final parsedLineHeight =
        double.tryParse(map[_keyLineHeight] ?? '') ?? defaultLineHeight;

    final themeName = map[_keyThemeMode];
    final themeMode = switch (themeName) {
      'gold' => AppThemeMode.goldDark, // stage-3 preview names
      'silver' => AppThemeMode.silverLight,
      _ => AppThemeMode.values.firstWhere(
        (mode) => mode.name == themeName,
        orElse: () => defaultThemeMode,
      ),
    };

    final readerThemeName = map[_keyReaderTheme];
    final readerTheme = ReaderThemeMode.values.firstWhere(
      (mode) => mode.name == readerThemeName,
      orElse: () => defaultReaderTheme,
    );

    final fontName = map[_keyFontFamily];
    final fontFamily = ReaderFontFamily.values.firstWhere(
      (family) => family.name == fontName,
      orElse: () => defaultFontFamily,
    );

    bool parseBool(String? raw, bool fallback) {
      if (raw == 'true' || raw == '1') return true;
      if (raw == 'false' || raw == '0') return false;
      return fallback;
    }

    return AppSettings(
      fontSize: clampFontSize(parsedFontSize),
      lineHeight: clampLineHeight(parsedLineHeight),
      themeMode: themeMode,
      readerTheme: readerTheme,
      fontFamily: fontFamily,
      keepScreenOn: parseBool(map[_keyKeepScreenOn], false),
      autoOpenVerse: parseBool(map[_keyAutoOpenVerse], true),
      leftHandedMode: parseBool(map[_keyLeftHandedMode], false),
      // Without the hidden mode the app root forces Synodal anyway.
      translation: BibleTranslation.fromId(map[_keyTranslation]),
      extendedMode: parseBool(map[_keyExtendedMode], false),
      readingWidth: clampReadingWidth(
        double.tryParse(map[_keyReadingWidth] ?? '') ?? defaultReadingWidth,
      ),
      warmFilter: parseBool(map[_keyWarmFilter], false),
      bookNumberInput: parseBool(map[_keyBookNumberInput], false),
      bookGridInput: parseBool(map[_keyBookGridInput], false),
      shimmerAnimations: parseBool(map[_keyShimmerAnimations], false),
      hapticsEnabled: parseBool(map[_keyHapticsEnabled], true),
      frequentBooksExpanded: parseBool(map[_keyFrequentBooksExpanded], false),
      notebookAutoVerseText: parseBool(map[_keyNotebookAutoVerseText], true),
      notebookLiveLinks: parseBool(map[_keyNotebookLiveLinks], true),
      homeVerseSource: HomeVerseSource.fromStorage(map[_keyHomeVerseSource]),
      favouriteVerse: FavouriteVerse.tryParse(map[_keyFavouriteVerse]),
    );
  }

  /// Minimum supported verse font size in logical pixels.
  static const double minFontSize = 12.0;

  /// Maximum supported verse font size in logical pixels.
  static const double maxFontSize = 32.0;

  /// Default verse font size.
  static const double defaultFontSize = 18.0;

  /// Minimum supported verse line height multiplier.
  static const double minLineHeight = 1.1;

  /// Maximum supported verse line height multiplier.
  static const double maxLineHeight = 2.4;

  /// Default verse line height multiplier.
  static const double defaultLineHeight = 1.5;

  /// Default theme: light parchment with gold.
  static const AppThemeMode defaultThemeMode = AppThemeMode.goldLight;

  /// Default scripture typeface.
  static const ReaderFontFamily defaultFontFamily = ReaderFontFamily.serif;

  /// Default reading page theme: follows the app theme.
  static const ReaderThemeMode defaultReaderTheme = ReaderThemeMode.auto;

  static const String _keyFontSize = 'font_size';
  static const String _keyLineHeight = 'line_height';
  static const String _keyThemeMode = 'theme_mode';
  static const String _keyReaderTheme = 'reader_theme';
  static const String _keyFontFamily = 'font_family';
  static const String _keyKeepScreenOn = 'keep_screen_on';
  static const String _keyAutoOpenVerse = 'auto_open_verse';
  static const String _keyLeftHandedMode = 'left_handed_mode';
  static const String _keyTranslation = 'translation';
  static const String _keyExtendedMode = 'extended_mode';
  static const String _keyReadingWidth = 'reading_width';
  static const String _keyWarmFilter = 'warm_filter';
  static const String _keyBookNumberInput = 'book_number_input';
  static const String _keyBookGridInput = 'book_grid_input';
  static const String _keyShimmerAnimations =
      'shimmer_animations_v2'; // v2: default flipped to off
  static const String _keyHapticsEnabled = 'haptics_enabled';
  static const String _keyFrequentBooksExpanded = 'frequent_books_expanded';
  static const String _keyNotebookAutoVerseText = 'notebook_auto_verse_text';
  static const String _keyNotebookLiveLinks = 'notebook_live_links';
  static const String _keyHomeVerseSource = 'home_verse_source';
  static const String _keyFavouriteVerse = 'favourite_verse';

  /// Sentinel that lets [copyWith] reset the nullable [favouriteVerse].
  static const Object _unset = Object();

  /// Default maximum width of the reader text column, logical pixels.
  static const double defaultReadingWidth = 780;

  /// Narrowest allowed reader column.
  static const double minReadingWidth = 480;

  /// Widest allowed reader column.
  static const double maxReadingWidth = 1000;

  /// Clamps [value] into [minReadingWidth, maxReadingWidth].
  static double clampReadingWidth(double value) =>
      value.clamp(minReadingWidth, maxReadingWidth).toDouble();

  /// Verse body font size in logical pixels (`12..32`).
  final double fontSize;

  /// Verse body line-height multiplier (`1.1..2.4`).
  final double lineHeight;

  /// Active theme mode (`system`, `light`, `dark`, `amoled`).
  final AppThemeMode themeMode;

  /// Reading page theme (auto, paper, sepia, dark).
  final ReaderThemeMode readerTheme;

  /// Preferred typeface for scripture text.
  final ReaderFontFamily fontFamily;

  /// Whether to keep the device screen awake while reading.
  final bool keepScreenOn;

  /// Whether entering verse digits after `:` auto-opens reading after 400ms.
  final bool autoOpenVerse;

  /// Whether to mirror the numeric keypad horizontally for left-handed use.
  final bool leftHandedMode;

  /// Active Bible translation (`nwt` or `synodal`).
  final BibleTranslation translation;

  /// Whether hidden translations (New World Translation editions) are unlocked.
  final bool extendedMode;

  /// Maximum reader column width (480..1000), for tablets and landscape.
  final double readingWidth;

  /// Warm amber overlay for evening reading.
  final bool warmFilter;

  /// Advanced: type the canonical book number (1 = Бытие) instead of letters.
  final bool bookNumberInput;

  /// Optional: pick the book from a grid of abbreviation tiles in canon order.
  final bool bookGridInput;

  /// Moving metallic glints on icons, keys and labels (can be turned off).
  final bool shimmerAnimations;

  /// Semantic haptic feedback on taps, saves and long presses (on by default).
  final bool hapticsEnabled;

  /// Whether the «Частые» panel in the book picker is open (closed by default).
  final bool frequentBooksExpanded;

  /// Whether a typed verse reference in a notebook record automatically gets
  /// the quoted verse text after it (on by default).
  final bool notebookAutoVerseText;

  /// Whether a recognised scripture reference inside a record is shown as a
  /// live link: accented, underlined and tappable to open the reader at that
  /// verse. On by default.
  final bool notebookLiveLinks;

  /// Which verse the home screen card shows (default: last read).
  final HomeVerseSource homeVerseSource;

  /// Canonical (NWT) coordinates of the favourite verse, if the user picked one.
  final FavouriteVerse? favouriteVerse;

  /// Copy with reading-appearance values (font size, line spacing, typeface)
  /// restored to their defaults; other preferences are kept.
  AppSettings withDefaultReadingAppearance() => copyWith(
    fontSize: defaultFontSize,
    lineHeight: defaultLineHeight,
    fontFamily: defaultFontFamily,
    readingWidth: defaultReadingWidth,
    warmFilter: false,
    readerTheme: defaultReaderTheme,
  );

  /// Clamps [value] into `[minFontSize, maxFontSize]`.
  static double clampFontSize(double value) =>
      value.clamp(minFontSize, maxFontSize).toDouble();

  /// Clamps [value] into `[minLineHeight, maxLineHeight]`.
  static double clampLineHeight(double value) =>
      value.clamp(minLineHeight, maxLineHeight).toDouble();

  /// Returns a copy with overridden and clamped fields.
  AppSettings copyWith({
    double? fontSize,
    double? lineHeight,
    AppThemeMode? themeMode,
    ReaderThemeMode? readerTheme,
    ReaderFontFamily? fontFamily,
    bool? keepScreenOn,
    bool? autoOpenVerse,
    bool? leftHandedMode,
    BibleTranslation? translation,
    bool? extendedMode,
    double? readingWidth,
    bool? warmFilter,
    bool? bookNumberInput,
    bool? bookGridInput,
    bool? shimmerAnimations,
    bool? hapticsEnabled,
    bool? frequentBooksExpanded,
    bool? notebookAutoVerseText,
    bool? notebookLiveLinks,
    HomeVerseSource? homeVerseSource,
    Object? favouriteVerse = _unset,
  }) {
    return AppSettings(
      fontSize: fontSize != null ? clampFontSize(fontSize) : this.fontSize,
      lineHeight: lineHeight != null
          ? clampLineHeight(lineHeight)
          : this.lineHeight,
      themeMode: themeMode ?? this.themeMode,
      readerTheme: readerTheme ?? this.readerTheme,
      fontFamily: fontFamily ?? this.fontFamily,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
      autoOpenVerse: autoOpenVerse ?? this.autoOpenVerse,
      leftHandedMode: leftHandedMode ?? this.leftHandedMode,
      translation: translation ?? this.translation,
      extendedMode: extendedMode ?? this.extendedMode,
      readingWidth: readingWidth != null
          ? clampReadingWidth(readingWidth)
          : this.readingWidth,
      warmFilter: warmFilter ?? this.warmFilter,
      bookNumberInput: bookNumberInput ?? this.bookNumberInput,
      bookGridInput: bookGridInput ?? this.bookGridInput,
      shimmerAnimations: shimmerAnimations ?? this.shimmerAnimations,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      frequentBooksExpanded:
          frequentBooksExpanded ?? this.frequentBooksExpanded,
      notebookAutoVerseText:
          notebookAutoVerseText ?? this.notebookAutoVerseText,
      notebookLiveLinks: notebookLiveLinks ?? this.notebookLiveLinks,
      homeVerseSource: homeVerseSource ?? this.homeVerseSource,
      favouriteVerse: identical(favouriteVerse, _unset)
          ? this.favouriteVerse
          : favouriteVerse as FavouriteVerse?,
    );
  }

  /// Serializes settings into key-value pairs suitable for SQLite storage.
  Map<String, String> toKeyValueMap() {
    return <String, String>{
      _keyFontSize: clampFontSize(fontSize).toStringAsFixed(1),
      _keyLineHeight: clampLineHeight(lineHeight).toStringAsFixed(2),
      _keyThemeMode: themeMode.name,
      _keyReaderTheme: readerTheme.name,
      _keyFontFamily: fontFamily.name,
      _keyKeepScreenOn: keepScreenOn.toString(),
      _keyAutoOpenVerse: autoOpenVerse.toString(),
      _keyLeftHandedMode: leftHandedMode.toString(),
      _keyTranslation: translation.id,
      _keyExtendedMode: extendedMode.toString(),
      _keyReadingWidth: readingWidth.toStringAsFixed(0),
      _keyWarmFilter: warmFilter.toString(),
      _keyBookNumberInput: bookNumberInput.toString(),
      _keyBookGridInput: bookGridInput.toString(),
      _keyShimmerAnimations: shimmerAnimations.toString(),
      _keyHapticsEnabled: hapticsEnabled.toString(),
      _keyFrequentBooksExpanded: frequentBooksExpanded.toString(),
      _keyNotebookAutoVerseText: notebookAutoVerseText.toString(),
      _keyNotebookLiveLinks: notebookLiveLinks.toString(),
      _keyHomeVerseSource: homeVerseSource.name,
      _keyFavouriteVerse: favouriteVerse?.encode() ?? '',
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppSettings &&
        other.fontSize == fontSize &&
        other.lineHeight == lineHeight &&
        other.themeMode == themeMode &&
        other.readerTheme == readerTheme &&
        other.fontFamily == fontFamily &&
        other.keepScreenOn == keepScreenOn &&
        other.autoOpenVerse == autoOpenVerse &&
        other.leftHandedMode == leftHandedMode &&
        other.translation == translation &&
        other.extendedMode == extendedMode &&
        other.readingWidth == readingWidth &&
        other.warmFilter == warmFilter &&
        other.bookNumberInput == bookNumberInput &&
        other.bookGridInput == bookGridInput &&
        other.shimmerAnimations == shimmerAnimations &&
        other.hapticsEnabled == hapticsEnabled &&
        other.frequentBooksExpanded == frequentBooksExpanded &&
        other.notebookAutoVerseText == notebookAutoVerseText &&
        other.notebookLiveLinks == notebookLiveLinks &&
        other.homeVerseSource == homeVerseSource &&
        other.favouriteVerse == favouriteVerse;
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
    fontSize,
    lineHeight,
    themeMode,
    readerTheme,
    fontFamily,
    keepScreenOn,
    autoOpenVerse,
    leftHandedMode,
    translation,
    extendedMode,
    readingWidth,
    warmFilter,
    bookNumberInput,
    bookGridInput,
    shimmerAnimations,
    hapticsEnabled,
    frequentBooksExpanded,
    notebookAutoVerseText,
    notebookLiveLinks,
    homeVerseSource,
    favouriteVerse,
  ]);

  @override
  String toString() =>
      'AppSettings(fontSize: $fontSize, lineHeight: $lineHeight, '
      'themeMode: $themeMode, readerTheme: $readerTheme, '
      'fontFamily: $fontFamily, '
      'keepScreenOn: $keepScreenOn, autoOpenVerse: $autoOpenVerse, '
      'leftHandedMode: $leftHandedMode, translation: $translation, extendedMode: $extendedMode)';
}
