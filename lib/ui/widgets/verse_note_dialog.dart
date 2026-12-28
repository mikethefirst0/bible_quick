import 'package:material_ui/material_ui.dart';

import '../../domain/bookmarks_controller.dart';
import 'expressive_press.dart';
import 'app_surface_motion.dart';

/// Explicit wrapper returned by [showVerseNoteDialog] so clearing a note
/// (`VerseNoteResult(null)`) is distinct from cancelling (`null`).
class VerseNoteResult {
  /// Creates a [VerseNoteResult].
  const VerseNoteResult(this.note);

  /// Normalized note text, or `null` when cleared.
  final String? note;
}

/// Shows a Material 3 dialog to create, edit, or delete a note attached to
/// a verse bookmark.
Future<VerseNoteResult?> showVerseNoteDialog(
  BuildContext context, {
  required String referenceTitle,
  String? initialNote,
}) {
  return showAppDialog<VerseNoteResult>(
    context: context,
    builder: (dialogContext) => _VerseNoteDialog(
      referenceTitle: referenceTitle,
      initialNote: initialNote,
    ),
  );
}

class _VerseNoteDialog extends StatefulWidget {
  const _VerseNoteDialog({required this.referenceTitle, this.initialNote});

  final String referenceTitle;
  final String? initialNote;

  @override
  State<_VerseNoteDialog> createState() => _VerseNoteDialogState();
}

class _VerseNoteDialogState extends State<_VerseNoteDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialNote ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasInitialNote =
        BookmarksController.normalizeNote(widget.initialNote) != null;

    return AlertDialog(
      title: Text('Заметка · ${widget.referenceTitle}'),
      content: TextField(
        key: const Key('verse_note_input'),
        controller: _controller,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        maxLength: 500,
        textInputAction: TextInputAction.newline,
        decoration: const InputDecoration(
          hintText: 'Введите заметку к стиху...',
          border: OutlineInputBorder(),
        ),
      ),
      actions: <Widget>[
        if (hasInitialNote)
          ExpressivePress(
            pressedScale: ExpressivePress.cardScale,
            child: TextButton(
              key: const Key('verse_note_delete_button'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () =>
                  Navigator.of(context).pop(const VerseNoteResult(null)),
              child: const Text('Удалить'),
            ),
          ),
        ExpressivePress(
          pressedScale: ExpressivePress.cardScale,
          child: TextButton(
            key: const Key('verse_note_cancel_button'),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Отмена'),
          ),
        ),
        ExpressivePress(
          pressedScale: ExpressivePress.cardScale,
          child: FilledButton(
            key: const Key('verse_note_save_button'),
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => Navigator.of(context).pop(
              VerseNoteResult(
                BookmarksController.normalizeNote(_controller.text),
              ),
            ),
            child: const Text('Сохранить'),
          ),
        ),
      ],
    );
  }
}
