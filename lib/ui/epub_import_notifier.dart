import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../data/epub_importer.dart';
import '../data/epub_parse_runner.dart';
import '../data/local_file_exists.dart';
import '../domain/models/bible_translation.dart';
import 'haptics.dart';

/// Selected EPUB source backed by either a local file [path] or raw [bytes].
class PickedEpubFile {
  /// Creates a [PickedEpubFile].
  const PickedEpubFile({required this.name, this.path, this.bytes});

  /// Display filename (e.g. `nwt_R.epub`).
  final String name;

  /// Local filesystem path when directly readable.
  final String? path;

  /// Raw EPUB bytes when read from a platform stream/URI.
  final Uint8List? bytes;
}

/// Callback opening a file chooser for the user to select an EPUB file.
typedef EpubFilePicker = Future<PickedEpubFile?> Function();

/// Default picker backed by `file_picker` supporting Android SAF URIs.
Future<PickedEpubFile?> defaultPickEpubFile() async {
  final picked = await FilePicker.pickFile(
    dialogTitle: 'Выберите файл Библии (EPUB)',
    type: FileType.any,
  );
  if (picked == null) {
    return null;
  }

  final path = kIsWeb ? null : picked.path;
  if (path != null && localFileExistsSync(path)) {
    return PickedEpubFile(name: picked.name, path: path);
  }

  final bytes = await picked.readAsBytes();
  return PickedEpubFile(name: picked.name, bytes: bytes);
}

/// Callback opening a file chooser for several EPUB files at once.
typedef EpubBatchFilePicker = Future<List<PickedEpubFile>> Function();

/// Default multi-file picker backed by `file_picker`.
Future<List<PickedEpubFile>> defaultPickEpubFiles() async {
  final picked = await FilePicker.pickFiles(
    dialogTitle: 'Выберите файлы Библии (EPUB)',
    type: FileType.any,
  );
  final result = <PickedEpubFile>[];
  for (final file in picked) {
    final path = kIsWeb ? null : file.path;
    if (path != null && localFileExistsSync(path)) {
      result.add(PickedEpubFile(name: file.name, path: path));
    } else {
      result.add(
        PickedEpubFile(name: file.name, bytes: await file.readAsBytes()),
      );
    }
  }
  return result;
}

/// Outcome of one file in a batch import.
enum EpubBatchItemStatus {
  /// Imported into [EpubBatchItemResult.translation].
  imported,

  /// Skipped: the translation is already in the database or earlier in the
  /// same batch.
  alreadyImported,

  /// Skipped: the translation could not be recognized.
  unrecognized,

  /// Import failed.
  failed,
}

/// Result of importing one file of a batch.
class EpubBatchItemResult {
  /// Creates an [EpubBatchItemResult].
  const EpubBatchItemResult({
    required this.fileName,
    required this.status,
    this.translation,
    this.report,
    this.error,
  });

  /// Display name of the file.
  final String fileName;

  /// What happened to the file.
  final EpubBatchItemStatus status;

  /// Detected translation, when recognized.
  final BibleTranslation? translation;

  /// Import report for [EpubBatchItemStatus.imported].
  final EpubImportReport? report;

  /// Error text for [EpubBatchItemStatus.failed].
  final String? error;
}

/// Immutable UI state snapshot for [EpubImportNotifier].
class EpubImportUiState {
  /// Creates an [EpubImportUiState].
  const EpubImportUiState({
    required this.isImporting,
    this.progress,
    this.selectedFileName,
    this.report,
    this.errorMessage,
  });

  /// Idle state prior to picking a file.
  const EpubImportUiState.initial()
    : isImporting = false,
      progress = null,
      selectedFileName = null,
      report = null,
      errorMessage = null;

  /// Whether an EPUB import is currently executing.
  final bool isImporting;

  /// Latest progress event emitted by [EpubImporter].
  final EpubImportProgress? progress;

  /// Display name of the chosen EPUB file.
  final String? selectedFileName;

  /// Final import report after successful completion.
  final EpubImportReport? report;

  /// User-facing error message if validation or I/O failed.
  final String? errorMessage;
}

/// [ValueNotifier] coordinating EPUB selection and background `Isolate.run`
/// import via [EpubImporter].
class EpubImportNotifier extends ValueNotifier<EpubImportUiState> {
  /// Creates an [EpubImportNotifier].
  EpubImportNotifier({
    required this.importer,
    this.translation = BibleTranslation.nwt,
    EpubFilePicker? filePicker,
  }) : _filePicker = filePicker ?? defaultPickEpubFile,
       super(const EpubImportUiState.initial());

  /// Importer persisting validated books and verses into SQLite.
  final EpubImporter importer;

  /// Target translation for the imported EPUB.
  final BibleTranslation translation;

  final EpubFilePicker _filePicker;
  bool _disposed = false;

