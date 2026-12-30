import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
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
    this.timeout = const Duration(seconds: 30),
    MethodChannel? channel,
    HttpClient Function()? httpClient,
  }) : _channel =
           channel ??
           const MethodChannel('com.example.bible_quick/android_launcher'),
       _httpClient = httpClient ?? HttpClient.new;

  /// `owner/name` of the GitHub repository with releases.
  final String repository;

  /// Network connection and stream idle timeout.
  final Duration timeout;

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
    final client = _httpClient()..connectionTimeout = timeout;
    try {
      final request = await client
          .getUrl(
            Uri.parse(
              'https://api.github.com/repos/$repository/releases/latest',
            ),
          )
          .timeout(timeout);
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, 'bible_quick-updater');
      final response = await request.close().timeout(timeout);
      if (response.statusCode == 404) return null;
      if (response.statusCode != 200) {
        throw HttpException('GitHub ответил ${response.statusCode}');
      }
      final body = await response.transform(utf8.decoder).join().timeout(timeout);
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

  /// Downloads [release] into the cache atomically, reporting progress 0..1.
  Future<File> download(
    AppRelease release, {
    void Function(double fraction)? onProgress,
  }) async {
    final uri = Uri.parse(release.apkUrl);
    if (uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('Недопустимый адрес загрузки обновления');
    }
    final safeVersion = release.version.replaceAll(
      RegExp(r'[^0-9A-Za-z._-]'),
      '_',
    );
    final dir = await getTemporaryDirectory();
    await _deleteStaleUpdates(dir);
    final file = File('${dir.path}/update-$safeVersion.apk');
    final partFile = File('${file.path}.part');
    final client = _httpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      request.headers.set(HttpHeaders.userAgentHeader, 'bible_quick-updater');
      final response = await request.close().timeout(timeout);
      if (response.statusCode != 200) {
        throw HttpException('Загрузка не удалась: ${response.statusCode}');
      }
      final total = response.contentLength > 0
          ? response.contentLength
          : release.apkSize;
      final sink = partFile.openWrite();
      Digest? actualDigest;
      final digestSink = release.apkSha256 == null
          ? null
          : sha256.startChunkedConversion(
              _SingleDigestSink((digest) => actualDigest = digest),
            );
      var received = 0;
      try {
        await for (final chunk in response.timeout(timeout)) {
          sink.add(chunk);
          digestSink?.add(chunk);
          received += chunk.length;
          if (total > 0) {
            onProgress?.call((received / total).clamp(0.0, 1.0));
          }
        }
        digestSink?.close();
      } finally {
        await sink.close();
      }
      if (received == 0 || (total > 0 && received != total)) {
        throw const HttpException('Файл обновления загружен не полностью');
      }
      if (release.apkSha256 != null &&
          actualDigest?.toString().toLowerCase() != release.apkSha256) {
        throw const FormatException('Контрольная сумма APK не совпадает');
      }
      if (await file.exists()) {
        await file.delete();
      }
      return await partFile.rename(file.path);
    } catch (_) {
      if (await partFile.exists()) {
        await partFile.delete();
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _deleteStaleUpdates(Directory dir) async {
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (name.startsWith('update-') &&
            (name.endsWith('.apk') || name.endsWith('.apk.part'))) {
          await entity.delete();
        }
      }
    } catch (_) {
      // Best-effort cleanup only.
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

class _SingleDigestSink implements Sink<Digest> {
  _SingleDigestSink(this._onDigest);

  final void Function(Digest digest) _onDigest;

  @override
  void add(Digest data) => _onDigest(data);

  @override
  void close() {}
}
