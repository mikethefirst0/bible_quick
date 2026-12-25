import 'package:flutter/foundation.dart';

import '../data/bible_repository.dart';
import '../domain/models/app_settings.dart';

/// [ValueNotifier] synchronizing persisted [AppSettings] with SQLite.
class AppSettingsNotifier extends ValueNotifier<AppSettings> {
  /// Creates an [AppSettingsNotifier] backed by [repository].
  AppSettingsNotifier(
    this.repository, [
    AppSettings initial = const AppSettings(),
  ]) : super(initial);

  /// SQLite repository persisting settings in `app_settings`.
  final BibleRepository repository;

  /// Loads persisted settings from SQLite and updates listeners.
  Future<void> load() async {
    value = await repository.loadSettings();
  }

  /// Updates the active settings immediately and persists them to SQLite.
  Future<void> update(AppSettings next) async {
    value = next;
    await repository.saveSettings(next);
  }
}
