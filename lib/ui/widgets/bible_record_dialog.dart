import 'package:material_ui/material_ui.dart';

import '../../domain/models/bible_record.dart';
import '../../domain/models/book.dart';
import '../../domain/scripture_text_parser.dart';
import '../app_theme.dart';
import '../haptics.dart';
import 'expressive_press.dart';
import 'record_formatted_text.dart';

/// Explicit result of [showBibleRecordDialog]: either save normalized text or
/// delete an existing record, while `null` means the dialog was cancelled.
class BibleRecordDialogResult {
  /// Creates a save result carrying [text] and optional metadata.
  const BibleRecordDialogResult.save(
    this.text, {
    this.title = '',
    this.folder = '',
    this.tags = const <String>[],
  }) : deleted = false;

  /// Creates a delete result for an existing record.
  const BibleRecordDialogResult.delete()
    : text = null,
      title = '',
      folder = '',
      tags = const <String>[],
      deleted = true;

  /// Normalized record text to persist, or `null` when [deleted] is `true`.
  final String? text;

  /// Trimmed record title, or an empty string.
  final String title;

  /// Trimmed folder name, or an empty string.
  final String folder;

  /// Normalized tags attached to the record.
  final List<String> tags;

  /// Whether the user asked to delete the current record.
  final bool deleted;
}

/// Shows a dialog to create or edit a free-form personal Bible record.
Future<BibleRecordDialogResult?> showBibleRecordDialog(
  BuildContext context, {
  required List<Book> books,
  String? initialText,
  String initialTitle = '',
  String initialFolder = '',
  List<String> initialTags = const <String>[],
  bool? isEditing,
}) {
  return Navigator.of(context).push<BibleRecordDialogResult>(
    MaterialPageRoute<BibleRecordDialogResult>(
      fullscreenDialog: true,
      builder: (_) => _BibleRecordDialog(
        books: books,
        initialText: initialText,
        initialTitle: initialTitle,
        initialFolder: initialFolder,
        initialTags: initialTags,
        isEditing: isEditing,
      ),
    ),
  );
}

class _BibleRecordDialog extends StatefulWidget {
  const _BibleRecordDialog({
    required this.books,
    this.initialText,
    this.initialTitle = '',
    this.initialFolder = '',
    this.initialTags = const <String>[],
    this.isEditing,
  });

  final List<Book> books;
  final String? initialText;
  final String initialTitle;
  final String initialFolder;
  final List<String> initialTags;
  final bool? isEditing;

  @override
  State<_BibleRecordDialog> createState() => _BibleRecordDialogState();
}

