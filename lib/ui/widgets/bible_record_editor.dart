import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/bible_record.dart';
import '../../domain/models/book.dart';
import '../../domain/scripture_text_parser.dart';
import 'record_formatted_text.dart';

/// Fields of a record being edited, passed to [BibleRecordEditor.onSave].
class BibleRecordDraft {
  /// Creates a draft snapshot.
  const BibleRecordDraft({
    required this.text,
    required this.title,
    required this.folder,
    required this.tags,
  });

  /// Normalized body text (verse references expanded).
  final String text;

  /// Trimmed title.
  final String title;

  /// Trimmed folder.
  final String folder;

  /// Normalized tags.
  final List<String> tags;

  /// Whether every field is empty.
  bool get isEmpty =>
      text.isEmpty && title.isEmpty && folder.isEmpty && tags.isEmpty;
}

/// Plain-text export of a record: title, body, folder and tags, ready to be
/// pasted into another app.
String bibleRecordPlainText({
  required String title,
  required String text,
  String folder = '',
  List<String> tags = const <String>[],
}) {
  final parts = <String>[
    if (title.trim().isNotEmpty) title.trim(),
    if (text.trim().isNotEmpty) text.trim(),
    if (folder.trim().isNotEmpty || tags.isNotEmpty)
      <String>[
        if (folder.trim().isNotEmpty) 'Папка: ${folder.trim()}',
        if (tags.isNotEmpty) 'Теги: ${tags.map((t) => '#$t').join(' ')}',
      ].join('\n'),
  ];
  return parts.join('\n\n');
}

/// Inline editor for a personal Bible record that saves automatically.
///
/// The record is created on the first typed character in any field and
/// updated on every later change (debounced). Pending changes are flushed
/// when the editor closes or is disposed.
class BibleRecordEditor extends StatefulWidget {
  /// Creates a [BibleRecordEditor].
  const BibleRecordEditor({
    required this.books,
    required this.onSave,
    required this.onClose,
    this.record,
    this.onDelete,
    this.saveDelay = const Duration(milliseconds: 500),
    this.embedded = false,
    super.key,
  });

  /// Whether the editor is a card inside a scrolling list (sizes to its
  /// content) instead of filling the available height.
  final bool embedded;

  /// Catalog used to expand verse references.
  final List<Book> books;

  /// Existing record to edit, or `null` for a new one.
  final BibleRecord? record;

  /// Persists [draft]; [id] is `null` until the record is first created.
  /// Returns the saved record (its id is reused for later saves).
  final Future<BibleRecord> Function(BibleRecordDraft draft, int? id) onSave;

  /// Called after pending changes are saved when the user closes the editor.
  final VoidCallback onClose;

  /// Deletes the record with the given id.
  final Future<void> Function(int id)? onDelete;

  /// Debounce before an automatic save.
  final Duration saveDelay;

  @override
  State<BibleRecordEditor> createState() => _BibleRecordEditorState();
}

enum _SaveStatus { idle, saving, saved, error }

