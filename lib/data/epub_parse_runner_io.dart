import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../domain/custom_bible_epub_parser.dart';
import '../domain/epub_import_models.dart';
import '../domain/epub_parser.dart';
import '../domain/epub_translation_detector.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/book.dart';

/// Parses an EPUB file at [epubFilePath] inside a background [Isolate.run].
Future<ParsedEpub> parseEpubFileInBackground(
  String epubFilePath,
  List<Book> expectedBooks, {
  bool allowPartialBooks = false,
  CustomEpubFormat? customFormat,
  void Function(EpubImportProgress)? onProgress,
}) {
  return _runWithProgress<ParsedEpub>(
    onProgress: onProgress,
    worker: (sendPort) => Isolate.run(
      () => _parseFileInIsolate(
        epubFilePath,
        expectedBooks,
        allowPartialBooks,
        customFormat,
        sendPort,
      ),
    ),
  );
}

/// Parses raw [epubBytes] inside a background [Isolate.run].
Future<ParsedEpub> parseEpubBytesInBackground(
  Uint8List epubBytes,
  List<Book> expectedBooks, {
  bool allowPartialBooks = false,
  CustomEpubFormat? customFormat,
  void Function(EpubImportProgress)? onProgress,
}) {
  return _runWithProgress<ParsedEpub>(
    onProgress: onProgress,
    worker: (sendPort) => Isolate.run(
      () => _parseBytesInIsolate(
        epubBytes,
        expectedBooks,
        allowPartialBooks,
        customFormat,
        sendPort,
      ),
    ),
  );
}

Future<T> _runWithProgress<T>({
  required void Function(EpubImportProgress)? onProgress,
  required Future<T> Function(SendPort sendPort) worker,
}) async {
  final receivePort = ReceivePort();
  StreamSubscription<dynamic>? subscription;
  if (onProgress != null) {
    subscription = receivePort.listen((message) {
      if (message is EpubImportProgress) {
        onProgress(message);
      }
    });
  }

  try {
    return await worker(receivePort.sendPort);
  } finally {
    await subscription?.cancel();
    receivePort.close();
  }
}

ParsedEpub _parseFileInIsolate(
  String epubFilePath,
  List<Book> expectedBooks,
  bool allowPartialBooks,
  CustomEpubFormat? customFormat,
  SendPort sendPort,
) {
  final bytes = File(epubFilePath).readAsBytesSync();
  return _parseAny(
    bytes,
    expectedBooks,
    allowPartialBooks,
    customFormat,
    sendPort,
  );
}

ParsedEpub _parseAny(
  Uint8List bytes,
  List<Book> expectedBooks,
  bool allowPartialBooks,
  CustomEpubFormat? customFormat,
  SendPort sendPort,
) {
  if (customFormat != null) {
    return parseCustomBibleEpubBytes(
      bytes,
      format: customFormat,
      expectedBooks: expectedBooks,
      onProgress: sendPort.send,
    );
  }
  return parseEpubBytes(
    bytes,
    expectedBooks: expectedBooks,
    allowPartialBooks: allowPartialBooks,
    onProgress: sendPort.send,
  );
}

ParsedEpub _parseBytesInIsolate(
  Uint8List epubBytes,
  List<Book> expectedBooks,
  bool allowPartialBooks,
  CustomEpubFormat? customFormat,
  SendPort sendPort,
) {
  return _parseAny(
    epubBytes,
    expectedBooks,
    allowPartialBooks,
    customFormat,
    sendPort,
  );
}

/// Detects the translation of the EPUB at [epubFilePath] in [Isolate.run].
Future<BibleTranslation?> detectEpubTranslationFileInBackground(
  String epubFilePath,
) => Isolate.run(
  () => detectEpubTranslation(File(epubFilePath).readAsBytesSync()),
);

/// Detects the translation of raw [epubBytes] in [Isolate.run].
Future<BibleTranslation?> detectEpubTranslationBytesInBackground(
  Uint8List epubBytes,
) => Isolate.run(() => detectEpubTranslation(epubBytes));
