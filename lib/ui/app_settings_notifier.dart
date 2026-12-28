import 'package:flutter/foundation.dart';

import '../data/bible_repository.dart';
import '../domain/models/app_settings.dart';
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
}
