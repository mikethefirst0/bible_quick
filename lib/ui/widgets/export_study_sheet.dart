import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/android_launcher_bridge.dart';
import '../../data/bible_repository.dart';
import '../../domain/bookmarks_controller.dart';
import '../../domain/models/bible_record.dart';
import '../../domain/models/bible_translation.dart';
import '../../domain/models/book.dart';
import '../../domain/models/bookmark.dart';
import '../../domain/models/verse_highlight.dart';
import '../../domain/study_notes_exporter.dart';
import '../app_theme.dart';
import '../haptics.dart';
import '../qr_transfer_screen.dart';
import 'expressive_press.dart';
import 'app_surface_motion.dart';

/// Opens a modal sheet to export personal notes, highlights, and bookmarks as
/// Markdown or JSON via Clipboard, Android Share Sheet, or SAF document save.
///
/// With [onRestore] the sheet also offers «Восстановить из файла»: the text
/// of a picked JSON export is handed to [onRestore], which returns the
/// message to show (or throws a [FormatException] with one).
Future<void> showExportStudySheet(
  BuildContext context, {
  required BibleRepository repository,
  required List<Book> books,
  required List<Bookmark> bookmarks,
  required List<VerseHighlight> highlights,
  List<BibleRecord> records = const <BibleRecord>[],
  BibleTranslation translation = BibleTranslation.nwt,
  AndroidLauncherBridge? launcherBridge,
  Future<void> Function(String text)? copyToClipboard,
  Future<String> Function(String json)? onRestore,
  Future<String?> Function()? pickBackupText,
}) {
  return showAppBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _ExportStudySheet(
      onRestore: onRestore,
      pickBackupText: pickBackupText,
      repository: repository,
      books: books,
      bookmarks: bookmarks,
      highlights: highlights,
      records: records,
      translation: translation,
      launcherBridge: launcherBridge,
      copyToClipboard: copyToClipboard,
    ),
  );
}

class _ExportStudySheet extends StatefulWidget {
  const _ExportStudySheet({
    required this.repository,
    required this.books,
    required this.bookmarks,
    required this.highlights,
    this.records = const <BibleRecord>[],
    this.translation = BibleTranslation.nwt,
    this.launcherBridge,
    this.copyToClipboard,
    this.onRestore,
    this.pickBackupText,
  });

  final Future<String> Function(String json)? onRestore;
  final Future<String?> Function()? pickBackupText;
  final BibleRepository repository;
  final List<Book> books;
  final List<Bookmark> bookmarks;
  final List<VerseHighlight> highlights;
  final List<BibleRecord> records;
  final BibleTranslation translation;
  final AndroidLauncherBridge? launcherBridge;
  final Future<void> Function(String text)? copyToClipboard;

  @override
  State<_ExportStudySheet> createState() => _ExportStudySheetState();
}

class _ExportStudySheetState extends State<_ExportStudySheet> {
  StudyExportFormat _format = StudyExportFormat.markdown;
  bool _isBusy = false;

  Future<({String content, String fileName, String mimeType})>
  _buildExportPayload({StudyExportFormat? format}) async {
    final fmt = format ?? _format;
    final keys = <VerseKey>{
      for (final b in widget.bookmarks)
        if (BookmarksController.normalizeNote(b.note) != null)
          (bookId: b.bookId, chapter: b.chapter, verse: b.verse),
      for (final h in widget.highlights)
        (bookId: h.bookId, chapter: h.chapter, verse: h.verse),
    };
    final verseTexts = await widget.repository.loadVerseTextsForKeys(
      keys,
      translation: widget.translation,
    );
    final booksById = <int, Book>{for (final b in widget.books) b.id: b};
    final now = DateTime.now();

    final data = StudyExportData(
      booksById: booksById,
      bookmarks: widget.bookmarks,
      highlights: widget.highlights,
      verseTextsByKey: verseTexts,
      exportedAt: now,
      translation: widget.translation,
      records: widget.records,
    );

    final content = switch (fmt) {
      StudyExportFormat.markdown => formatStudyExportMarkdown(data),
      StudyExportFormat.json => formatStudyExportJson(data),
    };
    final mimeType = switch (fmt) {
      StudyExportFormat.markdown => 'text/markdown',
      StudyExportFormat.json => 'application/json',
    };

    return (
      content: content,
      fileName: buildStudyExportFileName(fmt, now),
      mimeType: mimeType,
    );
  }

