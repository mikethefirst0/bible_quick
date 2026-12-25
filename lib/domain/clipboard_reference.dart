import 'input_controller.dart';
import 'models/book.dart';

final RegExp _referenceInText = RegExp(
  r'(?:([1-4])\s?)?(\p{L}+(?:\s\p{L}+){0,2})\.?\s*(\d{1,3})'
  r'(?:\s*:\s*(\d{1,3})(?:\s*[-–—]\s*(\d{1,3}))?)?',
  unicode: true,
);
final RegExp _spaces = RegExp(r'\s+');

String _bookKey(String value) => value
    .toLowerCase()
    .replaceAll('ё', 'е')
    .replaceAll('.', '')
    .replaceAll(_spaces, '');

/// Finds the first scripture reference inside arbitrary [text] (for example
/// copied from a message: «см. Ин 3:16», «1 Коринфянам 13:4-7», «Пс 23»).
///
/// Books are matched by name, abbreviation or code of [books] (the catalogue
/// of the active translation). Returns `null` when nothing valid is found.
ScriptureReference? findReferenceInText(
  String text,
  List<Book> books, {
  ChapterVerseCounts maxVersesByChapter =
      const <({int bookId, int chapter}), int>{},
}) {
  if (text.trim().isEmpty) return null;
  final lookup = <String, Book>{};
  for (final book in books) {
    lookup[_bookKey(book.abbr)] = book;
    lookup[_bookKey(book.code)] = book;
  }
  for (final book in books) {
    lookup.putIfAbsent(_bookKey(book.name), () => book);
  }

  // A rejected candidate may have swallowed the start of the real one
  // («в 3 Иоанна 1:4» first reads as «в 3»), so the scan resumes right
  // after the first word of the rejected candidate, not after its end.
  var position = 0;
  while (position < text.length) {
    final matches = _referenceInText.allMatches(text, position);
    if (matches.isEmpty) break;
    final match = matches.first;
    final wordEnd = text.indexOf(_spaces, match.start);
    position = wordEnd > match.start ? wordEnd : match.start + 1;
    final number = match.group(1);
    final words = match.group(2)!.split(_spaces);
    // «читай Иоанна 3:16»: try the longest tail of words first.
    Book? book;
    for (var take = words.length; take >= 1 && book == null; take--) {
      final tail = words.sublist(words.length - take).join();
      // A leading «1»–«4» belongs to the book only next to its first word.
      if (number != null && take == words.length) {
        book = lookup[_bookKey('$number$tail')];
      }
      book ??= lookup[_bookKey(tail)];
    }
    if (book == null) continue;

    final chapter = int.parse(match.group(3)!);
    if (chapter < 1 || chapter > book.chapters) continue;
    final maxVerse = maxVersesByChapter[(bookId: book.id, chapter: chapter)];
    final rawVerse = match.group(4);
    if (rawVerse == null) {
      return ScriptureReference(book: book, chapter: chapter);
    }
    final verse = int.parse(rawVerse);
    if (verse < 1 || (maxVerse != null && verse > maxVerse)) continue;
    final rawEnd = match.group(5);
    final end = rawEnd == null ? null : int.parse(rawEnd);
    final validEnd =
        end != null && end > verse && (maxVerse == null || end <= maxVerse);
    return ScriptureReference(
      book: book,
      chapter: chapter,
      verse: verse,
      endVerse: validEnd ? end : null,
    );
  }
  return null;
}
