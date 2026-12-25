import 'book_abbreviations.dart';
import 'book_catalog_translation.dart';
import 'input_controller.dart';
import 'models/bible_translation.dart';
import 'models/book.dart';
import 'versification_mapper.dart';

/// One entry of the prepared «список стихов» (verses for a meeting or talk).
///
/// Coordinates use the canonical (NWT) numbering, like bookmarks, so the
/// list survives a translation switch.
class VerseListItem {
  /// Creates a [VerseListItem].
  const VerseListItem({
    required this.bookId,
    required this.chapter,
    this.verse,
    this.span = 0,
  });

  /// Canonical book ID (`1..66`).
  final int bookId;

  /// Chapter in canonical numbering.
  final int chapter;

  /// First verse in canonical numbering; `null` means the whole chapter.
  final int? verse;

  /// Number of extra verses after [verse] (`0` for a single verse).
  final int span;

  @override
  bool operator ==(Object other) =>
      other is VerseListItem &&
      other.bookId == bookId &&
      other.chapter == chapter &&
      other.verse == verse &&
      other.span == span;

  @override
  int get hashCode => Object.hash(bookId, chapter, verse, span);

  @override
  String toString() => 'VerseListItem($bookId $chapter:$verse+$span)';
}

/// Where a [VerseListItem] opens in the active translation.
typedef VerseListTarget = ({Book book, int chapter, int? verse, int? endVerse});

/// Serializes [items] as `book.chapter.verse.span;…` (`verse` 0 = chapter).
String encodeVerseList(List<VerseListItem> items) => items
    .map((i) => '${i.bookId}.${i.chapter}.${i.verse ?? 0}.${i.span}')
    .join(';');

/// Parses the output of [encodeVerseList]; malformed entries are skipped.
List<VerseListItem> decodeVerseList(String? raw) {
  final result = <VerseListItem>[];
  if (raw == null || raw.isEmpty) return result;
  for (final entry in raw.split(';')) {
    final parts = entry.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.contains(null)) continue;
    final bookId = parts[0]!;
    final chapter = parts[1]!;
    final verse = parts[2]!;
    final span = parts[3]!;
    if (bookId < 1 || bookId > 66 || chapter < 1 || verse < 0 || span < 0) {
      continue;
    }
    result.add(
      VerseListItem(
        bookId: bookId,
        chapter: chapter,
        verse: verse == 0 ? null : verse,
        span: verse == 0 ? 0 : span,
      ),
    );
  }
  return result;
}

/// Appends [item] unless it repeats the last entry (accidental double tap).
List<VerseListItem> addToVerseList(
  List<VerseListItem> items,
  VerseListItem item,
) {
  if (items.isNotEmpty && items.last == item) return items;
  return <VerseListItem>[...items, item];
}

/// Removes the entry at [index]; an invalid index leaves the list as is.
List<VerseListItem> removeFromVerseList(List<VerseListItem> items, int index) {
  if (index < 0 || index >= items.length) return items;
  return <VerseListItem>[...items]..removeAt(index);
}

/// Moves the entry at [from] so that it ends up at index [to].
List<VerseListItem> moveInVerseList(
  List<VerseListItem> items,
  int from,
  int to,
) {
  if (from < 0 || from >= items.length) return items;
  final target = to.clamp(0, items.length - 1);
  if (target == from) return items;
  final copy = <VerseListItem>[...items];
  copy.insert(target, copy.removeAt(from));
  return copy;
}

/// Converts a typed [reference] of translation [from] into a list entry.
VerseListItem verseListItemFromReference(
  ScriptureReference reference, {
  required BibleTranslation from,
}) {
  final verse = reference.verse;
  final canonical = convertVerseReference(
    VerseRef(
      bookId: reference.book.id,
      chapter: reference.chapter,
      verse: verse ?? 1,
    ),
    from: from,
    to: BibleTranslation.nwt,
  );
  final end = reference.endVerse;
  return VerseListItem(
    bookId: canonical.bookId,
    chapter: canonical.chapter,
    verse: verse == null ? null : canonical.verse,
    span: verse != null && end != null && end > verse ? end - verse : 0,
  );
}

/// Resolves [item] for [translation]; `null` when the book is unknown.
VerseListTarget? resolveVerseListItem(
  VerseListItem item, {
  required List<Book> books,
  required BibleTranslation translation,
}) {
  final mapped = convertVerseReference(
    VerseRef(
      bookId: item.bookId,
      chapter: item.chapter,
      verse: item.verse ?? 1,
    ),
    from: BibleTranslation.nwt,
    to: translation,
  );
  for (final book in books) {
    if (book.id != mapped.bookId) continue;
    final verse = item.verse == null ? null : mapped.verse;
    return (
      book: localizeBookForTranslation(book, translation),
      chapter: mapped.chapter,
      verse: verse,
      endVerse: verse != null && item.span > 0 ? verse + item.span : null,
    );
  }
  return null;
}

/// Short label such as «Ин 3:16», «Рим 5:8-10» or «Пс 23».
String verseListLabel(VerseListTarget target, {bool fullName = false}) {
  final name = fullName ? target.book.name : bookAbbreviationFor(target.book);
  final verse = target.verse;
  if (verse == null) return '$name ${target.chapter}';
  final end = target.endVerse;
  return end == null
      ? '$name ${target.chapter}:$verse'
      : '$name ${target.chapter}:$verse-$end';
}
