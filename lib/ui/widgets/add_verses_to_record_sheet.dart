import 'package:material_ui/material_ui.dart';

import '../../data/bible_repository.dart';
import '../../domain/models/bible_record.dart';
import '../../domain/models/book.dart';
import '../../domain/scripture_text_parser.dart';
import '../app_theme.dart';
import '../haptics.dart';
import 'bible_record_dialog.dart';
import 'expressive_press.dart';
import 'app_surface_motion.dart';
import 'loading_state.dart';

/// Opens a bottom sheet allowing the user to append [versesText] to an
/// existing personal record or create a new record with these verses.
/// Returns a user-facing status message, or `null` when dismissed.
Future<String?> showAddVersesToRecordSheet(
  BuildContext context, {
  required BibleRepository repository,
  required List<Book> books,
  required String versesText,
}) {
  return showAppBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _AddVersesToRecordSheet(
      repository: repository,
      books: books,
      versesText: versesText,
    ),
  );
}

class _AddVersesToRecordSheet extends StatefulWidget {
  const _AddVersesToRecordSheet({
    required this.repository,
    required this.books,
    required this.versesText,
  });

  final BibleRepository repository;
  final List<Book> books;
  final String versesText;

  @override
  State<_AddVersesToRecordSheet> createState() =>
      _AddVersesToRecordSheetState();
}

class _AddVersesToRecordSheetState extends State<_AddVersesToRecordSheet> {
  List<BibleRecord>? _records;
  bool _loading = true;
  bool _loadError = false;
  int? _savingRecordId;
  bool _creatingNew = false;
  String? _saveError;

  bool get _saving => _savingRecordId != null || _creatingNew;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = false;
    });
    try {
      final records = await widget.repository.listBibleRecords();
      if (!mounted) {
        return;
      }
      setState(() {
        _records = records;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _loadError = true;
      });
    }
  }

  Future<void> _addToExisting(BibleRecord record) async {
    if (_saving) {
      return;
    }
    final id = record.id;
    if (id == null) {
      return;
    }
    setState(() {
      _savingRecordId = id;
      _saveError = null;
    });
    try {
      final combined = record.text.trim().isEmpty
          ? widget.versesText
          : '${record.text}\n${widget.versesText}';
      final normalized = normalizeScriptureText(combined, widget.books);
      final updated = await widget.repository.updateBibleRecord(
        id: id,
        text: normalized,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      if (!mounted) {
        return;
      }
      if (updated == null) {
        AppHaptics.reject();
        setState(() {
          _savingRecordId = null;
          _saveError = 'Запись больше не существует';
        });
        return;
      }
      AppHaptics.confirm();
      Navigator.of(context).pop('Стихи добавлены в запись');
    } catch (_) {
      if (!mounted) {
        return;
      }
      AppHaptics.reject();
      setState(() {
        _savingRecordId = null;
        _saveError = 'Не удалось сохранить запись. Попробуйте ещё раз.';
      });
    }
  }

  Future<void> _createNew() async {
    if (_saving) {
      return;
    }
    final result = await showBibleRecordDialog(
      context,
      books: widget.books,
      initialText: widget.versesText,
      isEditing: false,
    );
    if (!mounted || result == null || result.deleted || result.text == null) {
      return;
    }
    setState(() {
      _creatingNew = true;
      _saveError = null;
    });
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      await widget.repository.addBibleRecord(
        text: result.text!,
        title: result.title,
        folder: result.folder,
        tags: result.tags,
        createdAt: now,
        updatedAt: now,
      );
      if (!mounted) {
        return;
      }
      AppHaptics.confirm();
      Navigator.of(context).pop('Запись создана');
    } catch (_) {
      if (!mounted) {
        return;
      }
      AppHaptics.reject();
      setState(() {
        _creatingNew = false;
        _saveError = 'Не удалось сохранить запись. Попробуйте ещё раз.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg + media.viewInsets.bottom,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.75),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Добавить стихи в запись',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    key: const Key('add_to_record_close_button'),
                    tooltip: 'Закрыть',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                widget.versesText,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              if (_saveError != null) ...<Widget>[
                Text(
                  _saveError!,
                  key: const Key('add_to_record_save_error'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              ExpressivePress(
                pressedScale: ExpressivePress.cardScale,
                child: FilledButton.icon(
                  key: const Key('add_to_record_new_button'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _saving ? null : _createNew,
                  icon: _creatingNew
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            key: Key('add_to_record_new_progress'),
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.note_add_rounded),
                  label: const Text('Новая запись'),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(child: _buildBody(theme)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_loading) {
      return DelayedLoading(
        semanticLabel: 'Загрузка записей',
        builder: (context) => _RecordPickSkeleton(
          key: const Key('add_to_record_loading'),
          theme: theme,
        ),
      );
    }
    if (_loadError) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              'Записи не открылись',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Попробуйте загрузить список ещё раз.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: OutlinedButton(
                key: const Key('add_to_record_retry_button'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                onPressed: _load,
                child: const Text('Повторить'),
              ),
            ),
          ],
        ),
      );
    }
    final records = _records ?? const <BibleRecord>[];
    if (records.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
        child: Text(
          'Записей пока нет. Начните первую — она появится в этом списке.',
          key: const Key('add_to_record_empty_text'),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      itemCount: records.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final record = records[index];
        final title = record.sortTitle;
        return ExpressivePress(
          pressedScale: ExpressivePress.cardScale,
          child: ListTile(
            key: Key('add_to_record_pick_${record.id}'),
            minTileHeight: 48,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
            ),
            leading: Icon(
              record.pinned ? Icons.push_pin_rounded : Icons.sticky_note_2_rounded,
            ),
            title: Text(
              title.isEmpty ? 'Запись без названия' : title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: record.folder.trim().isEmpty
                ? null
                : Text(
                    record.folder,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
            trailing: _savingRecordId == record.id
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      key: Key('add_to_record_progress_${record.id}'),
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.add_rounded),
            onTap: _saving ? null : () => _addToExisting(record),
          ),
        );
      },
    );
  }
}

/// Quiet skeleton with the same ListTile geometry as the record picker.
class _RecordPickSkeleton extends StatelessWidget {
  const _RecordPickSkeleton({super.key, required this.theme});

  final ThemeData theme;

  static const int _rowCount = 4;

  @override
  Widget build(BuildContext context) {
    final titleLine = skeletonLineHeight(context, theme.textTheme.bodyLarge);
    final subtitleLine = skeletonLineHeight(
      context,
      theme.textTheme.bodyMedium,
    );

    Widget lineSlot(double slotHeight, double factor) {
      final barHeight = (slotHeight * 0.55).clamp(10.0, 16.0);
      return SizedBox(
        height: slotHeight,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: factor,
            child: SkeletonBox(height: barHeight),
          ),
        ),
      );
    }

    return SkeletonShimmer(
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _rowCount,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) => ListTile(
          minTileHeight: 48,
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          leading: const SkeletonBox(width: 24, height: 24),
          title: lineSlot(titleLine, 0.58),
          subtitle: index.isEven ? lineSlot(subtitleLine, 0.34) : null,
          trailing: const SkeletonBox(width: 24, height: 24),
        ),
      ),
    );
  }
}
