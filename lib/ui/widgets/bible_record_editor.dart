import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/bible_record.dart';
import '../../domain/models/book.dart';
import '../../domain/scripture_text_parser.dart';
import '../../domain/input_controller.dart' show ScriptureReference;
import '../app_theme.dart';
import '../haptics.dart';
import 'expressive_press.dart';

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
    if (title.trim().isNotEmpty && !bibleRecordTitleIsFirstLine(title, text))
      title.trim(),
    if (text.trim().isNotEmpty) text.trim(),
    if (folder.trim().isNotEmpty || tags.isNotEmpty)
      <String>[
        if (folder.trim().isNotEmpty) 'Папка: ${folder.trim()}',
        if (tags.isNotEmpty) 'Теги: ${tags.map((t) => '#$t').join(' ')}',
      ].join('\n'),
  ];
  return parts.join('\n\n');
}

/// Title derived from the first non-empty line of [text]: Markdown heading
/// and bold markers are stripped, length is capped at 200 characters.
String bibleRecordTitleFromText(String text) {
  for (final raw in text.split('\n')) {
    var line = raw.trim().replaceFirst(RegExp(r'^#+\s*'), '');
    line = line.replaceAll('**', '').trim();
    if (line.isEmpty) continue;
    return line.length > 200 ? line.substring(0, 200).trimRight() : line;
  }
  return '';
}

/// Whether [title] is just the first line of [text] (derived title).
bool bibleRecordTitleIsFirstLine(String title, String text) =>
    title.trim().isNotEmpty && bibleRecordTitleFromText(text) == title.trim();

/// Body of a record without its first line when that line is the [title]
/// (records whose title is derived from the text).
String bibleRecordBodyWithoutTitle(String title, String text) {
  if (title.trim().isEmpty) return text;
  final trimmed = text.trimLeft();
  final newline = trimmed.indexOf('\n');
  // A single-line record keeps its text: it is shown as the body.
  if (newline < 0) return text;
  if (bibleRecordTitleFromText(trimmed.substring(0, newline)) != title.trim()) {
    return text;
  }
  return trimmed.substring(newline + 1).trimLeft();
}

/// Full-height editor for a personal Bible record that saves automatically.
///
/// The header with the title, save status and the save button stays fixed;
/// the body field fills the remaining height and scrolls internally, so
/// opening the keyboard only shrinks the field area and never moves the
/// header. The record is created on the first typed character in any field
/// and updated on every later change (debounced). Pending changes are flushed
/// when the editor closes or is disposed.
class BibleRecordEditor extends StatefulWidget {
  /// Creates a [BibleRecordEditor].
  const BibleRecordEditor({
    required this.books,
    required this.onSave,
    required this.onClose,
    this.record,
    this.onDelete,
    this.loadPassageText,
    this.saveDelay = const Duration(milliseconds: 500),
    super.key,
  });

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

  /// Loads the plain text of a referenced passage (one or more verses), or
  /// returns `null` when it is unavailable. When set, a reference such as
  /// `MF 1 2` or `MF 1 2-4` followed by a space or a new line is replaced
  /// with the full reference and the quoted verse text.
  final Future<String?> Function(ScriptureReference reference)? loadPassageText;

  /// Debounce before an automatic save.
  final Duration saveDelay;

  @override
  State<BibleRecordEditor> createState() => _BibleRecordEditorState();
}

enum _SaveStatus { idle, saving, saved, error }

