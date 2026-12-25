import 'package:material_ui/material_ui.dart';

import '../domain/input_controller.dart';
import '../domain/models/book.dart';

/// [ValueNotifier] wrapper around pure [InputController] for UI binding.
class InputControllerNotifier extends ValueNotifier<InputState> {
  /// Creates an [InputControllerNotifier] backed by [_controller].
  InputControllerNotifier(this._controller) : super(_controller.state);

  final InputController _controller;

  /// Catalog of books managed by the controller.
  List<Book> get books => _controller.books;

  /// Handles a letter or leading book-number press.
  void inputCodeChar(String char) {
    value = _controller.inputCodeChar(char);
  }

  /// Confirms an ambiguous exact book code match.
  void confirmBook() {
    value = _controller.confirmBook();
  }

  /// Directly selects [book] and transitions to chapter entry.
  void selectBook(Book book) {
    value = _controller.selectBook(book);
  }

  /// Picks a chapter in one tap (chapter grid).
  void selectChapter(int chapter) {
    value = _controller.selectChapter(chapter);
  }

  /// Picks a verse in one tap (verse grid).
  void selectVerse(int verse) {
    value = _controller.selectVerse(verse);
  }

  /// Picks a verse range between two tapped tiles (verse grid).
  void selectVerseRange(int first, int last) {
    value = _controller.selectVerseRange(first, last);
  }

  /// Handles a digit press (`0..9`).
  void inputDigit(int digit) {
    value = _controller.inputDigit(digit);
  }

  /// Switches from chapter entry to verse entry.
  void inputColon() {
    value = _controller.inputColon();
  }

  /// Inserts `-` during verse entry for multi-verse range answers.
  void inputDash() {
    value = _controller.inputDash();
  }

  /// Removes the last entered character or steps back a phase.
  void backspace() {
    value = _controller.backspace();
  }

  /// Resets input back to initial book selection.
  void clear() {
    value = _controller.clear();
  }

  /// Replaces the known per-chapter maximum verse bounds and refreshes state.
  void updateMaxVersesByChapter(ChapterVerseCounts counts) {
    value = _controller.updateMaxVersesByChapter(counts);
  }

  /// Validates and returns the completed reference, updating [value] on error.
  ScriptureReference? submit() {
    final reference = _controller.submit();
    value = _controller.state;
    return reference;
  }
}
