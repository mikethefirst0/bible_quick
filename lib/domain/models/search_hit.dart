import 'book.dart';
import 'verse.dart';

/// Search result pairing a matched [verse] with its owning [book].
class SearchHit {
  /// Creates a [SearchHit].
  const SearchHit({required this.book, required this.verse});

  /// Book containing [verse].
  final Book book;

  /// Matched verse.
  final Verse verse;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SearchHit && other.book == book && other.verse == verse;
  }

  @override
  int get hashCode => Object.hash(book, verse);

  @override
  String toString() => 'SearchHit(book: ${book.abbr}, verse: $verse)';
}