class _BibleRecordEditorState extends State<BibleRecordEditor> {
  late final TextEditingController _body;
  late final TextEditingController _title;
  late final TextEditingController _folder;
  late final TextEditingController _tags;
  late final FocusNode _bodyFocus;
  Timer? _debounce;
  int? _id;
  _SaveStatus _status = _SaveStatus.idle;
  Future<void>? _inFlight;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    _id = record?.id;
    _body = TextEditingController(text: record?.text ?? '');
    _title = TextEditingController(text: record?.title ?? '');
    _folder = TextEditingController(text: record?.folder ?? '');
    _tags = TextEditingController(text: record?.tags.join(', ') ?? '');
    _bodyFocus = FocusNode();
    if (record == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _bodyFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (_dirty) {
      unawaited(_saveNow());
    }
    _body.dispose();
    _title.dispose();
    _folder.dispose();
    _tags.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  BibleRecordDraft _draft() {
    final body = _body.text.trim();
    return BibleRecordDraft(
      text: body.isEmpty ? '' : normalizeScriptureText(body, widget.books),
      title: _title.text.trim(),
      folder: _folder.text.trim(),
      tags: BibleRecord.parseTags(_tags.text),
    );
  }

  void _handleChanged([String _ = '']) {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(widget.saveDelay, () => unawaited(_saveNow()));
    if (mounted) setState(() {});
  }

  Future<void> _saveNow() async {
    _debounce?.cancel();
    final previous = _inFlight;
    if (previous != null) {
      await previous;
    }
    if (!_dirty) return;
    final draft = _draft();
    // Nothing typed yet in a new record: do not create an empty one.
    if (_id == null && draft.isEmpty) return;
    _dirty = false;
    if (mounted) setState(() => _status = _SaveStatus.saving);
    final future = () async {
      try {
        final saved = await widget.onSave(draft, _id);
        _id = saved.id;
        if (mounted) setState(() => _status = _SaveStatus.saved);
      } catch (_) {
        _dirty = true;
        if (mounted) setState(() => _status = _SaveStatus.error);
      }
    }();
    _inFlight = future;
    await future;
    if (identical(_inFlight, future)) _inFlight = null;
  }

  Future<void> _close() async {
    await _saveNow();
    if (mounted) widget.onClose();
  }

  Future<void> _delete() async {
    _debounce?.cancel();
    _dirty = false;
    final id = _id;
    if (id != null && widget.onDelete != null) {
      await widget.onDelete!(id);
    }
    if (mounted) widget.onClose();
  }

  Future<void> _copy() async {
    final draft = _draft();
    final text = bibleRecordPlainText(
      title: draft.title,
      text: draft.text,
      folder: draft.folder,
      tags: draft.tags,
    );
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Запись скопирована')));
  }

  void _updateBody(String text, int selectionStart, int selectionEnd) {
    _body.value = TextEditingValue(
      text: text,
      selection: TextSelection(
        baseOffset: selectionStart.clamp(0, text.length),
        extentOffset: selectionEnd.clamp(0, text.length),
      ),
    );
    _handleChanged();
    _bodyFocus.requestFocus();
  }

  void _toggleLinePrefix(String prefix) {
    final value = _body.value;
    final text = value.text;
    final selection = value.selection;
    final cursor = selection.isValid ? selection.start : text.length;
    final lineStart =
        (cursor <= 0 ? -1 : text.lastIndexOf('\n', cursor - 1)) + 1;
    final lineEndIndex = text.indexOf('\n', cursor);
    final lineEnd = lineEndIndex < 0 ? text.length : lineEndIndex;
    final line = text.substring(lineStart, lineEnd);
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    if (line.startsWith(prefix)) {
      _updateBody(
        text.replaceRange(lineStart, lineStart + prefix.length, ''),
        start - prefix.length,
        end - prefix.length,
      );
    } else {
      _updateBody(
        text.replaceRange(lineStart, lineStart, prefix),
        start + prefix.length,
        end + prefix.length,
      );
    }
  }

  void _wrapSelection(String marker) {
    final value = _body.value;
    final text = value.text;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final selected = text.substring(start, end);
    final selectionStart = start + marker.length;
    _updateBody(
      text.replaceRange(start, end, '$marker$selected$marker'),
      selectionStart,
      selectionStart + selected.length,
    );
  }

  Widget _formatButton(Key key, IconData icon, String tooltip, VoidCallback f) {
    return IconButton(
      key: key,
      icon: Icon(icon),
      tooltip: tooltip,
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      onPressed: f,
    );
  }

  String get _statusText => switch (_status) {
    _SaveStatus.idle => _id == null ? 'Начните вводить' : '',
    _SaveStatus.saving => 'Сохранение…',
    _SaveStatus.saved => 'Сохранено',
    _SaveStatus.error => 'Не удалось сохранить',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final preview = _body.text.trim().isEmpty
        ? null
        : normalizeScriptureText(_body.text.trim(), widget.books);

    final tagList = _tags.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final isError = _status == _SaveStatus.error;
    final fieldFill = colorScheme.surfaceContainerHighest.withValues(
      alpha: 0.6,
    );

    InputDecoration pill(String hint, IconData icon) => InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: fieldFill,
      prefixIcon: Icon(icon, size: 18, color: colorScheme.primary),
      prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 44),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      counterText: '',
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(999),
        borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
      ),
    );

    final statusFg = isError
        ? colorScheme.onErrorContainer
        : colorScheme.onSecondaryContainer;

    return Column(
      key: const Key('bible_record_editor'),
      mainAxisSize: widget.embedded ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
          child: Row(
            children: <Widget>[
              IconButton(
                key: const Key('bible_record_close_button'),
                tooltip: 'Готово',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: Icon(
                  widget.embedded ? Icons.expand_less : Icons.arrow_back,
                ),
                onPressed: _close,
              ),
              Expanded(
                child: Text(
                  widget.record == null && _id == null
                      ? 'Новая запись'
                      : 'Запись',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (_statusText.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isError
                        ? colorScheme.errorContainer
                        : colorScheme.secondaryContainer.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        switch (_status) {
                          _SaveStatus.saving => Icons.sync,
                          _SaveStatus.saved => Icons.cloud_done_outlined,
                          _SaveStatus.error => Icons.error_outline,
                          _SaveStatus.idle => Icons.edit_outlined,
                        },
                        size: 14,
                        color: statusFg,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _statusText,
                        key: const Key('bible_record_save_status'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: statusFg,
                        ),
                      ),
                    ],
                  ),
                ),
              if (_id != null && widget.onDelete != null)
                IconButton(
                  key: const Key('bible_record_delete_button'),
                  tooltip: 'Удалить',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _delete,
                ),
              IconButton(
                key: const Key('bible_record_copy_button'),
                tooltip: 'Копировать запись',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.copy_all_outlined),
                onPressed: _copy,
              ),
            ],
          ),
        ),
        _content(<Widget>[
          TextField(
            key: const Key('bible_record_title_input'),
            controller: _title,
            maxLength: 200,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.sentences,
            onChanged: _handleChanged,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            decoration: InputDecoration(
              hintText: 'Заголовок',
              hintStyle: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 8,
              ),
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
                  controller: _folder,
                  maxLength: 100,
                  textInputAction: TextInputAction.next,
                  onChanged: _handleChanged,
                  decoration: pill('Папка', Icons.folder_outlined),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: const Key('bible_record_tags_input'),
                  controller: _tags,
                  maxLength: 200,
                  textInputAction: TextInputAction.next,
                  onChanged: (value) {
                    setState(() {});
                    _handleChanged(value);
                  },
                  decoration: pill('Теги', Icons.sell_outlined),
                ),
              ),
            ],
          ),
          if (tagList.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              key: const Key('bible_record_tag_chips'),
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final tag in tagList)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '#$tag',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              color: fieldFill,
              borderRadius: BorderRadius.circular(20),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Wrap(
                    children: <Widget>[
                      _formatButton(
                        const Key('record_format_heading'),
                        Icons.title,
                        'Заголовок строки',
                        () => _toggleLinePrefix('# '),
                      ),
                      _formatButton(
                        const Key('record_format_bold'),
                        Icons.format_bold,
                        'Жирный',
                        () => _wrapSelection('**'),
                      ),
                      _formatButton(
                        const Key('record_format_italic'),
                        Icons.format_italic,
                        'Курсив',
                        () => _wrapSelection('*'),
                      ),
                      _formatButton(
                        const Key('record_format_list'),
                        Icons.format_list_bulleted,
                        'Список',
                        () => _toggleLinePrefix('- '),
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                ),
                TextField(
                  key: const Key('bible_record_input'),
                  controller: _body,
                  focusNode: _bodyFocus,
                  minLines: widget.embedded ? 6 : 12,
                  maxLines: null,
                  maxLength: 5000,
                  textInputAction: TextInputAction.newline,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: _handleChanged,
                  style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
                  decoration: InputDecoration(
                    hintText: 'Мысли, выписки, ссылки — например, MF 6 33',
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    counterStyle: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  Icons.auto_awesome_outlined,
                  size: 14,
                  color: colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Сохраняется автоматически. Ссылки вида «MF 6 33» '
                    'станут «Матфея 6:33» и будут открывать стих.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (preview != null) ...<Widget>[
            const SizedBox(height: 16),
            Container(
              key: const Key('bible_record_preview'),
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Предпросмотр',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  RecordFormattedText(
                    key: const Key('bible_record_preview_text'),
                    text: preview,
                    books: widget.books,
                    onOpenReference: (_) {},
                    interactiveLinks: false,
                    style: theme.textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
          ],
        ]),
      ],
    );
  }

  /// Fields scroll on their own when the editor fills the screen, and size to
  /// their content when the editor is a card inside the records list.
  Widget _content(List<Widget> children) {
    if (widget.embedded) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }
    return Expanded(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: children,
      ),
    );
  }
}
