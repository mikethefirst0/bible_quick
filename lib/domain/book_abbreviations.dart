import 'models/book.dart';

/// Standard Russian display abbreviations for canonical book IDs 1..66.
const Map<int, String> defaultBookAbbreviations = <int, String>{
  1: 'Бт',
  2: 'Исх',
  3: 'Лев',
  4: 'Чис',
  5: 'Вт',
  6: 'Нав',
  7: 'Суд',
  8: 'Руфь',
  9: '1 Сам',
  10: '2 Сам',
  11: '1 Цар',
  12: '2 Цар',
  13: '1 Лет',
  14: '2 Лет',
  15: 'Езд',
  16: 'Неем',
  17: 'Есф',
  18: 'Иов',
  19: 'Пс',
  20: 'Притч',
  21: 'Эккл',
  22: 'Песн',
  23: 'Ис',
  24: 'Иер',
  25: 'Плач',
  26: 'Иез',
  27: 'Дан',
  28: 'Ос',
  29: 'Иоиль',
  30: 'Ам',
  31: 'Авд',
  32: 'Ион',
  33: 'Мих',
  34: 'Наум',
  35: 'Авв',
  36: 'Соф',
  37: 'Агг',
  38: 'Зах',
  39: 'Мал',
  40: 'Мф',
  41: 'Мк',
  42: 'Лк',
  43: 'Ин',
  44: 'Деян',
  45: 'Рим',
  46: '1 Кор',
  47: '2 Кор',
  48: 'Гал',
  49: 'Эф',
  50: 'Флп',
  51: 'Кол',
  52: '1 Фес',
  53: '2 Фес',
  54: '1 Тим',
  55: '2 Тим',
  56: 'Тит',
  57: 'Флм',
  58: 'Евр',
  59: 'Иак',
  60: '1 Пет',
  61: '2 Пет',
  62: '1 Ин',
  63: '2 Ин',
  64: '3 Ин',
  65: 'Иуд',
  66: 'Отк',
};

/// Resolves the display abbreviation for [book].
///
/// Returns [overrideAbbr] (trimmed) when non-null and non-empty; otherwise uses
/// [Book.abbr], falling back to [defaultBookAbbreviations] and finally
/// [Book.code].
String bookAbbreviationFor(Book book, {String? overrideAbbr}) {
  final trimmedOverride = overrideAbbr?.trim();
  if (trimmedOverride != null && trimmedOverride.isNotEmpty) {
    return trimmedOverride;
  }
  final bookAbbr = book.abbr.trim();
  if (bookAbbr.isNotEmpty) {
    return bookAbbr;
  }
  return defaultBookAbbreviations[book.id] ?? book.code;
}
