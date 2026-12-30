import 'package:flutter/foundation.dart';

import '../data/bible_repository.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/home_verse.dart';
import 'haptics.dart';

/// [ValueNotifier] synchronizing persisted [AppSettings] with SQLite.
class AppSettingsNotifier extends ValueNotifier<AppSettings> {
  /// Creates an [AppSettingsNotifier] backed by [repository].
  AppSettingsNotifier(
    this.repository, [
    AppSettings initial = const AppSettings(),
  ]) : super(initial) {
    _applyHaptics(initial);
  }

  /// SQLite repository persisting settings in `app_settings`.
  final BibleRepository repository;

  void _applyHaptics(AppSettings settings) {
    AppHaptics.enabled = settings.hapticsEnabled;
  }

  /// Loads persisted settings from SQLite and updates listeners.
  Future<void> load() async {
    final loaded = await repository.loadSettings();
    _applyHaptics(loaded);
    value = loaded;
  }

  /// Updates the active settings immediately and persists them to SQLite.
  Future<void> update(AppSettings next) async {
    _applyHaptics(next);
    value = next;
    await repository.saveSettings(next);
  }

  /// Turns the «выбор книги из списка» mode on or off.
  ///
  /// This is the single source of truth for the book-picker toggle on the
  /// input card and the matching switch in Settings. Enabling the book list
  /// turns off «ввод по номеру книги», so the two advanced modes never stay
  /// on together.
  Future<void> setBookGridInput(bool enabled) => update(
    value.copyWith(
      bookGridInput: enabled,
      bookNumberInput: enabled ? false : null,
    ),
  );

  /// Turns the «ввод по номеру книги» mode on or off.
  ///
  /// Enabling it turns off «выбор книги из списка».
  Future<void> setBookNumberInput(bool enabled) => update(
    value.copyWith(
      bookNumberInput: enabled,
      bookGridInput: enabled ? false : null,
    ),
  );

  /// Flips «выбор книги из списка»; used by the picker toggle on the input
  /// card.
  Future<void> toggleBookGridInput() => setBookGridInput(!value.bookGridInput);

  /// Opens or closes the «Частые» panel in the book picker.
  ///
  /// The state is persisted with the other app settings, so the picker opens
  /// with the same panel state on the next launch.
  Future<void> setFrequentBooksExpanded(bool expanded) =>
      update(value.copyWith(frequentBooksExpanded: expanded));

  /// Flips the «Частые» panel; used by its chevron header in the book picker.
  Future<void> toggleFrequentBooksExpanded() =>
      setFrequentBooksExpanded(!value.frequentBooksExpanded);

  /// Turns automatic verse text insertion in the notebook editor on or off.
  ///
  /// This is the single source of truth shared by the Settings switch and
  /// the editor overflow menu.
  Future<void> setNotebookAutoVerseText(bool enabled) =>
      update(value.copyWith(notebookAutoVerseText: enabled));

  /// Turns tappable scripture links inside records on or off.
  ///
  /// Shared by the Settings switch, record cards and the record editor.
  Future<void> setNotebookLiveLinks(bool enabled) =>
      update(value.copyWith(notebookLiveLinks: enabled));

  /// Chooses which verse the home screen card shows.
  Future<void> setHomeVerseSource(HomeVerseSource source) =>
      update(value.copyWith(homeVerseSource: source));

  /// Stores or clears (`null`) the favourite verse in canonical NWT
  /// coordinates.
  Future<void> setFavouriteVerse(FavouriteVerse? verse) =>
      update(value.copyWith(favouriteVerse: verse));
}
