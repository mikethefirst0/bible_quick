import 'models/bible_translation.dart';
import 'models/book.dart';

const Map<int, ({String name, String abbr})> _synodalBookOverrides =
    <int, ({String name, String abbr})>{
      9: (name: '1 Царств', abbr: '1 Цар'),
      10: (name: '2 Царств', abbr: '2 Цар'),
      11: (name: '3 Царств', abbr: '3 Цар'),
      12: (name: '4 Царств', abbr: '4 Цар'),
      13: (name: '1 Паралипоменон', abbr: '1 Пар'),
      14: (name: '2 Паралипоменон', abbr: '2 Пар'),
      19: (name: 'Псалтирь', abbr: 'Пс'),
      21: (name: 'Екклесиаст', abbr: 'Еккл'),
      22: (name: 'Песнь Песней', abbr: 'Песн'),
    };

const Map<int, ({String code, String name, String abbr})>
_englishNwtBookOverrides = <int, ({String code, String name, String abbr})>{
  1: (code: 'GE', name: 'Genesis', abbr: 'Ge'),
  2: (code: 'EX', name: 'Exodus', abbr: 'Ex'),
  3: (code: 'LE', name: 'Leviticus', abbr: 'Le'),
  4: (code: 'NU', name: 'Numbers', abbr: 'Nu'),
  5: (code: 'DE', name: 'Deuteronomy', abbr: 'De'),
  6: (code: 'JOS', name: 'Joshua', abbr: 'Jos'),
  7: (code: 'JUG', name: 'Judges', abbr: 'Jg'),
  8: (code: 'RU', name: 'Ruth', abbr: 'Ru'),
  9: (code: '1SA', name: '1 Samuel', abbr: '1Sa'),
  10: (code: '2SA', name: '2 Samuel', abbr: '2Sa'),
  11: (code: '1KI', name: '1 Kings', abbr: '1Ki'),
  12: (code: '2KI', name: '2 Kings', abbr: '2Ki'),
  13: (code: '1CH', name: '1 Chronicles', abbr: '1Ch'),
  14: (code: '2CH', name: '2 Chronicles', abbr: '2Ch'),
  15: (code: 'EZR', name: 'Ezra', abbr: 'Ezr'),
  16: (code: 'NE', name: 'Nehemiah', abbr: 'Ne'),
  17: (code: 'ES', name: 'Esther', abbr: 'Es'),
  18: (code: 'JOB', name: 'Job', abbr: 'Job'),
  19: (code: 'PS', name: 'Psalms', abbr: 'Ps'),
  20: (code: 'PR', name: 'Proverbs', abbr: 'Pr'),
  21: (code: 'EC', name: 'Ecclesiastes', abbr: 'Ec'),
  22: (code: 'CA', name: 'Song of Solomon', abbr: 'Ca'),
  23: (code: 'ISA', name: 'Isaiah', abbr: 'Isa'),
  24: (code: 'JER', name: 'Jeremiah', abbr: 'Jer'),
  25: (code: 'LA', name: 'Lamentations', abbr: 'La'),
  26: (code: 'EZE', name: 'Ezekiel', abbr: 'Eze'),
  27: (code: 'DA', name: 'Daniel', abbr: 'Da'),
  28: (code: 'HO', name: 'Hosea', abbr: 'Ho'),
  29: (code: 'JOE', name: 'Joel', abbr: 'Joe'),
  30: (code: 'AM', name: 'Amos', abbr: 'Am'),
  31: (code: 'OB', name: 'Obadiah', abbr: 'Ob'),
  32: (code: 'JON', name: 'Jonah', abbr: 'Jon'),
  33: (code: 'MIC', name: 'Micah', abbr: 'Mic'),
  34: (code: 'NA', name: 'Nahum', abbr: 'Na'),
  35: (code: 'HAB', name: 'Habakkuk', abbr: 'Hab'),
  36: (code: 'ZEP', name: 'Zephaniah', abbr: 'Zep'),
  37: (code: 'HAG', name: 'Haggai', abbr: 'Hag'),
  38: (code: 'ZEC', name: 'Zechariah', abbr: 'Zec'),
  39: (code: 'MAL', name: 'Malachi', abbr: 'Mal'),
  40: (code: 'MT', name: 'Matthew', abbr: 'Mt'),
  41: (code: 'MR', name: 'Mark', abbr: 'Mr'),
  42: (code: 'LU', name: 'Luke', abbr: 'Lu'),
  43: (code: 'JOH', name: 'John', abbr: 'Joh'),
  44: (code: 'AC', name: 'Acts', abbr: 'Ac'),
  45: (code: 'RO', name: 'Romans', abbr: 'Ro'),
  46: (code: '1CO', name: '1 Corinthians', abbr: '1Co'),
  47: (code: '2CO', name: '2 Corinthians', abbr: '2Co'),
  48: (code: 'GA', name: 'Galatians', abbr: 'Ga'),
  49: (code: 'EPH', name: 'Ephesians', abbr: 'Eph'),
  50: (code: 'PHP', name: 'Philippians', abbr: 'Php'),
  51: (code: 'COL', name: 'Colossians', abbr: 'Col'),
  52: (code: '1TH', name: '1 Thessalonians', abbr: '1Th'),
  53: (code: '2TH', name: '2 Thessalonians', abbr: '2Th'),
  54: (code: '1TI', name: '1 Timothy', abbr: '1Ti'),
  55: (code: '2TI', name: '2 Timothy', abbr: '2Ti'),
  56: (code: 'TIT', name: 'Titus', abbr: 'Tit'),
  57: (code: 'PHM', name: 'Philemon', abbr: 'Phm'),
  58: (code: 'HEB', name: 'Hebrews', abbr: 'Heb'),
  59: (code: 'JAS', name: 'James', abbr: 'Jas'),
  60: (code: '1PE', name: '1 Peter', abbr: '1Pe'),
  61: (code: '2PE', name: '2 Peter', abbr: '2Pe'),
  62: (code: '1JO', name: '1 John', abbr: '1Jo'),
  63: (code: '2JO', name: '2 John', abbr: '2Jo'),
  64: (code: '3JO', name: '3 John', abbr: '3Jo'),
  65: (code: 'JUDE', name: 'Jude', abbr: 'Jude'),
  66: (code: 'RE', name: 'Revelation', abbr: 'Re'),
};