class _BibleRecordEditorState extends State<BibleRecordEditor> {
  late final TextEditingController _body;
  late final TextEditingController _folder;
  late final TextEditingController _tags;
  late final FocusNode _bodyFocus;
  Timer? _debounce;
  int? _id;
  _SaveStatus _status = _SaveStatus.idle;
  Future<void>? _inFlight;
  bool _dirty = false;
  bool _disposed = false;
  bool _manualSavePending = false;
  String _lastBody = '';

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    _id = record?.id;
    _body = TextEditingController(text: _initialBody(record));
    _lastBody = _body.text;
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
    _disposed = true;
    _debounce?.cancel();
    if (_dirty) {
      unawaited(_saveNow());
    }
    _body.dispose();
    _folder.dispose();
    _tags.dispose();
    _bodyFocus.dispose();
    super.dispose();
  }

  /// Older records keep a separate title; it becomes the first line so the
  /// title is always derived from the text.
  static String _initialBody(BibleRecord? record) {
    if (record == null) return '';
    final title = record.title.trim();
    if (title.isEmpty) return record.text;
    if (bibleRecordTitleFromText(record.text) == title) return record.text;
    return record.text.trim().isEmpty ? title : '$title\n${record.text}';
  }

  BibleRecordDraft _draft() {
    final body = _body.text.trim();
    final normalized = body.isEmpty
        ? ''
        : normalizeScriptureText(body, widget.books);
    return BibleRecordDraft(
      text: normalized,
      title: bibleRecordTitleFromText(normalized),
      folder: _folder.text.trim(),
      tags: BibleRecord.parseTags(_tags.text),
    );
  }

  void _handleChanged([String _ = '']) {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(widget.saveDelay, () => unawaited(_saveNow()));
    if (mounted && !_disposed) setState(() {});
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
    if (mounted && !_disposed) setState(() => _status = _SaveStatus.saving);
    final future = () async {
      try {
        final saved = await widget.onSave(draft, _id);
        _id = saved.id;
        if (mounted && !_disposed) setState(() => _status = _SaveStatus.saved);
      } catch (_) {
        if (!_disposed) AppHaptics.reject();
        _dirty = true;
        if (mounted && !_disposed) setState(() => _status = _SaveStatus.error);
      }
    }();
    _inFlight = future;
    await future;
    if (identical(_inFlight, future)) _inFlight = null;
  }

  void _handleBodyChanged(String value) {
    final previous = _lastBody;
    _lastBody = value;
    _handleChanged(value);
    final selection = _body.selection;
    if (widget.loadPassageText == null ||
        value.length != previous.length + 1 ||
        !selection.isValid ||
        !selection.isCollapsed) {
      return;
    }
    final cursor = selection.baseOffset;
    if (cursor < 1 || cursor > value.length) return;
    final typed = value[cursor - 1];
    if (typed != ' ' && typed != '\n') return;
    unawaited(_expandReferenceEndingAt(cursor - 1));
  }

  /// Replaces a reference ending at [end] with its full form and quoted text.
  Future<void> _expandReferenceEndingAt(int end) async {
    final text = _body.text;
    final matches = findScriptureReferences(
      text.substring(0, end),
      widget.books,
    );
    if (matches.isEmpty) return;
    final match = matches.last;
    if (match.end != end || match.reference.verse == null) return;
    final raw = text.substring(match.start, match.end);
    final String? passage;
    try {
      passage = await widget.loadPassageText!(match.reference);
    } catch (_) {
      if (!_disposed) AppHaptics.reject();
      return;
    }
    if (!mounted || _disposed) return;
    if (passage == null || passage.trim().isEmpty) {
      AppHaptics.reject();
      return;
    }
    final current = _body.value;
    if (current.text.length < match.end ||
        current.text.substring(match.start, match.end) != raw) {
      return;
    }
    final replacement = '${match.text} «${passage.trim()}»';
    final updated = current.text.replaceRange(
      match.start,
      match.end,
      replacement,
    );
    final delta = replacement.length - raw.length;
    int shift(int offset) => offset >= match.end ? offset + delta : offset;
    final selection = current.selection.isValid
        ? TextSelection(
            baseOffset: shift(current.selection.baseOffset),
            extentOffset: shift(current.selection.extentOffset),
          )
        : TextSelection.collapsed(offset: updated.length);
    _body.value = TextEditingValue(text: updated, selection: selection);
    _lastBody = updated;
    _handleChanged();
  }

  Future<void> _saveManually() async {
    if (_manualSavePending) return;
    setState(() => _manualSavePending = true);
    _dirty = true;
    try {
      await _saveNow();
    } finally {
      if (mounted && !_disposed) {
        setState(() => _manualSavePending = false);
      }
    }
    if (!mounted || _disposed) return;
    if (_status == _SaveStatus.saved) {
      AppHaptics.confirm();
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Запись сохранена')));
    }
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
    _lastBody = text;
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
    // System back goes through the same close path as the header button so
    // pending edits are flushed before the editor leaves the tree.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final tagList = _tags.text
        .split(',')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    final isError = _status == _SaveStatus.error;
    final fieldFill = colorScheme.surfaceContainerHighest;

    InputDecoration pill(String hint, IconData icon) => InputDecoration(
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: fieldFill,
      prefixIcon: Icon(icon, size: 18, color: colorScheme.onSurfaceVariant),
      prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 48),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      counterText: '',
      border: OutlineInputBorder(
        borderRadius: AppRadii.sheetAll,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadii.sheetAll,
        borderSide: BorderSide(color: colorScheme.primary, width: 1.5),
      ),
    );

    final statusFg = isError ? colorScheme.error : colorScheme.onSurfaceVariant;
    // At very large text scales the labelled save button no longer fits next
    // to the title on narrow phones, so it collapses to an icon button with
    // the same tooltip and semantics.
    final compactHeader = MediaQuery.textScalerOf(context).scale(14) > 21;
    final saveIcon = _manualSavePending
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              key: Key('bible_record_save_progress'),
              strokeWidth: 2,
            ),
          )
        : Icon(
            Icons.save_rounded,
            size: 18,
            semanticLabel: compactHeader ? 'Сохранить' : null,
          );
    final onSavePressed = _manualSavePending ? null : _saveManually;

    return Column(
      key: const Key('bible_record_editor'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Fixed header: never scrolls and keeps its height when the status
        // text changes, so the editable area below never jumps.
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.xs,
          ),
          child: Row(
            children: <Widget>[
              IconButton(
                key: const Key('bible_record_close_button'),
                tooltip: 'Готово',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _close,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      widget.record == null
                          ? 'Новая запись'
                          : 'Редактировать запись',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: _statusText.isEmpty
                              ? null
                              : Icon(
                                  switch (_status) {
                                    _SaveStatus.saving => Icons.sync_rounded,
                                    _SaveStatus.saved =>
                                      Icons.cloud_done_rounded,
                                    _SaveStatus.error =>
                                      Icons.error_outline_rounded,
                                    _SaveStatus.idle => Icons.edit_rounded,
                                  },
                                  size: 14,
                                  color: statusFg,
                                ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Flexible(
                          child: Text(
                            _statusText,
                            key: const Key('bible_record_save_status'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: statusFg,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              ExpressivePress(
                pressedScale: ExpressivePress.cardScale,
                child: compactHeader
                    ? Tooltip(
                        message: 'Сохранить',
                        child: FilledButton.tonal(
                          key: const Key('bible_record_save_button'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                            ),
                          ),
                          onPressed: onSavePressed,
                          child: saveIcon,
                        ),
                      )
                    : FilledButton.tonalIcon(
                        key: const Key('bible_record_save_button'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: onSavePressed,
                        icon: saveIcon,
                        label: const Text(
                          'Сохранить',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.xs,
              AppSpacing.lg,
              AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // The editor fills all free height and scrolls inside itself,
                // so resizing for the keyboard only shrinks this area.
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: fieldFill,
                      borderRadius: AppRadii.extraLargeAll,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                          ),
                          child: Wrap(
                            children: <Widget>[
                              _formatButton(
                                const Key('record_format_heading'),
                                Icons.title_rounded,
                                'Заголовок строки',
                                () => _toggleLinePrefix('# '),
                              ),
                              _formatButton(
                                const Key('record_format_bold'),
                                Icons.format_bold_rounded,
                                'Жирный',
                                () => _wrapSelection('**'),
                              ),
                              _formatButton(
                                const Key('record_format_italic'),
                                Icons.format_italic_rounded,
                                'Курсив',
                                () => _wrapSelection('*'),
                              ),
                              _formatButton(
                                const Key('record_format_list'),
                                Icons.format_list_bulleted_rounded,
                                'Список',
                                () => _toggleLinePrefix('- '),
                              ),
                            ],
                          ),
                        ),
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: colorScheme.outlineVariant,
                        ),
                        Expanded(
                          child: TextField(
                            key: const Key('bible_record_input'),
                            controller: _body,
                            focusNode: _bodyFocus,
                            expands: true,
                            minLines: null,
                            maxLines: null,
                            maxLength: 5000,
                            textAlignVertical: TextAlignVertical.top,
                            textInputAction: TextInputAction.newline,
                            textCapitalization: TextCapitalization.sentences,
                            onChanged: _handleBodyChanged,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              height: 1.5,
                            ),
                            decoration: InputDecoration(
                              hintText:
                                  'Первая строка станет заголовком. '
                                  'Напишите «MF 6 33» и пробел — вставится стих.',
                              hintMaxLines: 3,
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.fromLTRB(
                                AppSpacing.lg,
                                AppSpacing.md,
                                AppSpacing.lg,
                                AppSpacing.md,
                              ),
                              counterStyle: theme.textTheme.labelSmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  key: const Key('bible_record_bottom_actions'),
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        key: const Key('bible_record_folder_input'),
                        controller: _folder,
                        maxLength: 100,
                        textInputAction: TextInputAction.next,
                        onChanged: _handleChanged,
                        decoration: pill('Папка', Icons.folder_rounded),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: TextField(
                        key: const Key('bible_record_tags_input'),
                        controller: _tags,
                        maxLength: 200,
                        textInputAction: TextInputAction.done,
                        onChanged: (value) {
                          setState(() {});
                          _handleChanged(value);
                        },
                        decoration: pill('Теги', Icons.sell_rounded),
                      ),
                    ),
                    IconButton(
                      key: const Key('bible_record_copy_button'),
                      tooltip: 'Копировать запись',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: const Icon(Icons.copy_all_rounded),
                      onPressed: _copy,
                    ),
                    if (_id != null && widget.onDelete != null)
                      IconButton(
                        key: const Key('bible_record_delete_button'),
                        tooltip: 'Удалить',
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: _delete,
                      ),
                  ],
                ),
                if (tagList.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  // One scrollable line keeps the footer height independent
                  // of how many tags were typed.
                  SingleChildScrollView(
                    key: const Key('bible_record_tag_chips'),
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        for (final tag in tagList)
                          Padding(
                            padding: const EdgeInsets.only(
                              right: AppSpacing.sm,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.md,
                                vertical: AppSpacing.xs,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHigh,
                                borderRadius: AppRadii.sheetAll,
                              ),
                              child: Text(
                                '#$tag',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
