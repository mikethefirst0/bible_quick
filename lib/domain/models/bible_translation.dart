/// Available Bible text translations supported by the app.
enum BibleTranslation {
  /// New World Translation imported by the user from EPUB.
  nwt(
    id: 'nwt',
    displayName: 'Перевод нового мира',
    shortLabel: 'ПНМ',
    shortName: 'Новый мир',
  ),

  /// Built-in Public Domain Russian Synodal translation.
  synodal(
    id: 'synodal',
    displayName: 'Синодальный перевод',
    shortLabel: 'Син.',
    shortName: 'Синодальный',
  ),

  /// English New World Translation (2013) imported by the user from EPUB.
  nwtEn(
    id: 'nwt_en',
    displayName: 'New World Translation (EN)',
    shortLabel: 'NWT',
    shortName: 'New World',
  ),

  /// Chuvash New World Translation imported by the user from EPUB.
  nwtCv(
    id: 'nwt_cv',
    displayName: 'Ҫӗнӗ тӗнче куҫарӑвӗ (Чӑв.)',
    shortLabel: 'Чӑв.',
    shortName: 'Ҫӗнӗ тӗнче',
  ),

  /// «Восточный перевод» (CARS, Biblica) imported by the user from EPUB.
  vostochniy(
    id: 'vostochniy',
    displayName: 'Восточный перевод',
    shortLabel: 'ВП',
    shortName: 'Восточный',
  ),

  /// «Современный русский перевод» (РБО, 2011) imported by the user from EPUB.
  srp(
    id: 'srp',
    displayName: 'Современный русский перевод',
    shortLabel: 'СРП',
    shortName: 'Современный',
  ),

  /// Chuvash Bible (Synodal canon, 66 books without apocrypha) imported by
  /// the user from their own EPUB.
  chuvash(
    id: 'chuvash',
    displayName: 'Чувашская Библия',
    shortLabel: 'Чув.',
    shortName: 'Чувашская',
  );

  const BibleTranslation({
    required this.id,
    required this.displayName,
    required this.shortLabel,
    required this.shortName,
  });

  /// Stable storage identifier written to SQLite `verses.translation` and `app_settings`.
  final String id;

  /// Full Russian display title.
  final String displayName;

  /// Compact badge label shown in toolbars.
  final String shortLabel;

  /// Readable short name for the home app bar (never a cryptic code).
  final String shortName;

  /// Restores a [BibleTranslation] from its storage [id], defaulting to [nwt].
  static BibleTranslation fromId(String? raw) {
    for (final value in BibleTranslation.values) {
      if (value.id == raw) {
        return value;
      }
    }
    return BibleTranslation.nwt;
  }

  /// Whether this is an official translation always visible in the UI.
  bool get isOfficial => switch (this) {
    BibleTranslation.synodal ||
    BibleTranslation.vostochniy ||
    BibleTranslation.srp ||
    BibleTranslation.chuvash => true,
    _ => false,
  };

  /// Whether chapter/verse numbers follow the Russian Synodal scheme (Psalms
  /// in LXX numbering with headings as verses); see EPUB_SPEC 7.3 and 8.4.
  bool get usesSynodalVersification =>
      this == BibleTranslation.synodal || isUserEpubOfficial;

  /// Whether the user imports this official translation from their own EPUB.
  bool get isUserEpubOfficial =>
      this == BibleTranslation.vostochniy ||
      this == BibleTranslation.srp ||
      this == BibleTranslation.chuvash;

  /// jw.org `langwritten` code used to download this edition's EPUB, or
  /// `null` for translations not published on jw.org.
  String? get jwLanguageCode => switch (this) {
    BibleTranslation.nwt => 'U',
    BibleTranslation.nwtEn => 'E',
    BibleTranslation.nwtCv => 'CU',
    BibleTranslation.synodal ||
    BibleTranslation.vostochniy ||
    BibleTranslation.srp ||
    BibleTranslation.chuvash => null,
  };

  /// Whether this translation uses NWT versification and requires user EPUB import.
  bool get requiresEpubImport => this != BibleTranslation.synodal;

  /// Returns the opposite translation (`nwt` <-> `synodal`).
  BibleTranslation get toggled => this == BibleTranslation.nwt
      ? BibleTranslation.synodal
      : BibleTranslation.nwt;
}
