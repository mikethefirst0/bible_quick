import 'package:flutter/foundation.dart';

import '../domain/models/verse.dart';
import '../domain/verse_selection_controller.dart';

/// [ValueNotifier] adapter around [VerseSelectionController] for reader UI.
class VerseSelectionNotifier extends ValueNotifier<Set<int>> {
  /// Creates a [VerseSelectionNotifier].
  VerseSelectionNotifier([VerseSelectionController? controller])
    : _controller = controller ?? VerseSelectionController(),
      super((controller ?? VerseSelectionController()).selectedVerseNumbers);

  final VerseSelectionController _controller;

  /// Whether [verseNumber] is currently selected.
  bool isSelected(int verseNumber) => _controller.isSelected(verseNumber);

  /// Toggles [verseNumber] and notifies listeners.
  void toggle(int verseNumber) {
    value = _controller.toggle(verseNumber);
  }

  /// Replaces current selection with [verseNumber] and notifies listeners.
  void selectOnly(int verseNumber) {
    value = _controller.selectOnly(verseNumber);
  }

  /// Replaces current selection with [verseNumbers] and notifies listeners.
  void replaceWith(Iterable<int> verseNumbers) {
    value = _controller.replaceWith(verseNumbers);
  }

  /// Selects all verses in [chapterVerses] between [startVerse] and [endVerse].
  void selectRange(int startVerse, int endVerse, List<Verse> chapterVerses) {
    value = _controller.selectRange(startVerse, endVerse, chapterVerses);
  }

  /// Clears all selected verses and notifies listeners.
  void clear() {
    if (!_controller.hasSelection) {
      return;
    }
    value = _controller.clear();
  }

  /// Returns selected [Verse] entries from [chapterVerses] sorted ascending.
  List<Verse> selectedVersesFrom(List<Verse> chapterVerses) =>
      _controller.selectedVersesFrom(chapterVerses);
}
