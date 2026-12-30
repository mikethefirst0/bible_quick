import 'package:material_ui/material_ui.dart';

import '../app_theme.dart';
import 'expressive_press.dart';
import 'app_surface_motion.dart';

/// Actions available from the reader verse long-press menu.
enum VerseMenuAction {
  copy,
  toggleBookmark,
  editNote,
  highlightText,
  parallelPassages,
  crossReferences,
  addToRecord,
  pinChapterShortcut,
  toggleFavourite,
}

/// Displays a modal action sheet for a verse or selected verse range.
///
/// Order: copy | other translations, cross-references |
/// note, highlight, record | favourite, bookmark, home-screen shortcut.
Future<VerseMenuAction?> showVerseActionMenu(
  BuildContext context, {
  required String referenceTitle,
  bool showFavouriteAction = false,
  bool isFavourite = false,
  bool showBookmarkAction = false,
  bool isBookmarked = false,
  bool showNoteAction = false,
  bool hasNote = false,
  bool showHighlightAction = false,
  bool showRecordAction = false,
  bool showParallelAction = false,
  int parallelCount = 0,
  bool showCrossReferencesAction = false,
  int crossReferenceCount = 0,
  bool showPinShortcutAction = false,
}) {
  return showAppBottomSheet<VerseMenuAction>(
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
        return ExpressivePress(
          pressedScale: ExpressivePress.cardScale,
          child: ListTile(
            key: Key(key),
            minTileHeight: 48,
            leading: Icon(icon),
            title: Text(title),
            onTap: () => pop(action),
          ),
        );
      }

      const groupGap = Padding(
        padding: EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Divider(height: 1, indent: 16, endIndent: 16),
      );

      final compareTools = <Widget>[
        if (showParallelAction || parallelCount > 0)
          tile(
            key: 'verse_menu_parallel',
            icon: Icons.translate_rounded,
            title: 'Другие переводы',
            action: VerseMenuAction.parallelPassages,
          ),
        if (showCrossReferencesAction || crossReferenceCount > 0)
          tile(
            key: 'verse_menu_cross_refs',
            icon: Icons.alt_route_rounded,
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
            icon: Icons.edit_note_rounded,
            title: hasNote ? 'Изменить заметку' : 'Заметка',
            action: VerseMenuAction.editNote,
          ),
        if (showHighlightAction)
          tile(
            key: 'verse_menu_highlight',
            icon: Icons.border_color_rounded,
            title: 'Выделить текст',
            action: VerseMenuAction.highlightText,
          ),
        if (showRecordAction)
          tile(
            key: 'verse_menu_record',
            icon: Icons.bookmarks_rounded,
            title: 'В запись',
            action: VerseMenuAction.addToRecord,
          ),
      ];

      final keepTools = <Widget>[
        if (showFavouriteAction)
          tile(
            key: 'verse_menu_favourite',
            icon: isFavourite
                ? Icons.favorite_rounded
                : Icons.favorite_border_rounded,
            title: isFavourite
                ? 'Убрать из любимого'
                : 'Сделать любимым',
            action: VerseMenuAction.toggleFavourite,
          ),
        if (showBookmarkAction)
          tile(
            key: 'verse_menu_bookmark',
            icon: isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
            title: isBookmarked ? 'Удалить закладку' : 'Закладка',
            action: VerseMenuAction.toggleBookmark,
          ),
        if (showPinShortcutAction)
          tile(
            key: 'verse_menu_pin_shortcut',
            icon: Icons.add_to_home_screen_rounded,
            title: 'Ярлык на рабочий стол',
            action: VerseMenuAction.pinChapterShortcut,
          ),
      ];

      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.xs,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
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
                icon: Icons.copy_rounded,
                title: 'Копировать',
                action: VerseMenuAction.copy,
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