  /// Prompts the user for an EPUB file and imports it into SQLite under
  /// [targetTranslation] (defaults to [translation]).
  ///
  /// Returns the resulting [EpubImportReport] on success, or `null` when
  /// canceled or failed.
  Future<EpubImportReport?> pickAndImport({
    BibleTranslation? targetTranslation,
    EpubFilePicker? picker,
  }) async {
    final effectiveTranslation = targetTranslation ?? translation;
    if (value.isImporting) {
      return null;
    }

    PickedEpubFile? picked;
    try {
      picked = await (picker ?? _filePicker)();
    } catch (error) {
      AppHaptics.reject();
      if (!_disposed) {
        value = EpubImportUiState(
          isImporting: false,
          errorMessage: 'Не удалось открыть файл: $error',
        );
      }
      return null;
    }

    if (picked == null || _disposed) {
      return null;
    }

    value = EpubImportUiState(isImporting: true, selectedFileName: picked.name);

    void handleProgress(EpubImportProgress progress) {
      if (_disposed) {
        return;
      }
      value = EpubImportUiState(
        isImporting: true,
        selectedFileName: picked?.name,
        progress: progress,
      );
    }

    try {
      final EpubImportReport report;
      final path = picked.path;
      if (path != null) {
        report = await importer.importFile(
          path,
          translation: effectiveTranslation,
          onProgress: handleProgress,
        );
      } else {
        final bytes = picked.bytes;
        if (bytes == null) {
          throw const FormatException('Выбранный файл не содержит данных.');
        }
        report = await importer.importBytes(
          bytes,
          translation: effectiveTranslation,
          onProgress: handleProgress,
        );
      }

      if (!_disposed) {
        value = EpubImportUiState(
          isImporting: false,
          selectedFileName: picked.name,
          report: report,
        );
        AppHaptics.confirm();
      }
      return report;
    } on EpubValidationException catch (error) {
      AppHaptics.reject();
      if (!_disposed) {
        value = EpubImportUiState(
          isImporting: false,
          selectedFileName: picked.name,
          errorMessage: 'Файл EPUB не прошёл проверку: ${error.message}',
        );
      }
      return null;
    } catch (error) {
      AppHaptics.reject();
      if (!_disposed) {
        value = EpubImportUiState(
          isImporting: false,
          selectedFileName: picked.name,
          errorMessage: 'Ошибка импорта EPUB: $error',
        );
      }
      return null;
    }
  }

  /// Picks several EPUB files, detects each file's translation and imports
  /// the recognized ones one by one. Files whose translation is already in
  /// [alreadyImported] (or earlier in this batch) are skipped, never
  /// overwritten. Returns one result per picked file; empty when canceled.
  Future<List<EpubBatchItemResult>> pickAndImportBatch({
    required Set<BibleTranslation> alreadyImported,
    EpubBatchFilePicker? picker,
  }) async {
    if (value.isImporting) return const <EpubBatchItemResult>[];
    List<PickedEpubFile> files;
    try {
      files = await (picker ?? defaultPickEpubFiles)();
    } catch (error) {
      AppHaptics.reject();
      if (!_disposed) {
        value = EpubImportUiState(
          isImporting: false,
          errorMessage: 'Не удалось открыть файлы: $error',
        );
      }
      return const <EpubBatchItemResult>[];
    }
    if (files.isEmpty || _disposed) return const <EpubBatchItemResult>[];

    final present = <BibleTranslation>{...alreadyImported};
    final results = <EpubBatchItemResult>[];
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      final label = '${i + 1}/${files.length}: ${file.name}';
      if (_disposed) break;
      value = EpubImportUiState(isImporting: true, selectedFileName: label);
      BibleTranslation? translation;
      try {
        final path = file.path;
        final bytes = file.bytes;
        translation = path != null
            ? await detectEpubTranslationFileInBackground(path)
            : bytes != null
            ? await detectEpubTranslationBytesInBackground(bytes)
            : null;
      } catch (_) {
        translation = null;
      }
      if (translation == null) {
        results.add(
          EpubBatchItemResult(
            fileName: file.name,
            status: EpubBatchItemStatus.unrecognized,
          ),
        );
        continue;
      }
      if (present.contains(translation)) {
        results.add(
          EpubBatchItemResult(
            fileName: file.name,
            status: EpubBatchItemStatus.alreadyImported,
            translation: translation,
          ),
        );
        continue;
      }
      void handleProgress(EpubImportProgress progress) {
        if (_disposed) return;
        value = EpubImportUiState(
          isImporting: true,
          selectedFileName: label,
          progress: progress,
        );
      }

      try {
        final path = file.path;
        final bytes = file.bytes;
        final EpubImportReport report;
        if (path != null) {
          report = await importer.importFile(
            path,
            translation: translation,
            onProgress: handleProgress,
          );
        } else if (bytes != null) {
          report = await importer.importBytes(
            bytes,
            translation: translation,
            onProgress: handleProgress,
          );
        } else {
          throw const FormatException('Файл не содержит данных.');
        }
        present.add(translation);
        results.add(
          EpubBatchItemResult(
            fileName: file.name,
            status: EpubBatchItemStatus.imported,
            translation: translation,
            report: report,
          ),
        );
      } on EpubValidationException catch (error) {
        results.add(
          EpubBatchItemResult(
            fileName: file.name,
            status: EpubBatchItemStatus.failed,
            translation: translation,
            error: error.message,
          ),
        );
      } catch (error) {
        results.add(
          EpubBatchItemResult(
            fileName: file.name,
            status: EpubBatchItemStatus.failed,
            translation: translation,
            error: '$error',
          ),
        );
      }
    }
    if (!_disposed) {
      value = const EpubImportUiState(isImporting: false);
      if (results.any((r) => r.status == EpubBatchItemStatus.imported)) {
        AppHaptics.confirm();
      } else if (results.any((r) => r.status == EpubBatchItemStatus.failed)) {
        AppHaptics.reject();
      }
    }
    return results;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