class _BibleRecordDialogState extends State<_BibleRecordDialog> {
  late final TextEditingController _controller;
  late final TextEditingController _titleController;
  late final TextEditingController _folderController;
  late final TextEditingController _tagsController;
  late final FocusNode _bodyFocus;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText ?? '');
    _titleController = TextEditingController(text: widget.initialTitle);
    _folderController = TextEditingController(text: widget.initialFolder);
    _tagsController = TextEditingController(
      text: widget.initialTags.join(', '),
    );
    _bodyFocus = FocusNode();
  }

  @override
  void dispose() {
    _controller.dispose();
    _titleController.dispose();
    _folderController.dispose();
    _tagsController.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  void _handleChanged(String _) {
    if (_errorText != null) {
      setState(() => _errorText = null);
    } else {
      setState(() {});
    }
  }

  void _save() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      AppHaptics.reject();
      setState(() => _errorText = 'Введите текст записи');
      return;
    }
    final normalized = normalizeScriptureText(trimmed, widget.books);
    Navigator.of(context).pop(
      BibleRecordDialogResult.save(
        normalized,
        title: _titleController.text.trim(),
        folder: _folderController.text.trim(),
        tags: BibleRecord.parseTags(_tagsController.text),
      ),
    );
  }

  void _updateBody(
    String text, {
    required int selectionStart,
    required int selectionEnd,
  }) {
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection(
        baseOffset: selectionStart.clamp(0, text.length),
        extentOffset: selectionEnd.clamp(0, text.length),
      ),
    );
    _handleChanged(text);
    _bodyFocus.requestFocus();
  }

  void _toggleLinePrefix(String prefix) {
    final value = _controller.value;
    final text = value.text;
    final selection = value.selection;
    final cursor = selection.isValid ? selection.start : text.length;
    final lineStart =
        (cursor <= 0 ? -1 : text.lastIndexOf('\n', cursor - 1)) + 1;
    final lineEndIndex = text.indexOf('\n', cursor);
    final lineEnd = lineEndIndex < 0 ? text.length : lineEndIndex;
    final line = text.substring(lineStart, lineEnd);
    final currentSelectionStart = selection.isValid
        ? selection.start
        : text.length;
    final currentSelectionEnd = selection.isValid ? selection.end : text.length;
    if (line.startsWith(prefix)) {
      final updated = text.replaceRange(
        lineStart,
        lineStart + prefix.length,
        '',
      );
      _updateBody(
        updated,
        selectionStart: currentSelectionStart - prefix.length,
        selectionEnd: currentSelectionEnd - prefix.length,
      );
    } else {
      final updated = text.replaceRange(lineStart, lineStart, prefix);
      _updateBody(
        updated,
        selectionStart: currentSelectionStart + prefix.length,
        selectionEnd: currentSelectionEnd + prefix.length,
      );
    }
  }

  void _wrapSelection(String marker) {
    final value = _controller.value;
    final text = value.text;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final selected = text.substring(start, end);
    final updated = text.replaceRange(start, end, '$marker$selected$marker');
    final selectionStart = start + marker.length;
    final selectionEnd = selectionStart + selected.length;
    _updateBody(
      updated,
      selectionStart: selectionStart,
      selectionEnd: selectionEnd,
    );
  }

  Widget _formatButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      key: key,
      icon: Icon(icon),
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      onPressed: onPressed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isEditing = widget.isEditing ?? widget.initialText != null;
    final preview = _controller.text.trim().isEmpty
        ? null
        : normalizeScriptureText(_controller.text.trim(), widget.books);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('bible_record_cancel_button'),
          tooltip: 'Отмена',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(isEditing ? 'Редактировать запись' : 'Новая запись'),
        actions: <Widget>[
          if (isEditing)
            IconButton(
              key: const Key('bible_record_delete_button'),
              tooltip: 'Удалить',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () =>
                  Navigator.of(context)
                      .pop(const BibleRecordDialogResult.delete()),
            ),
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.sm),
            child: ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: FilledButton(
                key: const Key('bible_record_save_button'),
                style: FilledButton.styleFrom(minimumSize: const Size(48, 40)),
                onPressed: _save,
                child: const Text('Сохранить'),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: <Widget>[
            TextField(
              key: const Key('bible_record_title_input'),
              controller: _titleController,
              maxLength: 200,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Заголовок',
                hintText: 'Необязательно',
                border: OutlineInputBorder(),
                counterText: '',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const Key('bible_record_folder_input'),
                    controller: _folderController,
                    maxLength: 100,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Папка',
                      border: OutlineInputBorder(),
                      counterText: '',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    key: const Key('bible_record_tags_input'),
                    controller: _tagsController,
                    maxLength: 200,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(
                      labelText: 'Теги',
                      hintText: 'через запятую',
                      border: OutlineInputBorder(),
                      counterText: '',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              children: <Widget>[
                _formatButton(
                  key: const Key('record_format_heading'),
                  icon: Icons.title_rounded,
                  tooltip: 'Заголовок строки',
                  onPressed: () => _toggleLinePrefix('# '),
                ),
                _formatButton(
                  key: const Key('record_format_bold'),
                  icon: Icons.format_bold_rounded,
                  tooltip: 'Жирный',
                  onPressed: () => _wrapSelection('**'),
                ),
                _formatButton(
                  key: const Key('record_format_italic'),
                  icon: Icons.format_italic_rounded,
                  tooltip: 'Курсив',
                  onPressed: () => _wrapSelection('*'),
                ),
                _formatButton(
                  key: const Key('record_format_list'),
                  icon: Icons.format_list_bulleted_rounded,
                  tooltip: 'Список',
                  onPressed: () => _toggleLinePrefix('- '),
                ),
              ],
            ),
            TextField(
              key: const Key('bible_record_input'),
              controller: _controller,
              focusNode: _bodyFocus,
              minLines: 12,
              maxLines: null,
              maxLength: 5000,
              textInputAction: TextInputAction.newline,
              onChanged: _handleChanged,
              decoration: InputDecoration(
                hintText: 'Например: MF 6 33',
                helperText:
                    'Ссылки вида «MF 6 33» станут «Матфея 6:33» '
                    'и будут открывать стих.',
                helperMaxLines: 3,
                errorText: _errorText,
              ),
            ),
            if (preview != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                'Предпросмотр',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                key: const Key('bible_record_preview'),
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: RecordFormattedText(
                  key: const Key('bible_record_preview_text'),
                  text: preview,
                  books: widget.books,
                  onOpenReference: (_) {},
                  interactiveLinks: false,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
