import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../data/epub_importer.dart';
import '../data/local_file_exists.dart';
import '../domain/models/bible_translation.dart';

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
      }
      return report;
    } on EpubValidationException catch (error) {
      if (!_disposed) {
        value = EpubImportUiState(
          isImporting: false,
          selectedFileName: picked.name,
          errorMessage: 'Файл EPUB не прошёл проверку: ${error.message}',
        );
      }
      return null;
    } catch (error) {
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

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
