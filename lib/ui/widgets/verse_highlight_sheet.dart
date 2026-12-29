import 'package:material_ui/material_ui.dart';

import '../../domain/models/verse.dart';
import '../../domain/models/verse_highlight.dart';
import '../../domain/verse_highlight_spans.dart';
import '../app_theme.dart';
import '../typography.dart';
import '../verse_highlights_notifier.dart';
import '../haptics.dart';
import 'expressive_press.dart';
import 'app_surface_motion.dart';

/// Translucent highlight marker background adapted for Light, Dark, and AMOLED.
Color resolveHighlightDisplayColor(
  HighlightColor color,
  Brightness brightness,
) {
  final isDark = brightness == Brightness.dark;
  return switch (color) {
    HighlightColor.yellow =>
      isDark ? AppPalette.highlightYellowDark : AppPalette.highlightYellowLight,
    HighlightColor.green =>
      isDark ? AppPalette.highlightGreenDark : AppPalette.highlightGreenLight,
    HighlightColor.blue =>
      isDark ? AppPalette.highlightBlueDark : AppPalette.highlightBlueLight,
    HighlightColor.pink =>
      isDark ? AppPalette.highlightPinkDark : AppPalette.highlightPinkLight,
    HighlightColor.purple =>
      isDark ? AppPalette.highlightPurpleDark : AppPalette.highlightPurpleLight,
  };
}

/// Solid accent dot color representing [color] in swatches and lists.
Color resolveHighlightSwatchColor(HighlightColor color) {
  return switch (color) {
    HighlightColor.yellow => AppPalette.highlightYellowSwatch,
    HighlightColor.green => AppPalette.highlightGreenSwatch,
    HighlightColor.blue => AppPalette.highlightBlueSwatch,
    HighlightColor.pink => AppPalette.highlightPinkSwatch,
    HighlightColor.purple => AppPalette.highlightPurpleSwatch,
  };
}

/// Opens a modal bottom sheet allowing the user to select a word span or the
/// entire [verse], pick a marker color, save highlights, and remove existing ones.
Future<void> showVerseHighlightSheet(
  BuildContext context, {
  required String referenceTitle,
  required Verse verse,
  required VerseHighlightsNotifier highlightsNotifier,
}) {
  return showAppBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => _VerseHighlightSheet(
      referenceTitle: referenceTitle,
      verse: verse,
      highlightsNotifier: highlightsNotifier,
    ),
  );
}

class _VerseHighlightSheet extends StatefulWidget {
  const _VerseHighlightSheet({
    required this.referenceTitle,
    required this.verse,
    required this.highlightsNotifier,
  });

  final String referenceTitle;
  final Verse verse;
  final VerseHighlightsNotifier highlightsNotifier;

  @override
  State<_VerseHighlightSheet> createState() => _VerseHighlightSheetState();
}

class _VerseHighlightSheetState extends State<_VerseHighlightSheet> {
  late final List<VerseWordToken> _tokens;
  int? _startTokenIndex;
  int? _endTokenIndex;
  HighlightColor _selectedColor = HighlightColor.yellow;
  bool _selectAll = false;

  @override
  void initState() {
    super.initState();
    _tokens = tokenizeVerseWords(widget.verse.text);
  }

  ({int start, int end})? _pendingOffsets() {
    if (_selectAll && widget.verse.text.isNotEmpty) {
      return (start: 0, end: widget.verse.text.length);
    }
    if (_startTokenIndex == null || _tokens.isEmpty) {
      return null;
    }
    final first = _startTokenIndex!;
    final last = _endTokenIndex ?? first;
    final minIdx = first < last ? first : last;
    final maxIdx = first > last ? first : last;
    return (start: _tokens[minIdx].start, end: _tokens[maxIdx].end);
  }

  bool _isTokenSelected(int index) {
    if (_selectAll) {
      return true;
    }
    if (_startTokenIndex == null) {
      return false;
    }
    final first = _startTokenIndex!;
    final last = _endTokenIndex ?? first;
    final minIdx = first < last ? first : last;
    final maxIdx = first > last ? first : last;
    return index >= minIdx && index <= maxIdx;
  }

  void _handleWordTap(int index) {
    setState(() {
      _selectAll = false;
      if (_startTokenIndex == null) {
        _startTokenIndex = index;
        _endTokenIndex = null;
      } else if (_endTokenIndex == null && _startTokenIndex != index) {
        _endTokenIndex = index;
      } else {
        _startTokenIndex = index;
        _endTokenIndex = null;
      }
    });
  }

