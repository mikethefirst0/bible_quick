import 'models/bible_translation.dart';

/// Number of consecutive taps on the app's Bible icon that toggles the
/// extended (hidden) translations mode.
const int extendedModeTapCount = 15;

/// Maximum pause between taps before the counter starts over.
const Duration extendedModeTapWindow = Duration(milliseconds: 1500);

/// Translations shown in the UI. Without [extendedMode] only the official
/// built-in translations are listed; the New World Translation editions
/// (RU/EN/CV) appear only after the hidden mode is unlocked.
List<BibleTranslation> visibleTranslationsFor({required bool extendedMode}) {
  return List<BibleTranslation>.unmodifiable(
    BibleTranslation.values.where((t) => extendedMode || t.isOfficial),
  );
}

/// Pure tap counter for the hidden-mode gesture.
class SecretTapCounter {
  /// Creates a [SecretTapCounter].
  SecretTapCounter({
    this.requiredTaps = extendedModeTapCount,
    this.window = extendedModeTapWindow,
  });

  /// Taps needed to trigger.
  final int requiredTaps;

  /// Maximum gap between taps.
  final Duration window;

  int _count = 0;
  DateTime? _last;

  /// Current streak length.
  int get count => _count;

  /// Registers a tap at [now]; returns `true` exactly when the streak
  /// reaches [requiredTaps] (the counter then resets).
  bool registerTap(DateTime now) {
    final last = _last;
    if (last == null || now.difference(last) > window) {
      _count = 0;
    }
    _last = now;
    _count++;
    if (_count >= requiredTaps) {
      _count = 0;
      _last = null;
      return true;
    }
    return false;
  }
}