  Future<void> _openQrTransfer() {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => QrTransferScreen(
          buildData: () async =>
              (await _buildExportPayload(format: StudyExportFormat.json))
                  .content,
          onDataReceived: widget.onRestore,
        ),
      ),
    );
  }

  Future<void> _copyText(String text) async {
    if (widget.copyToClipboard != null) {
      await widget.copyToClipboard!(text);
    } else {
      await Clipboard.setData(ClipboardData(text: text));
    }
  }

  Future<void> _handleCopy() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final payload = await _buildExportPayload();
      await _copyText(payload.content);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Экспорт скопирован в буфер')),
        );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleShare() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final payload = await _buildExportPayload();
      final bridge = widget.launcherBridge ?? AndroidLauncherBridge();
      final shared = await bridge.shareText(
        text: payload.content,
        subject: 'Библия — заметки и выделения',
      );
      if (!shared) {
        await _copyText(payload.content);
      }
      if (!mounted) return;
      Navigator.of(context).pop();
      if (!shared) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Скопировано в буфер (общий доступ недоступен)'),
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleSaveFile() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final payload = await _buildExportPayload();
      final bridge = widget.launcherBridge ?? AndroidLauncherBridge();
      final saved = await bridge.saveTextDocument(
        fileName: payload.fileName,
        mimeType: payload.mimeType,
        content: payload.content,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              saved ? 'Файл сохранён' : 'Сохранение файла отменено',
            ),
          ),
        );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleRestore() async {
    final restore = widget.onRestore;
    if (_isBusy || restore == null) return;
    setState(() => _isBusy = true);
    String? message;
    try {
      final raw = await (widget.pickBackupText ?? defaultPickBackupText)();
      if (raw != null) message = await restore(raw);
    } on FormatException catch (e) {
      message = e.message;
    }
    if (!mounted) return;
    if (message == null) {
      // The file chooser was closed without a file.
      setState(() => _isBusy = false);
      return;
    }
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final notesCount = widget.bookmarks
        .where((b) => BookmarksController.normalizeNote(b.note) != null)
        .length;
    final highlightsCount = widget.highlights.length;
    final bookmarksCount = widget.bookmarks.length;
    final recordsCount = widget.records.length;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              'Экспорт заметок и выделений',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Заметок: $notesCount · Выделений: $highlightsCount · '
              'Закладок: $bookmarksCount · Записей: $recordsCount',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: HapticPress(
                    child: ChoiceChip(
                      key: const Key('export_format_markdown'),
                      label: const Center(child: Text('Markdown (.md)')),
                      selected: _format == StudyExportFormat.markdown,
                      onSelected: (_) =>
                          setState(() => _format = StudyExportFormat.markdown),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: HapticPress(
                    child: ChoiceChip(
                      key: const Key('export_format_json'),
                      label: const Center(child: Text('JSON (.json)')),
                      selected: _format == StudyExportFormat.json,
                      onSelected: (_) =>
                          setState(() => _format = StudyExportFormat.json),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: FilledButton.icon(
                key: const Key('export_copy_button'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: _isBusy ? null : _handleCopy,
                icon: const Icon(Icons.copy_rounded),
                label: const Text('Скопировать в буфер'),
              ),
            ),
            const SizedBox(height: 8),
            ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: FilledButton.tonalIcon(
                key: const Key('export_share_button'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: _isBusy ? null : _handleShare,
                icon: const Icon(Icons.share_rounded),
                label: const Text('Поделиться'),
              ),
            ),
            const SizedBox(height: 8),
            ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: OutlinedButton.icon(
                key: const Key('export_save_file_button'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: _isBusy ? null : _handleSaveFile,
                icon: const Icon(Icons.save_alt_rounded),
                label: const Text('Сохранить в файл'),
              ),
            ),
            const SizedBox(height: 8),
            ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: FilledButton.icon(
                key: const Key('export_qr_button'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                onPressed: _isBusy ? null : _openQrTransfer,
                icon: const Icon(Icons.qr_code_2_rounded),
                label: const Text('Перенести через QR-код'),
              ),
            ),
            if (widget.onRestore != null) ...<Widget>[
              const Divider(height: 24),
              Text(
                'Файл JSON, сохранённый этим приложением, можно вернуть '
                'обратно. Уже имеющиеся закладки, заметки, выделения и '
                'записи не изменятся.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              ExpressivePress(
                pressedScale: ExpressivePress.cardScale,
                child: OutlinedButton.icon(
                  key: const Key('restore_study_button'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _isBusy ? null : _handleRestore,
                  icon: const Icon(Icons.settings_backup_restore_rounded),
                  label: const Text('Восстановить из файла'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Lets the user choose a JSON export and returns its text, or `null` when
/// the chooser was closed. Throws a [FormatException] for an oversized file.
Future<String?> defaultPickBackupText() async {
  final picked = await FilePicker.pickFile(
    dialogTitle: 'Выберите файл экспорта (JSON)',
    type: FileType.any,
  );
  if (picked == null) {
    return null;
  }
  final bytes = await picked.readAsBytes();
  if (bytes.length > 8 * 1024 * 1024) {
    throw const FormatException('Файл слишком большой для экспорта заметок');
  }
  return utf8.decode(bytes, allowMalformed: true);
}
