import '../domain/app_update.dart';

/// Web build: the app is updated by reloading the page, so there is nothing
/// to check or install.
class AppUpdater {
  /// Creates an [AppUpdater].
  AppUpdater({this.repository = 'mikethefirst0/bible_quick'});

  /// owner/name of the GitHub repository with releases.
  final String repository;

  /// Web builds have no installed version to show.
  Future<String> currentVersion() async => '';

  /// Always up to date on the web.
  Future<AppRelease?> check() async => null;

  /// Not supported on the web.
  Future<Object> download(
    AppRelease release, {
    void Function(double fraction)? onProgress,
  }) => throw UnsupportedError('No APK updates on web');

  /// Not supported on the web.
  Future<bool> canInstall() async => false;

  /// Not supported on the web.
  Future<void> openInstallPermissionSettings() async {}

  /// Not supported on the web.
  Future<void> install(Object apk) async {}
}
