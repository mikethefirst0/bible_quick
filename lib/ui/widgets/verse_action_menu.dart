import 'package:material_ui/material_ui.dart';

/// Actions available from the reader verse long-press menu.
enum VerseMenuAction {
  copy,
  selectMultiple,
  toggleBookmark,
  editNote,
  highlightText,
  parallelPassages,
  crossReferences,
  pinChapterShortcut,
}

/// Displays a modal action sheet for a verse or selected verse range.
///
/// Order: copy, select multiple | other translations, cross-references |
/// note, highlight | bookmark, home-screen shortcut.
Future<VerseMenuAction?> showVerseActionMenu(
  BuildContext context, {
  required String referenceTitle,
  bool showSelectMultiple = true,
  bool showBookmarkAction = false,
  bool isBookmarked = false,
  bool showNoteAction = false,
  bool hasNote = false,
  bool showHighlightAction = false,
  bool showParallelAction = false,
  int parallelCount = 0,
  bool showCrossReferencesAction = false,
  int crossReferenceCount = 0,
  bool showPinShortcutAction = false,
}) {
  return showModalBottomSheet<VerseMenuAction>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      void pop(VerseMenuAction action) =>
          Navigator.of(sheetContext).pop(action);

      Widget tile({
        required String key,
        required IconData icon,
        required String title,
        required VerseMenuAction action,
      }) {
        return ListTile(
          key: Key(key),
          minTileHeight: 48,
          leading: Icon(icon),
          title: Text(title),
          onTap: () => pop(action),
        );
      }

      const groupGap = Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Divider(height: 1, indent: 16, endIndent: 16),
      );

      final compareTools = <Widget>[
        if (showParallelAction || parallelCount > 0)
          tile(
            key: 'verse_menu_parallel',
            icon: Icons.translate,
            title: 'Другие переводы',
            action: VerseMenuAction.parallelPassages,
          ),
        if (showCrossReferencesAction || crossReferenceCount > 0)
          tile(
            key: 'verse_menu_cross_refs',
            icon: Icons.alt_route,
            title: crossReferenceCount > 0
                ? 'Перекрёстные ссылки ($crossReferenceCount)'
                : 'Перекрёстные ссылки',
            action: VerseMenuAction.crossReferences,
          ),
      ];

      final studyTools = <Widget>[
        if (showNoteAction)
          tile(
            key: 'verse_menu_note',
            icon: Icons.edit_note,
            title: hasNote ? 'Изменить заметку' : 'Заметка',
            action: VerseMenuAction.editNote,
          ),
        if (showHighlightAction)
          tile(
            key: 'verse_menu_highlight',
            icon: Icons.border_color_outlined,
            title: 'Выделить текст',
            action: VerseMenuAction.highlightText,
          ),
      ];

      final keepTools = <Widget>[
        if (showBookmarkAction)
          tile(
            key: 'verse_menu_bookmark',
            icon: isBookmarked ? Icons.bookmark : Icons.bookmark_border,
            title: isBookmarked ? 'Удалить закладку' : 'Закладка',
            action: VerseMenuAction.toggleBookmark,
          ),
        if (showPinShortcutAction)
          tile(
            key: 'verse_menu_pin_shortcut',
            icon: Icons.add_to_home_screen,
            title: 'Ярлык на рабочий стол',
            action: VerseMenuAction.pinChapterShortcut,
          ),
      ];

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  referenceTitle,
                  key: const Key('verse_menu_title'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Divider(height: 1),
              tile(
                key: 'verse_menu_copy',
                icon: Icons.copy,
                title: 'Копировать',
                action: VerseMenuAction.copy,
              ),
              if (showSelectMultiple)
                tile(
                  key: 'verse_menu_select_multiple',
                  icon: Icons.checklist,
                  title: 'Выбрать несколько',
                  action: VerseMenuAction.selectMultiple,
                ),
              if (compareTools.isNotEmpty) ...<Widget>[
                groupGap,
                ...compareTools,
              ],
              if (studyTools.isNotEmpty) ...<Widget>[groupGap, ...studyTools],
              if (keepTools.isNotEmpty) ...<Widget>[groupGap, ...keepTools],
            ],
          ),
        ),
      );
    },
  );
}
