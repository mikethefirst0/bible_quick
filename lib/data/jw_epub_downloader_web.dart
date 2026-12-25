import '../domain/models/bible_translation.dart';

/// Web stub: direct jw.org downloads are not supported in the browser build.
class JwEpubDownloader {
  /// Creates a [JwEpubDownloader].
  const JwEpubDownloader();

  /// Always throws on web.
  Future<String> download(
    BibleTranslation translation, {
    void Function(double? fraction)? onProgress,
  }) {
    throw UnsupportedError('Загрузка с jw.org недоступна в веб-версии.');
  }
}
