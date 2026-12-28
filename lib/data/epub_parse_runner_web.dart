import 'dart:typed_data';

import '../domain/custom_bible_epub_parser.dart';
import '../domain/epub_import_models.dart';
import '../domain/epub_parser.dart';
import '../domain/epub_translation_detector.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/book.dart';

/// File-path EPUB import is unavailable on browser platforms where files arrive
/// directly as in-memory byte arrays.
Future<ParsedEpub> parseEpubFileInBackground(
  String epubFilePath,
  List<Book> expectedBooks, {
  bool allowPartialBooks = false,
  CustomEpubFormat? customFormat,
  void Function(EpubImportProgress)? onProgress,
}) {
  throw UnsupportedError(
    'Импорт по локальному пути недоступен в браузере; используйте байты файла.',
  );
}

/// Parses raw [epubBytes] in the browser after yielding a frame so progress UI updates.
Future<ParsedEpub> parseEpubBytesInBackground(
  Uint8List epubBytes,
  List<Book> expectedBooks, {
  bool allowPartialBooks = false,
  CustomEpubFormat? customFormat,
  void Function(EpubImportProgress)? onProgress,
}) async {
  await Future<void>.delayed(const Duration(milliseconds: 16));
  if (customFormat != null) {
    return parseCustomBibleEpubBytes(
      epubBytes,
      format: customFormat,
      expectedBooks: expectedBooks,
      onProgress: onProgress,
    );
  }
  return parseEpubBytes(
    epubBytes,
    expectedBooks: expectedBooks,
    allowPartialBooks: allowPartialBooks,
    onProgress: onProgress,
  );
}

/// File-path detection is unavailable in the browser.
Future<BibleTranslation?> detectEpubTranslationFileInBackground(
  String epubFilePath,
) {
  throw UnsupportedError('Импорт по локальному пути недоступен в браузере.');
}

/// Detects the translation of raw [epubBytes].
Future<BibleTranslation?> detectEpubTranslationBytesInBackground(
  Uint8List epubBytes,
) async => detectEpubTranslation(epubBytes);
