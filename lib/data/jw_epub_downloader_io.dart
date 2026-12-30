import 'dart:convert';
import 'dart:io';

import '../domain/jw_media_links.dart';
import '../domain/models/bible_translation.dart';

/// Downloads official New World Translation EPUB files from jw.org into the
/// app's temporary directory using `dart:io` only (no extra dependencies).
class JwEpubDownloader {
  /// Creates a [JwEpubDownloader].
  const JwEpubDownloader({this.timeout = const Duration(seconds: 30)});

  /// Connection / idle timeout.
  final Duration timeout;

  static final RegExp _safeLangPattern = RegExp(r'^[A-Za-z0-9_-]+$');
  static const int _maxApiResponseBytes = 2 * 1024 * 1024;

  /// Resolves and downloads the EPUB for [translation]; returns the local
  /// file path. [onProgress] receives `0..1`, or `null` when size is unknown.
  Future<String> download(
    BibleTranslation translation, {
    void Function(double? fraction)? onProgress,
  }) async {
    final lang = translation.jwLanguageCode;
    if (lang == null) {
      throw ArgumentError('«${translation.displayName}» нет на jw.org.');
    }
    if (!_safeLangPattern.hasMatch(lang)) {
      throw ArgumentError('Недопустимый код языка: $lang');
    }
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final link = await _resolveLink(client, lang);
      if (link.url.scheme != 'https' || link.url.host.isEmpty) {
        throw const FormatException('jw.org вернул не-HTTPS ссылку на EPUB.');
      }
      final request = await client.getUrl(link.url).timeout(timeout);
      final response = await request.close().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw HttpException('jw.org вернул код ${response.statusCode}');
      }
      final total = response.contentLength > 0
          ? response.contentLength
          : link.fileSize;
      final file = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'nwt_$lang.epub',
      );
      final partFile = File('${file.path}.part');
      final sink = partFile.openWrite();
      var received = 0;
      try {
        await for (final chunk in response.timeout(timeout)) {
          sink.add(chunk);
          received += chunk.length;
          onProgress?.call(
            total == null || total <= 0
                ? null
                : (received / total).clamp(0.0, 1.0),
          );
        }
      } finally {
        await sink.close();
      }
      if (received == 0 || (total != null && total > 0 && received != total)) {
        await _safeDelete(partFile);
        throw const HttpException('EPUB загружен не полностью.');
      }
      if (await file.exists()) {
        await file.delete();
      }
      final renamed = await partFile.rename(file.path);
      return renamed.path;
    } catch (_) {
      final partFile = File(
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'nwt_$lang.epub.part',
      );
      await _safeDelete(partFile);
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _safeDelete(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort temp cleanup.
    }
  }

  Future<JwEpubLink> _resolveLink(HttpClient client, String lang) async {
    final request = await client
        .getUrl(jwNwtEpubLinksUri(lang))
        .timeout(timeout);
    final response = await request.close().timeout(timeout);
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('jw.org API вернул код ${response.statusCode}');
    }
    final bytes = <int>[];
    await for (final chunk in response.timeout(timeout)) {
      if (bytes.length + chunk.length > _maxApiResponseBytes) {
        throw const FormatException('Ответ jw.org API слишком большой.');
      }
      bytes.addAll(chunk);
    }
    final body = utf8.decode(bytes);
    final link = parseJwEpubLink(jsonDecode(body), lang);
    if (link == null) {
      throw const FormatException('jw.org не вернул ссылку на EPUB.');
    }
    return link;
  }
}
