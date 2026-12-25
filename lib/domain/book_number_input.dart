/// Pure helpers for the optional «ввод по номеру книги» mode: the user types
/// the canonical book number (1 = Бытие … 66 = Откровение), then chapter and
/// verse as usual.
abstract final class BookNumberInput {
  /// Highest canonical book number.
  static const int maxBook = 66;

  /// Digits that keep [buffer] a valid book-number prefix.
  static Set<int> allowedDigits(String buffer) {
    final result = <int>{};
    for (var d = 0; d <= 9; d++) {
      if (buffer.isEmpty && d == 0) continue;
      final value = int.parse('$buffer$d');
      if (value >= 1 && value <= maxBook) result.add(d);
    }
    return result;
  }

  /// Book number typed so far, or `null` when [buffer] is empty/invalid.
  static int? bookNumber(String buffer) {
    final value = int.tryParse(buffer);
    if (value == null || value < 1 || value > maxBook) return null;
    return value;
  }

  /// Whether [buffer] already names exactly one book (no longer number can
  /// start with it), so the UI may advance to the chapter without a tap.
  static bool isComplete(String buffer) =>
      bookNumber(buffer) != null && allowedDigits(buffer).isEmpty;
}
