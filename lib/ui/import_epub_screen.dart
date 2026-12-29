import 'package:material_ui/material_ui.dart';

import '../data/epub_importer.dart';
import '../data/jw_epub_downloader.dart';
import '../domain/models/bible_translation.dart';
import 'app_theme.dart';
import 'epub_import_notifier.dart';
import 'extended_mode_notifier.dart';
import 'haptics.dart';
import 'qr_transfer_screen.dart';
import 'widgets/expressive_press.dart';
import 'widgets/app_surface_motion.dart';

/// Screen guiding the user to pick and import an EPUB Bible archive into SQLite.
class ImportEpubScreen extends StatefulWidget {
  /// Creates an [ImportEpubScreen].
  const ImportEpubScreen({
    required this.importer,
    required this.onImportCompleted,
    this.translation = BibleTranslation.nwt,
    this.onTranslationSelected,
    this.canCancel = false,
    this.filePicker,
    this.batchFilePicker,
    this.loadImportedTranslations,
    this.onUseSynodal,
    this.downloader = const JwEpubDownloader(),
    super.key,
  });

  /// EPUB importer writing books and verses into SQLite.
  final EpubImporter importer;

  /// Target translation for the imported EPUB.
  final BibleTranslation translation;

  /// Optional listener notified when the user selects which EPUB translation
  /// they are importing.
  final ValueChanged<BibleTranslation>? onTranslationSelected;

  /// Callback invoked once import succeeds.
  final ValueChanged<EpubImportReport> onImportCompleted;

  /// Whether back navigation is expected (e.g. re-importing from the main app).
  final bool canCancel;

  /// Optional custom file picker (primarily for tests).
  final EpubFilePicker? filePicker;

  /// Optional multi-file picker for batch import (primarily for tests).
  final EpubBatchFilePicker? batchFilePicker;

  /// Returns translations already in the database; batch import skips them.
  final Future<Set<BibleTranslation>> Function()? loadImportedTranslations;

  /// Direct jw.org EPUB downloader (replaceable in tests).
  final JwEpubDownloader downloader;

  /// Optional callback enabling the built-in Public Domain Synodal translation
  /// without picking an external EPUB file.
  final Future<void> Function()? onUseSynodal;

  @override
  State<ImportEpubScreen> createState() => _ImportEpubScreenState();
}

enum _ImportRetry { file, batch, qr, jwDownload }

class _ImportEpubScreenState extends State<ImportEpubScreen> {
  late final EpubImportNotifier _notifier;
  late BibleTranslation _selectedTranslation;
  bool _isLoadingSynodal = false;
  bool _isDownloading = false;
  double? _downloadFraction;
  _ImportRetry? _lastImportAction;

  @override
  void initState() {
    super.initState();
    _selectedTranslation = widget.translation.requiresEpubImport
        ? widget.translation
        : defaultImportTranslation();
    _notifier = EpubImportNotifier(
      importer: widget.importer,
      translation: _selectedTranslation,
      filePicker: widget.filePicker,
    );
  }

  @override
  void dispose() {
    _notifier.dispose();
    super.dispose();
  }

  Future<void> _handlePickAndImport() async {
    _lastImportAction = _ImportRetry.file;
    final report = await _notifier.pickAndImport(
      targetTranslation: _selectedTranslation,
    );
    if (report != null && mounted) {
      widget.onTranslationSelected?.call(_selectedTranslation);
      widget.onImportCompleted(report);
    }
  }