  Future<void> _applyHighlight() async {
    final range = _pendingOffsets();
    if (range == null || range.start >= range.end) {
      return;
    }
    await widget.highlightsNotifier.add(
      bookId: widget.verse.bookId,
      chapter: widget.verse.chapter,
      verse: widget.verse.verse,
      startOffset: range.start,
      endOffset: range.end,
      color: _selectedColor,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _selectAll = false;
      _startTokenIndex = null;
      _endTokenIndex = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pending = _pendingOffsets();

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.85,
        ),
        child: ValueListenableBuilder<List<VerseHighlight>>(
          valueListenable: widget.highlightsNotifier,
          builder: (context, _, _) {
            final existing = widget.highlightsNotifier.highlightsForVerse(
              bookId: widget.verse.bookId,
              chapter: widget.verse.chapter,
              verse: widget.verse.verse,
            );
            final previewHighlights = <VerseHighlight>[
              ...existing,
              if (pending != null)
                VerseHighlight(
                  id: 999999999,
                  bookId: widget.verse.bookId,
                  chapter: widget.verse.chapter,
                  verse: widget.verse.verse,
                  startOffset: pending.start,
                  endOffset: pending.end,
                  color: _selectedColor,
                  createdAt: DateTime.now().millisecondsSinceEpoch + 1000,
                ),
            ];
            final segments = buildVerseHighlightSegments(
              widget.verse.text,
              previewHighlights,
            );

            return SingleChildScrollView(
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
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'Выделение · ${widget.referenceTitle}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      HapticPress(
                        child: ActionChip(
                          key: const Key('highlight_select_all_button'),
                          label: const Text('Весь стих'),
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          onPressed: () {
                            setState(() {
                              _selectAll = !_selectAll;
                              _startTokenIndex = null;
                              _endTokenIndex = null;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Text.rich(
                        TextSpan(
                          style: AppTypography.scripture(
                            base: theme.textTheme.bodyLarge,
                          ),
                          children: <InlineSpan>[
                            for (final seg in segments)
                              TextSpan(
                                text: seg.text,
                                style: seg.color == null
                                    ? null
                                    : TextStyle(
                                        backgroundColor:
                                            resolveHighlightDisplayColor(
                                              seg.color!,
                                              theme.brightness,
                                            ),
                                      ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Нажмите первое и последнее слово фрагмента:',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (var i = 0; i < _tokens.length; i++)
                        HapticPress(
                          child: FilterChip(
                            key: Key('highlight_word_$i'),
                            label: Text(_tokens[i].text),
                            selected: _isTokenSelected(i),
                            onSelected: (_) => _handleWordTap(i),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      for (final color in HighlightColor.values)
                        Semantics(
                          button: true,
                          selected: _selectedColor == color,
                          label: 'Цвет ${color.labelRu}',
                          child: HapticPress(
                            child: ExpressivePress(
                              child: InkWell(
                                key: Key('highlight_color_${color.storageKey}'),
                                customBorder: const CircleBorder(),
                                onTap: () =>
                                    setState(() => _selectedColor = color),
                                child: SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: Center(
                                    child: Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: resolveHighlightSwatchColor(
                                          color,
                                        ),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: _selectedColor == color
                                              ? colorScheme.onSurface
                                              : AppPalette.transparent,
                                          width: 2.5,
                                        ),
                                      ),
                                      child: _selectedColor == color
                                          ? Icon(
                                              Icons.check_rounded,
                                              size: 18,
                                              color:
                                                  resolveHighlightSwatchColor(
                                                        color,
                                                      ).computeLuminance() >
                                                      0.45
                                                  ? AppPalette.onLightMetal
                                                  : AppPalette.white,
                                            )
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ExpressivePress(
                    pressedScale: ExpressivePress.cardScale,
                    child: FilledButton.icon(
                      key: const Key('highlight_apply_button'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: pending != null ? _applyHighlight : null,
                      icon: const Icon(Icons.border_color_rounded),
                      label: const Text('Выделить'),
                    ),
                  ),
                  if (existing.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 16),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            'Сохранённые выделения (${existing.length})',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        ExpressivePress(
                          pressedScale: ExpressivePress.cardScale,
                          child: TextButton(
                            key: const Key('highlight_clear_all_button'),
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: () =>
                                widget.highlightsNotifier.clearForVerse(
                                  bookId: widget.verse.bookId,
                                  chapter: widget.verse.chapter,
                                  verse: widget.verse.verse,
                                ),
                            child: const Text('Очистить все'),
                          ),
                        ),
                      ],
                    ),
                    for (final h in existing)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 10,
                          backgroundColor: resolveHighlightSwatchColor(h.color),
                        ),
                        title: Text(
                          h.extractExcerpt(widget.verse.text).isEmpty
                              ? h.color.labelRu
                              : '«${h.extractExcerpt(widget.verse.text)}»',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(h.color.labelRu),
                        trailing: IconButton(
                          key: Key('highlight_delete_${h.id}'),
                          tooltip: 'Удалить выделение',
                          constraints: const BoxConstraints(
                            minWidth: 48,
                            minHeight: 48,
                          ),
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: h.id == null
                              ? null
                              : () => widget.highlightsNotifier.remove(h.id!),
                        ),
                      ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
