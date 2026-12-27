import 'models/verse.dart';

/// Pure state controller for multi-verse selection in a single chapter.
class VerseSelectionController {
  /// Creates a [VerseSelectionController], optionally seeded with [initial].
  VerseSelectionController([Iterable<int> initial = const <int>[]])
    : _selected = Set<int>.of(initial);

  final Set<int> _selected;

  /// Currently selected verse numbers as an unmodifiable set.
  Set<int> get selectedVerseNumbers => Set<int>.unmodifiable(_selected);

  /// Whether at least one verse is selected.
  bool get hasSelection => _selected.isNotEmpty;

  /// Number of selected verses.
  int get count => _selected.length;

  /// Whether [verseNumber] is currently selected.
  bool isSelected(int verseNumber) => _selected.contains(verseNumber);

  /// Toggles [verseNumber] in the selection and returns the updated set.
  Set<int> toggle(int verseNumber) {
    if (!_selected.add(verseNumber)) {
      _selected.remove(verseNumber);
    }
    return selectedVerseNumbers;
  }

  /// Replaces the selection with only [verseNumber] and returns it.
  Set<int> selectOnly(int verseNumber) {
    _selected
      ..clear()
      ..add(verseNumber);
    return selectedVerseNumbers;
  }

  /// Replaces the selection with [verseNumbers] and returns it.
  Set<int> replaceWith(Iterable<int> verseNumbers) {
    _selected
      ..clear()
      ..addAll(verseNumbers);
    return selectedVerseNumbers;
  }

  /// Selects all verses in [chapterVerses] between [startVerse] and [endVerse]
  /// inclusive, regardless of order, and returns the updated set.
  Set<int> selectRange(
    int startVerse,
    int endVerse,
    List<Verse> chapterVerses,
  ) {
    final lower = startVerse <= endVerse ? startVerse : endVerse;
    final upper = startVerse <= endVerse ? endVerse : startVerse;
    for (final verse in chapterVerses) {
      if (verse.verse >= lower && verse.verse <= upper) {
        _selected.add(verse.verse);
      }
    }
    return selectedVerseNumbers;
  }

  /// Clears all selected verses and returns an empty set.
  Set<int> clear() {
    _selected.clear();
    return selectedVerseNumbers;
  }

  /// Filters [chapterVerses] to selected verses sorted ascending by verse number.
  List<Verse> selectedVersesFrom(List<Verse> chapterVerses) {
    final result =
        chapterVerses
            .where((v) => _selected.contains(v.verse))
            .toList(growable: false)
          ..sort((a, b) => a.verse.compareTo(b.verse));
    return List<Verse>.unmodifiable(result);
  }
}
