import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/app_update.dart';

/// Checks GitHub Releases for a newer APK, downloads and installs it.
///
/// Only Android is supported; on other platforms [check] returns `null`.
class AppUpdater {
  /// Creates an [AppUpdater].
  AppUpdater({
    this.repository = 'mikethefirst0/bible_quick',
    MethodChannel? channel,
    HttpClient Function()? httpClient,
  }) : _channel =
           channel ??
           const MethodChannel('com.example.bible_quick/android_launcher'),
       _httpClient = httpClient ?? HttpClient.new;

  /// `owner/name` of the GitHub repository with releases.
  final String repository;

  final MethodChannel _channel;
  final HttpClient Function() _httpClient;

  /// Installed version name, e.g. `1.5.0`.
  Future<String> currentVersion() async {
    final info = await _info();
    return info['versionName'] as String? ?? '0.0.0';
  }

  Future<Map<Object?, Object?>> _info() async {
    final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
      'appUpdateInfo',
    );
    return raw ?? const <Object?, Object?>{};
  }

  /// Returns a newer release for this device, or `null` when up to date.
  /// Throws on network errors.
  Future<AppRelease?> check() async {
    if (!Platform.isAndroid) return null;
    final info = await _info();
    final current = info['versionName'] as String? ?? '0.0.0';
    final abis = <String>[
      for (final a in (info['abis'] as List<Object?>? ?? const <Object?>[]))
        if (a is String) a,
    ];
    final client = _httpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(
        Uri.parse('https://api.github.com/repos/$repository/releases/latest'),
      );
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'bible_quick-updater');
      final response = await request.close();
      if (response.statusCode == 404) return null;
      if (response.statusCode != 200) {
        throw HttpException('GitHub ответил ${response.statusCode}');
      }
      final body = await response.transform(utf8.decoder).join();
      final json = jsonDecode(body);
      if (json is! Map) return null;
      return parseNewerRelease(
        json.cast<String, Object?>(),
        currentVersion: current,
        deviceAbis: abis,
      );
    } finally {
      client.close(force: true);
    }
  }

  /// Downloads [release] into the cache, reporting progress 0..1.
  Future<File> download(
    AppRelease release, {
    void Function(double fraction)? onProgress,
  }) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/update-${release.version}.apk');
    final client = _httpClient();
    try {
      final request = await client.getUrl(Uri.parse(release.apkUrl));
      request.headers.set(HttpHeaders.userAgentHeader, 'bible_quick-updater');
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('Загрузка не удалась: ${response.statusCode}');
      }
      final total = response.contentLength > 0
          ? response.contentLength
          : release.apkSize;
      final sink = file.openWrite();
      var received = 0;
      await for (final chunk in response) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) onProgress?.call(received / total);
      }
      await sink.close();
      return file;
    } finally {
      client.close(force: true);
    }
  }

  /// Whether Android allows this app to install packages.
  Future<bool> canInstall() async => (await _info())['canInstall'] == true;

  /// Opens the system screen that grants «install unknown apps».
  Future<void> openInstallPermissionSettings() =>
      _channel.invokeMethod<void>('openInstallPermissionSettings');

  /// Hands [apk] to the system installer; Android asks for confirmation.
  Future<void> install(File apk) => _channel.invokeMethod<void>(
    'installApk',
    <String, Object?>{'path': apk.path},
  );
}