const Map<int, ({String code, String name, String abbr})>
_chuvashNwtBookOverrides = <int, ({String code, String name, String abbr})>{
  1: (code: 'ПЛ', name: 'Пултарни', abbr: 'Пулт'),
  2: (code: 'ТХ', name: 'Тухни', abbr: 'Тух'),
  3: (code: 'ЛВ', name: 'Левит', abbr: 'Лев'),
  4: (code: 'ЙШ', name: 'Йыша шутлани', abbr: 'Йыш'),
  5: (code: 'СК', name: 'Саккуна астутарни', abbr: 'Сак'),
  6: (code: 'НВ', name: 'Иисус Навин', abbr: 'Нав'),
  7: (code: 'ЕР', name: 'Ертӳҫӗсен кӗнеки', abbr: 'Ерт'),
  8: (code: 'РФ', name: 'Руфь', abbr: 'Руфь'),
  9: (code: '1СМ', name: '1 Самуил', abbr: '1 Сам'),
  10: (code: '2СМ', name: '2 Самуил', abbr: '2 Сам'),
  11: (code: '1ПТ', name: '1 Патшасен', abbr: '1 Пат'),
  12: (code: '2ПТ', name: '2 Патшасен', abbr: '2 Пат'),
  13: (code: '1ҪЛ', name: '1 Ҫулсеренхи', abbr: '1 Ҫул'),
  14: (code: '2ҪЛ', name: '2 Ҫулсеренхи', abbr: '2 Ҫул'),
  15: (code: 'ЕЗ', name: 'Ездра', abbr: 'Езд'),
  16: (code: 'НЕ', name: 'Неемия', abbr: 'Неем'),
  17: (code: 'ЕС', name: 'Есфирь', abbr: 'Есф'),
  18: (code: 'ИВ', name: 'Иов', abbr: 'Иов'),
  19: (code: 'ПС', name: 'Псаломсем', abbr: 'Пс'),
  20: (code: 'ЫТ', name: 'Ытарӑшсем', abbr: 'Ытар'),
  21: (code: 'ЕК', name: 'Екклесиаст', abbr: 'Еккл'),
  22: (code: 'ЮР', name: 'Юрӑсен юрри', abbr: 'Юр'),
  23: (code: 'ИС', name: 'Исаия', abbr: 'Ис'),
  24: (code: 'ИР', name: 'Иеремия', abbr: 'Иер'),
  25: (code: 'ИХ', name: 'Иеремия хӳхлевӗ', abbr: 'И. хӳх'),
  26: (code: 'ИЗ', name: 'Иезекииль', abbr: 'Иез'),
  27: (code: 'ДН', name: 'Даниил', abbr: 'Дан'),
  28: (code: 'ОС', name: 'Осия', abbr: 'Ос'),
  29: (code: 'ИЛ', name: 'Иоиль', abbr: 'Иоил'),
  30: (code: 'АМ', name: 'Амос', abbr: 'Ам'),
  31: (code: 'АВ', name: 'Авдий', abbr: 'Авд'),
  32: (code: 'ИО', name: 'Иона', abbr: 'Иона'),
  33: (code: 'МХ', name: 'Михей', abbr: 'Мих'),
  34: (code: 'НА', name: 'Наум', abbr: 'Наум'),
  35: (code: 'АК', name: 'Аввакум', abbr: 'Авв'),
  36: (code: 'СФ', name: 'Софония', abbr: 'Соф'),
  37: (code: 'АГ', name: 'Аггей', abbr: 'Агг'),
  38: (code: 'ЗХ', name: 'Захария', abbr: 'Зах'),
  39: (code: 'МЛ', name: 'Малахия', abbr: 'Мал'),
  40: (code: 'МФ', name: 'Матфей', abbr: 'Мф'),
  41: (code: 'МР', name: 'Марк', abbr: 'Мк'),
  42: (code: 'ЛК', name: 'Лука', abbr: 'Лк'),
  43: (code: 'ИН', name: 'Иоанн', abbr: 'Ин'),
  44: (code: 'АП', name: 'Апостолсен ӗҫӗсем', abbr: 'Ап'),
  45: (code: 'РМ', name: 'Римлянсем патне', abbr: 'Рим'),
  46: (code: '1КР', name: '1 Коринфянсем патне', abbr: '1 Кор'),
  47: (code: '2КР', name: '2 Коринфянсем патне', abbr: '2 Кор'),
  48: (code: 'ГЛ', name: 'Галатсем патне', abbr: 'Гал'),
  49: (code: 'ЭФ', name: 'Эфессем патне', abbr: 'Эф'),
  50: (code: 'ФЛП', name: 'Филиппиецсем патне', abbr: 'Флп'),
  51: (code: 'КЛ', name: 'Колосссем патне', abbr: 'Кол'),
  52: (code: '1ФС', name: '1 Фессалоникисем патне', abbr: '1 Фес'),
  53: (code: '2ФС', name: '2 Фессалоникисем патне', abbr: '2 Фес'),
  54: (code: '1ТМ', name: '1 Тимофей патне', abbr: '1 Тим'),
  55: (code: '2ТМ', name: '2 Тимофей патне', abbr: '2 Тим'),
  56: (code: 'ТТ', name: 'Тит патне', abbr: 'Тит'),
  57: (code: 'ФЛМ', name: 'Филимон патне', abbr: 'Флм'),
  58: (code: 'ЕВ', name: 'Еврейсем патне', abbr: 'Евр'),
  59: (code: 'ИА', name: 'Иаков', abbr: 'Иак'),
  60: (code: '1ПР', name: '1 Пётр', abbr: '1 Пётр'),
  61: (code: '2ПР', name: '2 Пётр', abbr: '2 Пётр'),
  62: (code: '1ИН', name: '1 Иоанн', abbr: '1 Ин'),
  63: (code: '2ИН', name: '2 Иоанн', abbr: '2 Ин'),
  64: (code: '3ИН', name: '3 Иоанн', abbr: '3 Ин'),
  65: (code: 'ИУ', name: 'Иуда', abbr: 'Иуд'),
  66: (code: 'ӲЛ', name: 'Ӳлӗмхине', abbr: 'Ӳлӗм'),
};

