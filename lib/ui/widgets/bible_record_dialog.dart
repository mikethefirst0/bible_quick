import 'package:material_ui/material_ui.dart';

import '../../domain/models/book.dart';
import '../../domain/scripture_text_parser.dart';

/// Explicit result of [showBibleRecordDialog]: either save normalized text or
/// delete an existing record, while `null` means the dialog was cancelled.
class BibleRecordDialogResult {
  /// Creates a save result carrying [text].
  const BibleRecordDialogResult.save(this.text) : deleted = false;

  /// Creates a delete result for an existing record.
  const BibleRecordDialogResult.delete() : text = null, deleted = true;

  /// Normalized record text to persist, or `null` when [deleted] is `true`.
  final String? text;

  /// Whether the user asked to delete the current record.
  final bool deleted;
}

/// Shows a dialog to create or edit a free-form personal Bible record.
Future<BibleRecordDialogResult?> showBibleRecordDialog(
  BuildContext context, {
  required List<Book> books,
  String? initialText,
}) {
  return showDialog<BibleRecordDialogResult>(
    context: context,
    builder: (dialogContext) =>
        _BibleRecordDialog(books: books, initialText: initialText),
  );
}

class _BibleRecordDialog extends StatefulWidget {
  const _BibleRecordDialog({required this.books, this.initialText});

  final List<Book> books;
  final String? initialText;

  @override
  State<_BibleRecordDialog> createState() => _BibleRecordDialogState();
}

class _BibleRecordDialogState extends State<_BibleRecordDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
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
      setState(() => _errorText = 'Введите текст записи');
      return;
    }
    final normalized = normalizeScriptureText(trimmed, widget.books);
    Navigator.of(context).pop(BibleRecordDialogResult.save(normalized));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isEditing = widget.initialText != null;
    final preview = _controller.text.trim().isEmpty
        ? null
        : normalizeScriptureText(_controller.text.trim(), widget.books);

    return AlertDialog(
      scrollable: true,
      title: Text(isEditing ? 'Редактировать запись' : 'Новая запись'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            key: const Key('bible_record_input'),
            controller: _controller,
            autofocus: true,
            minLines: 5,
            maxLines: 10,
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
              border: const OutlineInputBorder(),
            ),
          ),
          if (preview != null) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              'Предпросмотр',
              style: theme.textTheme.labelLarge?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              key: const Key('bible_record_preview'),
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                preview,
                key: const Key('bible_record_preview_text'),
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ],
        ],
      ),
      actions: <Widget>[
        if (isEditing)
          TextButton(
            key: const Key('bible_record_delete_button'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () =>
                Navigator.of(context)
                    .pop(const BibleRecordDialogResult.delete()),
            child: const Text('Удалить'),
          ),
        TextButton(
          key: const Key('bible_record_cancel_button'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Отмена'),
        ),
        FilledButton(
          key: const Key('bible_record_save_button'),
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: _save,
          child: const Text('Сохранить'),
        ),
      ],
    );
  }
}
