import 'dart:ui' show Color;

/// Canonical division of the 66 books used for colour-coding lists.
enum BookSection {
  /// Genesis–Deuteronomy.
  pentateuch('Пятикнижие', Color(0xFFB8860B)),

  /// Joshua–Esther.
  history('Исторические', Color(0xFF8D6E63)),

  /// Job–Song of Solomon.
  poetry('Поэтические', Color(0xFF7E57C2)),

  /// Isaiah–Daniel.
  majorProphets('Большие пророки', Color(0xFFC62828)),

  /// Hosea–Malachi.
  minorProphets('Малые пророки', Color(0xFFEF6C00)),

  /// Matthew–John.
  gospels('Евангелия', Color(0xFF2E7D32)),

  /// Acts.
  acts('Деяния', Color(0xFF00838F)),

  /// Romans–Hebrews.
  paul('Послания Павла', Color(0xFF1565C0)),

  /// James–Jude.
  general('Соборные послания', Color(0xFF3949AB)),

  /// Revelation.
  revelation('Откровение', Color(0xFFAD1457));

  const BookSection(this.title, this.hue);

  /// Russian title of the division.
  final String title;

  /// Accent colour blended into theme surfaces.
  final Color hue;

  /// Section of canonical [bookId] (`1..66`).
  static BookSection of(int bookId) {
    if (bookId <= 5) return pentateuch;
    if (bookId <= 17) return history;
    if (bookId <= 22) return poetry;
    if (bookId <= 27) return majorProphets;
    if (bookId <= 39) return minorProphets;
    if (bookId <= 43) return gospels;
    if (bookId == 44) return acts;
    if (bookId <= 58) return paul;
    if (bookId <= 65) return general;
    return revelation;
  }
}

/// The two major parts of the canon (books 1–39 and 40–66).
enum Testament {
  /// Genesis–Malachi.
  hebrew,

  /// Matthew–Revelation.
  greek;

  /// Part of canonical [bookId] (`1..66`).
  static Testament of(int bookId) => bookId <= 39 ? hebrew : greek;

  /// Russian heading. With [newWorldNaming] the names used in publications of
  /// Jehovah's Witnesses are returned, otherwise the traditional ones.
  String title({required bool newWorldNaming}) => switch (this) {
    hebrew => newWorldNaming ? 'Еврейско-арамейские Писания' : 'Ветхий Завет',
    greek => newWorldNaming ? 'Христианские Греческие Писания' : 'Новый Завет',
  };
}