/// Returns [book] with localized title, abbreviation, and quick-input code for
/// [translation], keeping canonical [Book.id] and [Book.chapters] stable.
Book localizeBookForTranslation(Book book, BibleTranslation translation) {
  switch (translation) {
    case BibleTranslation.nwt:
      return book;
    case BibleTranslation.synodal:
    case BibleTranslation.vostochniy:
    case BibleTranslation.srp:
      final override = _synodalBookOverrides[book.id];
      if (override == null) {
        return book;
      }
      return Book(
        id: book.id,
        code: book.code,
        name: override.name,
        chapters: book.chapters,
        abbr: override.abbr,
      );
    case BibleTranslation.nwtEn:
      final override = _englishNwtBookOverrides[book.id];
      if (override == null) {
        return book;
      }
      return Book(
        id: book.id,
        code: override.code,
        name: override.name,
        chapters: book.chapters,
        abbr: override.abbr,
      );
    case BibleTranslation.nwtCv:
    case BibleTranslation.chuvash:
      final override = _chuvashNwtBookOverrides[book.id];
      if (override == null) {
        return book;
      }
      return Book(
        id: book.id,
        code: override.code,
        name: override.name,
        chapters: book.chapters,
        abbr: override.abbr,
      );
  }
}

/// Returns a translated list of [books] for [translation].
List<Book> localizeBooksForTranslation(
  List<Book> books,
  BibleTranslation translation,
) {
  if (translation == BibleTranslation.nwt) {
    return books;
  }
  return List<Book>.unmodifiable(<Book>[
    for (final book in books) localizeBookForTranslation(book, translation),
  ]);
}
