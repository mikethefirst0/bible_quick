import 'input_controller.dart';

/// Action produced by pressing a physical keyboard key on quick scripture input.
sealed class QuickInputKeyAction {
  const QuickInputKeyAction();
}

/// Inserts a book-code character (Russian letter or leading digit `1..3`).
final class QuickInputCodeChar extends QuickInputKeyAction {
  /// Creates a [QuickInputCodeChar].
  const QuickInputCodeChar(this.char);

  /// Normalized uppercase character (`А..Я` or `1..3`).
  final String char;
}

/// Inserts a chapter or verse digit (`0..9`).
final class QuickInputDigit extends QuickInputKeyAction {
  /// Creates a [QuickInputDigit].
  const QuickInputDigit(this.digit);

  /// Numeric digit `0..9`.
  final int digit;
}

/// Switches from chapter entry to verse entry (`:` / space / separator).
final class QuickInputColon extends QuickInputKeyAction {
  /// Creates a [QuickInputColon].
  const QuickInputColon();
}

/// Deletes the last entered character or returns to the previous phase.
final class QuickInputBackspace extends QuickInputKeyAction {
  /// Creates a [QuickInputBackspace].
  const QuickInputBackspace();
}

/// Clears all entered reference input back to book selection.
final class QuickInputClear extends QuickInputKeyAction {
  /// Creates a [QuickInputClear].
  const QuickInputClear();
}

/// Confirms an ambiguous exact book code match when pressing Enter.
final class QuickInputConfirmBook extends QuickInputKeyAction {
  /// Creates a [QuickInputConfirmBook].
  const QuickInputConfirmBook();
}

/// Opens/submits the currently completed chapter or verse reference.
final class QuickInputSubmit extends QuickInputKeyAction {
  /// Creates a [QuickInputSubmit].
  const QuickInputSubmit();
}

const Map<String, String> _enToRuLayoutMap = <String, String>{
  'q': 'Й',
  'w': 'Ц',
  'e': 'У',
  'r': 'К',
  't': 'Е',
  'y': 'Н',
  'u': 'Г',
  'i': 'Ш',
  'o': 'Щ',
  'p': 'З',
  '[': 'Х',
  '{': 'Х',
  ']': 'Ъ',
  '}': 'Ъ',
  'a': 'Ф',
  's': 'Ы',
  'd': 'В',
  'f': 'А',
  'g': 'П',
  'h': 'Р',
  'j': 'О',
  'k': 'Л',
  'l': 'Д',
  ';': 'Ж',
  "'": 'Э',
  '"': 'Э',
  'z': 'Я',
  'x': 'Ч',
  'c': 'С',
  'v': 'М',
  'b': 'И',
  'n': 'Т',
  'm': 'Ь',
  ',': 'Б',
  '<': 'Б',
  '.': 'Ю',
  '>': 'Ю',
  '`': 'Е',
  '~': 'Е',
};

/// Maps a physical keyboard press into a [QuickInputKeyAction] using [state].
///
/// Modifier-assisted shortcuts (`Ctrl`, `Alt`, `Meta`) always return `null` so
/// browser/system shortcuts continue working normally.
QuickInputKeyAction? mapHardwareKeyToQuickInputAction({
  required InputState state,
  required String? character,
  required bool isEnter,
  required bool isBackspace,
  required bool isEscape,
  required bool isSpace,
  required bool hasModifierKey,
}) {
  if (hasModifierKey) {
    return null;
  }
  if (isEscape) {
    return const QuickInputClear();
  }
  if (isBackspace) {
    return const QuickInputBackspace();
  }
  if (isEnter) {
    if (state.canSubmit) {
      return const QuickInputSubmit();
    }
    if (state.canConfirmBook) {
      return const QuickInputConfirmBook();
    }
    return null;
  }
  if (isSpace) {
    return state.canEnterColon ? const QuickInputColon() : null;
  }

  final raw = character;
  if (raw == null || raw.isEmpty) {
    return null;
  }

  if (raw.length == 1) {
    final codeUnit = raw.codeUnitAt(0);
    if (codeUnit >= 0x30 && codeUnit <= 0x39) {
      final digit = codeUnit - 0x30;
      return state.phase == InputPhase.selectingBook
          ? QuickInputCodeChar(raw)
          : QuickInputDigit(digit);
    }
  }

  if (state.phase != InputPhase.selectingBook) {
    // Also accepted right after an automatic ':' (e.g. typing "Мф 28:19").
    if ((raw == ':' || raw == ';' || raw == '.' || raw == '/') &&
        state.canEnterColon) {
      return const QuickInputColon();
    }
    return null;
  }

  if (state.phase == InputPhase.selectingBook) {
    final upper = raw.trim().toUpperCase();
    if (upper.length == 1 && state.allowedCodeKeys.contains(upper)) {
      return QuickInputCodeChar(upper);
    }
    final normalizedRu = _normalizeCyrillicLetter(raw);
    if (normalizedRu != null) {
      return QuickInputCodeChar(normalizedRu);
    }
    final mappedFromEn = _enToRuLayoutMap[raw.toLowerCase()];
    if (mappedFromEn != null) {
      return QuickInputCodeChar(mappedFromEn);
    }
  }

  return null;
}

String? _normalizeCyrillicLetter(String raw) {
  final upper = raw.trim().toUpperCase();
  if (upper.length != 1) {
    return null;
  }
  if (upper == 'Ё') {
    return 'Е';
  }
  final unit = upper.codeUnitAt(0);
  // Cyrillic А (0x0410) .. Я (0x042F) and Chuvash Ӑ, Ӗ, Ҫ, Ӳ.
  if ((unit >= 0x0410 && unit <= 0x042F) ||
      upper == 'Ӑ' ||
      upper == 'Ӗ' ||
      upper == 'Ҫ' ||
      upper == 'Ӳ') {
    return upper;
  }
  return null;
}
