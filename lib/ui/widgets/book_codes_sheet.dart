import 'package:material_ui/material_ui.dart';

import '../../domain/book_sections.dart';

import '../../domain/models/book.dart';
import '../app_theme.dart';
import '../haptics.dart';
import 'expressive_press.dart';
import 'app_surface_motion.dart';

enum _CodesFilter { all, oldTestament, newTestament }

/// Opens a modal bottom sheet displaying the full list of quick-input codes
/// and standard abbreviations for all books in [books].
Future<void> showBookCodesSheet(
  BuildContext context, {
  required List<Book> books,
  ValueChanged<Book>? onSelectBook,
}) {
  return showAppBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _BookCodesSheet(books: books, onSelectBook: onSelectBook),
  );
}

class _BookCodesSheet extends StatefulWidget {
  const _BookCodesSheet({required this.books, this.onSelectBook});

  final List<Book> books;
  final ValueChanged<Book>? onSelectBook;

  @override
  State<_BookCodesSheet> createState() => _BookCodesSheetState();
}

class _BookCodesSheetState extends State<_BookCodesSheet> {
  _CodesFilter _filter = _CodesFilter.all;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final otCount = widget.books.where((b) => b.id <= 39).length;
    final ntCount = widget.books.where((b) => b.id >= 40).length;
    final showFilters = otCount > 0 && ntCount > 0;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    final visibleBooks = switch (_filter) {
      _CodesFilter.all => widget.books,
      _CodesFilter.oldTestament =>
        widget.books.where((b) => b.id <= 39).toList(growable: false),
      _CodesFilter.newTestament =>
        widget.books.where((b) => b.id >= 40).toList(growable: false),
    };

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.82,
      child: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.sm,
                AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Список всех сокращений',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.onSelectBook != null
                              ? 'Код для быстрого ввода · нажмите на книгу для выбора'
                              : 'Коды книг для быстрого ввода',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const Key('close_codes_sheet_button'),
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
            ),
            if (showFilters) ...<Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.md,
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    HapticPress(
                      child: ChoiceChip(
                        key: const Key('codes_filter_all'),
                        label: Text('Все (${widget.books.length})'),
                        selected: _filter == _CodesFilter.all,
                        onSelected: (_) {
                          setState(() => _filter = _CodesFilter.all);
                        },
                      ),
                    ),
                    HapticPress(
                      child: ChoiceChip(
                        key: const Key('codes_filter_ot'),
                        label: Text('Ветхий Завет ($otCount)'),
                        selected: _filter == _CodesFilter.oldTestament,
                        onSelected: (_) {
                          setState(() => _filter = _CodesFilter.oldTestament);
                        },
                      ),
                    ),
                    HapticPress(
                      child: ChoiceChip(
                        key: const Key('codes_filter_nt'),
                        label: Text('Новый Завет ($ntCount)'),
                        selected: _filter == _CodesFilter.newTestament,
                        onSelected: (_) {
                          setState(() => _filter = _CodesFilter.newTestament);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                key: const Key('book_codes_list'),
                padding: EdgeInsets.fromLTRB(
                  0,
                  AppSpacing.xs,
                  0,
                  AppSpacing.xs + bottomInset,
                ),
                itemCount: visibleBooks.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, indent: 80),
                itemBuilder: (context, index) {
                  final book = visibleBooks[index];
                  final section = BookSection.of(book.id);
                  final badge = colorScheme.surfaceContainerHighest;
                  final showSectionHeader =
                      index == 0 ||
                      BookSection.of(visibleBooks[index - 1].id) != section;
                  final rawTile = ListTile(
                    key: Key('book_code_row_${book.id}'),
                    minTileHeight: 48,
                    leading: Container(
                      width: 52,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: badge,
                        borderRadius: AppRadii.smallAll,
                      ),
                      child: Text(
                        book.code,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    title: Text(
                      book.name,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: Text(
                      'Сокр.: ${book.abbr} · ${book.chapters} гл.',
                    ),
                    trailing: widget.onSelectBook != null
                        ? const Icon(Icons.chevron_right_rounded)
                        : null,
                    onTap: widget.onSelectBook == null
                        ? null
                        : () {
                            AppHaptics.tap();
                            Navigator.of(context).pop();
                            widget.onSelectBook!(book);
                          },
                  );
                  final tile = widget.onSelectBook == null
                      ? rawTile
                      : ExpressivePress(
                          pressedScale: ExpressivePress.cardScale,
                          child: rawTile,
                        );
                  if (!showSectionHeader) return tile;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Padding(
                        key: Key('book_section_${section.name}'),
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.md,
                          AppSpacing.lg,
                          AppSpacing.xs,
                        ),
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: colorScheme.onSurfaceVariant,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              section.title,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      tile,
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
