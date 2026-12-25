import 'package:flutter/foundation.dart';

import '../domain/extended_mode.dart';
import '../domain/models/bible_translation.dart';

/// App-wide flag mirroring `AppSettings.extendedMode`; kept in sync by the
/// app root so pickers can hide unofficial translations.
final ValueNotifier<bool> extendedModeNotifier = ValueNotifier<bool>(false);

/// Translations currently visible in pickers and comparison sheets.
List<BibleTranslation> visibleTranslations() =>
    visibleTranslationsFor(extendedMode: extendedModeNotifier.value);

/// Test hook: treat the hidden mode as unlocked regardless of settings so
/// legacy New World Translation flows can be exercised in widget tests.
bool debugForceExtendedMode = false;

/// Import target preselected when the active translation needs no EPUB.
BibleTranslation defaultImportTranslation() => visibleTranslations().firstWhere(
  (t) => t.requiresEpubImport,
  orElse: () => BibleTranslation.vostochniy,
);