  /// Imports several EPUB files, detecting each file's translation.
  Future<void> _handleBatchImport() async {
    _lastImportAction = _ImportRetry.batch;
    final loader = widget.loadImportedTranslations;
    final existing = loader == null ? <BibleTranslation>{} : await loader();
    final results = await _notifier.pickAndImportBatch(
      alreadyImported: existing,
      picker: widget.batchFilePicker,
    );
    if (results.isEmpty || !mounted) return;
    await showAppDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('batch_import_summary_dialog'),
        title: const Text('Итоги импорта'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              for (final r in results)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Text(
                    _batchResultText(r),
                    key: Key('batch_result_${r.fileName}'),
                  ),
                ),
            ],
          ),
        ),
        actions: <Widget>[
          ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: FilledButton(
              key: const Key('batch_import_done_button'),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Готово'),
            ),
          ),
        ],
      ),
    );
    if (!mounted) return;
    for (final r in results) {
      if (r.status == EpubBatchItemStatus.imported) {
        widget.onTranslationSelected?.call(r.translation!);
        widget.onImportCompleted(r.report!);
        return;
      }
    }
  }

  static String _batchResultText(EpubBatchItemResult r) {
    final name = r.translation?.displayName;
    return switch (r.status) {
      EpubBatchItemStatus.imported => '${r.fileName} — $name: импортирован',
      EpubBatchItemStatus.alreadyImported =>
        '${r.fileName} — $name: уже есть, пропущен',
      EpubBatchItemStatus.unrecognized =>
        '${r.fileName} — перевод не распознан, пропущен',
      EpubBatchItemStatus.failed => '${r.fileName} — ошибка: ${r.error}',
    };
  }

  /// Receives an EPUB shown as an animated QR code on another device, then
  /// imports it into the selected translation.
  Future<void> _handleReceiveViaQr() async {
    _lastImportAction = _ImportRetry.qr;
    PickedEpubFile? received;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => QrReceiveScreen(
          onEpubReceived: (bytes, name) async {
            received = PickedEpubFile(name: name, bytes: bytes);
            return 'Книга получена: $name.\n'
                'Нажмите «Готово», чтобы импортировать её.';
          },
        ),
      ),
    );
    final file = received;
    if (file == null || !mounted) return;
    final report = await _notifier.pickAndImport(
      targetTranslation: _selectedTranslation,
      picker: () async => file,
    );
    if (report != null && mounted) {
      widget.onTranslationSelected?.call(_selectedTranslation);
      widget.onImportCompleted(report);
    }
  }

  Future<bool> _confirmVpnWarning() async {
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        key: const Key('jw_vpn_warning_dialog'),
        icon: const Icon(Icons.vpn_lock_rounded),
        title: const Text('Загрузка с jw.org'),
        content: Text(
          'Файл «${_selectedTranslation.displayName}» (~15 МБ) будет скачан '
          'напрямую с официального сайта jw.org и импортирован в приложение.\n\n'
          'В России доступ к jw.org заблокирован: для загрузки потребуется '
          'включить VPN.',
        ),
        actions: <Widget>[
          ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Отмена'),
            ),
          ),
          ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: FilledButton(
              key: const Key('jw_download_confirm'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Скачать'),
            ),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  Future<void> _handleDownloadFromJw() async {
    if (_selectedTranslation.jwLanguageCode == null ||
        !await _confirmVpnWarning() ||
        !mounted) {
      return;
    }
    final translation = _selectedTranslation;
    _lastImportAction = _ImportRetry.jwDownload;
    final report = await _notifier.pickAndImport(
      targetTranslation: translation,
      picker: () async {
        setState(() {
          _isDownloading = true;
          _downloadFraction = null;
        });
        try {
          final path = await widget.downloader.download(
            translation,
            onProgress: (f) {
              if (mounted) {
                setState(() => _downloadFraction = f);
              }
            },
          );
          return PickedEpubFile(
            name: 'nwt_${translation.jwLanguageCode}.epub',
            path: path,
          );
        } on UnsupportedError {
          rethrow;
        } catch (error) {
          throw Exception(
            'нет связи с jw.org ($error). В России для загрузки нужен VPN.',
          );
        } finally {
          if (mounted) {
            setState(() => _isDownloading = false);
          }
        }
      },
    );
    if (report != null && mounted) {
      widget.onTranslationSelected?.call(translation);
      widget.onImportCompleted(report);
    }
  }

  Future<void> _retryLastImport() async {
    switch (_lastImportAction) {
      case _ImportRetry.file:
        await _handlePickAndImport();
      case _ImportRetry.batch:
        await _handleBatchImport();
      case _ImportRetry.qr:
        await _handleReceiveViaQr();
      case _ImportRetry.jwDownload:
        await _handleDownloadFromJw();
      case null:
        break;
    }
  }

  Future<void> _handleUseSynodal() async {
    final callback = widget.onUseSynodal;
    if (callback == null || _isLoadingSynodal) {
      return;
    }
    setState(() => _isLoadingSynodal = true);
    try {
      await callback();
    } finally {
      if (mounted) {
        setState(() => _isLoadingSynodal = false);
      }
    }
  }

  String _stageText(EpubImportProgress? progress) {
    if (progress == null) {
      return 'Подготовка...';
    }
    if (progress.stage == EpubImportStage.completed) {
      return 'Импорт завершён';
    }
    final percent = (progress.fraction.clamp(0.0, 1.0) * 100).round();
    final stage = switch (progress.stage) {
      EpubImportStage.readingArchive => 'Чтение архива EPUB',
      EpubImportStage.parsingSpine => 'Разбор оглавления',
      EpubImportStage.parsingChapters =>
        'Разбор глав (${progress.current}/${progress.total})',
      EpubImportStage.savingToDatabase =>
        'Сохранение в базу (${progress.current}/${progress.total})',
      EpubImportStage.completed => 'Импорт завершён',
    };
    return '$stage · $percent%';
  }

  String _importButtonLabel(EpubImportUiState state) {
    if (!state.isImporting) {
      return 'Выбрать файл EPUB';
    }
    final progress = state.progress;
    if (progress == null) {
      return 'Идёт импорт...';
    }
    final percent = (progress.fraction.clamp(0.0, 1.0) * 100).round();
    return 'Импорт: $percent%';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: widget.canCancel,
        title: const Text('Импорт Библии'),
      ),
      body: SafeArea(
        child: ValueListenableBuilder<EpubImportUiState>(
          valueListenable: _notifier,
          builder: (context, state, _) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Center(
                        child: Icon(
                          Icons.menu_book_rounded,
                          size: 64,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _selectedTranslation == BibleTranslation.nwt
                            ? 'Импорт файла EPUB'
                            : 'Импорт EPUB: ${_selectedTranslation.displayName}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Выберите перевод и файл Библии в формате EPUB '
                        'на устройстве. Текст сохранится локально в базе '
                        'данных для быстрого офлайн-чтения.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: <Widget>[
                          for (final t in visibleTranslations())
                            if (t.requiresEpubImport)
                              HapticPress(
                                enabled: !state.isImporting,
                                child: ChoiceChip(
                                  key: Key('import_translation_${t.id}'),
                                  label: Text(t.shortLabel),
                                  selected: _selectedTranslation == t,
                                  onSelected: state.isImporting
                                      ? null
                                      : (_) {
                                          setState(() {
                                            _selectedTranslation = t;
                                          });
                                          widget.onTranslationSelected?.call(t);
                                        },
                                ),
                              ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      if (state.isImporting) ...<Widget>[
                        LinearProgressIndicator(
                          key: const Key('import_progress_bar'),
                          value: state.progress?.fraction,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _stageText(state.progress),
                          key: const Key('import_progress_text'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (state.selectedFileName != null) ...<Widget>[
                          const SizedBox(height: 4),
                          Text(
                            state.selectedFileName!,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                      ],
                      if (state.errorMessage != null) ...<Widget>[
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          decoration: BoxDecoration(
                            color: colorScheme.errorContainer,
                            borderRadius: AppRadii.mediumAll,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              Text(
                                state.errorMessage!,
                                key: const Key('import_error_text'),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onErrorContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 12),
                              ExpressivePress(
                                pressedScale: ExpressivePress.cardScale,
                                child: OutlinedButton(
                                  key: const Key('import_retry_button'),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed:
                                      state.isImporting ||
                                          _isLoadingSynodal ||
                                          _isDownloading ||
                                          _lastImportAction == null
                                      ? null
                                      : _retryLastImport,
                                  child: const Text('Повторить'),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      ExpressivePress(
                        pressedScale: ExpressivePress.cardScale,
                        child: FilledButton.icon(
                          key: const Key('pick_epub_button'),
                          onPressed: state.isImporting || _isLoadingSynodal
                              ? null
                              : _handlePickAndImport,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          icon: state.isImporting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    key: Key('import_button_progress'),
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.file_upload_rounded),
                          label: Text(_importButtonLabel(state)),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ExpressivePress(
                        pressedScale: ExpressivePress.cardScale,
                        child: OutlinedButton.icon(
                          key: const Key('pick_epub_batch_button'),
                          onPressed: state.isImporting || _isLoadingSynodal
                              ? null
                              : _handleBatchImport,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          icon: const Icon(Icons.library_add_rounded),
                          label: const Text(
                            'Несколько файлов (перевод определится сам)',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      ExpressivePress(
                        pressedScale: ExpressivePress.cardScale,
                        child: OutlinedButton.icon(
                          key: const Key('receive_epub_qr_button'),
                          onPressed: state.isImporting || _isLoadingSynodal
                              ? null
                              : _handleReceiveViaQr,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                          ),
                          icon: const Icon(Icons.qr_code_scanner_rounded),
                          label: const Text('Получить EPUB через QR-код'),
                        ),
                      ),
                      if (_selectedTranslation.isUserEpubOfficial) ...<Widget>[
                        const SizedBox(height: 12),
                        Text(
                          'Укажите EPUB «${_selectedTranslation.displayName}», '
                          'который вы скачали сами. Текст не встроен в '
                          'приложение и хранится только на устройстве.',
                          key: const Key('import_user_epub_hint'),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (_selectedTranslation.jwLanguageCode !=
                          null) ...<Widget>[
                        const SizedBox(height: 12),
                        ExpressivePress(
                          pressedScale: ExpressivePress.cardScale,
                          child: OutlinedButton.icon(
                            key: const Key('download_jw_button'),
                            onPressed:
                                state.isImporting ||
                                    _isLoadingSynodal ||
                                    _isDownloading
                                ? null
                                : _handleDownloadFromJw,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                            ),
                            icon: const Icon(Icons.cloud_download_rounded),
                            label: Text(
                              _isDownloading
                                  ? _downloadFraction == null
                                        ? 'Загрузка с jw.org...'
                                        : 'Загрузка с jw.org: '
                                              '${(_downloadFraction! * 100).round()}%'
                                  : 'Скачать с jw.org',
                            ),
                          ),
                        ),
                        if (_isDownloading) ...<Widget>[
                          const SizedBox(height: 8),
                          LinearProgressIndicator(
                            key: const Key('jw_download_progress'),
                            value: _downloadFraction,
                          ),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          'В России для загрузки с jw.org потребуется VPN.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      if (widget.onUseSynodal != null) ...<Widget>[
                        const SizedBox(height: 12),
                        ExpressivePress(
                          pressedScale: ExpressivePress.cardScale,
                          child: OutlinedButton.icon(
                            key: const Key('use_synodal_button'),
                            onPressed: state.isImporting || _isLoadingSynodal
                                ? null
                                : _handleUseSynodal,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                            ),
                            icon: _isLoadingSynodal
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      key: Key('synodal_button_progress'),
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.auto_stories_rounded),
                            label: Text(
                              _isLoadingSynodal
                                  ? 'Загрузка Синодального перевода...'
                                  : 'Открыть Синодальный перевод (встроенный)',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
