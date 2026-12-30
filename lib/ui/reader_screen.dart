import 'cross_reference_notifier.dart';
import 'extended_mode_notifier.dart';

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../data/android_launcher_bridge.dart';
import '../data/bible_repository.dart';
import '../domain/book_abbreviations.dart';
import '../domain/book_catalog_translation.dart';
import '../domain/bookmarks_controller.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/book.dart';
import '../domain/models/bookmark.dart';
import '../domain/models/footnote.dart';
import '../domain/models/heading.dart';
import '../domain/models/home_verse.dart';
import '../domain/models/verse.dart';
import '../domain/models/verse_highlight.dart';
import '../domain/parallel_passages.dart';
import '../domain/search_query.dart';
import '../domain/search_snippet.dart';
import '../domain/verse_copy_formatter.dart';
import '../domain/verse_highlight_spans.dart';
import '../domain/versification_mapper.dart';
import 'app_settings_notifier.dart';
import 'app_theme.dart';
import 'bookmarks_notifier.dart';
import 'fast_page_route.dart';
import 'focus_order.dart';
import 'haptics.dart';
import 'motion.dart';
import 'recent_passages_notifier.dart';
import 'settings_sheet.dart';
import 'tabular_figures.dart';
import 'typography.dart';
import 'verse_highlights_notifier.dart';
import 'verse_selection_notifier.dart';
import 'widgets/add_verses_to_record_sheet.dart';
import 'widgets/chapter_pager.dart';
import 'widgets/empty_state_view.dart';
import 'widgets/expressive_press.dart';
import 'widgets/parallel_passages_sheet.dart';
import 'widgets/reader_chrome.dart';
import 'widgets/responsive_container.dart';
import 'widgets/verse_action_menu.dart';
import 'widgets/verse_highlight_sheet.dart';
import 'widgets/verse_note_dialog.dart';
import 'widgets/app_surface_motion.dart';

// Tabular digits occupy roughly 0.62 em, so the gutter fits the widest number
// in the chapter plus a 4 dp gap between the number and the verse text.
const double _verseDigitWidthEm = 0.62;

int _maxVerseDigits(Iterable<Verse> verses) {
  var digits = 1;
  for (final verse in verses) {
    final length = '${verse.verse}'.length;
    if (length > digits) digits = length;
  }
  return digits;
}

double _verseNumberGutter(
  BuildContext context, {
  required int maxDigits,
  required double superscriptSize,
}) {
  final double scaled = MediaQuery.textScalerOf(context).scale(superscriptSize);
  return maxDigits * scaled * _verseDigitWidthEm + AppSpacing.xs;
}

/// Centers the chapter header inside the reading column. Keeps the shared
/// [ResponsiveContainer] wrapper as the tablet-column contract for the screen.
Widget _readerHeaderContainer({
  required Widget child,
  required double maxWidth,
}) {
  return ResponsiveContainer(
    maxWidth: maxWidth,
    child: SizedBox(width: maxWidth, child: child),
  );
}

/// Centers a chapter row inside the reading column while keeping the exact
/// column geometry the previous single `Column` produced (stretched children,
/// shrink-wrapped height so the enclosing sliver can size the row). Body rows
/// skip [ResponsiveContainer] to avoid one extra wrapper per built verse.
Widget _readerColumnItem({required Widget child, required double maxWidth}) {
  return Align(
    alignment: Alignment.topCenter,
    heightFactor: 1.0,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: SizedBox(width: maxWidth, child: child),
    ),
  );
}

enum _ChapterEntryKind { header, heading, verse }

/// One lazily built row of the reader chapter list.
class _ChapterEntry {
  const _ChapterEntry.header()
    : kind = _ChapterEntryKind.header,
      verse = null,
      heading = null;

  const _ChapterEntry.heading(Heading this.heading)
    : kind = _ChapterEntryKind.heading,
      verse = null;

  const _ChapterEntry.verse(Verse this.verse)
    : kind = _ChapterEntryKind.verse,
      heading = null;

  final _ChapterEntryKind kind;
  final Verse? verse;
  final Heading? heading;
}

/// Chapter reader screen with superscript verse numbers, typography settings,
/// fading verse highlight, chapter swipe + top/bottom navigation, wakelock,
/// multi-verse selection, clipboard copy, and long-press verse actions.
class ReaderScreen extends StatefulWidget {
  /// Creates a [ReaderScreen].
  const ReaderScreen({
    required this.book,
    required this.chapter,
    required this.verses,
    this.footnotes = const <Footnote>[],
    this.headings = const <Heading>[],
    this.highlightedVerse,
    this.searchQuery,
    this.bookAbbr,
    this.settings = const AppSettings(),
    this.highlightDuration = const Duration(milliseconds: 2500),
    this.activeTranslation,
    this.onToggleTranslation,
    this.onPreviousChapter,
    this.onNextChapter,
    this.onOpenSettings,
    this.onPinChapterShortcut,
    this.onToggleBookmark,
    this.isBookmarked,
    this.onToggleFavouriteVerse,
    this.isFavouriteVerse,
    this.onEditNote,
    this.noteForVerse,
    this.onHighlightVerse,
    this.highlightsForVerse,
    this.parallelCountForVerse,
    this.onOpenParallelPassages,
    this.onOpenCrossReferences,
    this.onAddVersesToRecord,
    this.copyToClipboard,
    this.onSetWakelock,
    this.peekChapterVerses,
    super.key,
  });

  /// Book displayed on this screen.
  final Book book;

  /// Current chapter number (1-based).
  final int chapter;

  /// Verses of [chapter], sorted or in display order.
  final List<Verse> verses;

  /// Footnotes belonging to [chapter]. Notes with a non-null `offset` render
  /// an inline `*` marker at that UTF-16 offset in the verse text; all notes
  /// are listed in the chapter footnotes sheet.
  final List<Footnote> footnotes;

  /// Chapter headings/superscriptions rendered in document order relative to
  /// the verses they follow ([Heading.afterVerse] 0 means before verse 1).
  final List<Heading> headings;

  /// Optional verse number to highlight and auto-scroll into view.
  final int? highlightedVerse;

  /// Search query whose matched words are emphasized in verse text.
  final CompiledSearchQuery? searchQuery;

  /// Optional override for book abbreviation (defaults via [bookAbbreviationFor]).
  final String? bookAbbr;

  /// Active typography and wakelock settings.
  final AppSettings settings;

  /// Duration before the target verse highlight smoothly fades out.
  final Duration highlightDuration;

  /// Active Bible translation shown as a compact toggle button when provided.
  final BibleTranslation? activeTranslation;

  /// Optional callback toggling between NWT and Synodal translations.
  final VoidCallback? onToggleTranslation;

  /// Optional callback when navigating to the previous chapter.
  final VoidCallback? onPreviousChapter;

  /// Optional callback when navigating to the next chapter.
  final VoidCallback? onNextChapter;

  /// Optional callback opening the reader settings modal sheet.
  final VoidCallback? onOpenSettings;

  /// Optional callback requesting a home screen shortcut for the active chapter.
  final VoidCallback? onPinChapterShortcut;

  /// Optional callback when toggling bookmark for a verse.
  final Future<void> Function(Verse verse)? onToggleBookmark;

  /// Optional predicate returning whether [verse] is bookmarked.
  final bool Function(Verse verse)? isBookmarked;

  /// Optional callback toggling the favourite verse for [verse].
  final Future<void> Function(Verse verse)? onToggleFavouriteVerse;

  /// Optional predicate returning whether [verse] is the favourite verse.
  final bool Function(Verse verse)? isFavouriteVerse;

  /// Optional callback when creating or editing a note for a verse.
  final Future<void> Function(Verse verse)? onEditNote;

  /// Optional lookup returning the saved note for [verse], or `null`.
  final String? Function(Verse verse)? noteForVerse;

  /// Optional callback opening the in-verse text highlighter for [verse].
  final Future<void> Function(Verse verse)? onHighlightVerse;

  /// Optional lookup returning saved in-verse highlights for [verse].
  final List<VerseHighlight> Function(Verse verse)? highlightsForVerse;

  /// Optional lookup returning how many parallel passages exist for [verse].
  final int Function(Verse verse)? parallelCountForVerse;

  /// Optional callback opening parallel passages for [verse].
  final Future<void> Function(Verse verse)? onOpenParallelPassages;

  /// Opens cross-references for a verse.
  final Future<void> Function(Verse verse)? onOpenCrossReferences;

  /// Appends selected verses to a personal record from the verse menu.
  final Future<void> Function(List<Verse> verses)? onAddVersesToRecord;

  /// Optional clipboard writer; defaults to [Clipboard.setData].
  final Future<void> Function(String text)? copyToClipboard;

  /// Optional wakelock setter (primarily for tests); defaults to `WakelockPlus`.
  final Future<void> Function(bool enable)? onSetWakelock;

  /// Optional cached verses lookup for a neighbour chapter shown as a static
  /// preview while swiping between chapters. Returns `null` when the chapter
  /// is not cached yet; the preview then shows only the chapter heading.
  final List<Verse>? Function(int chapter)? peekChapterVerses;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  late final VerseSelectionNotifier _selectionNotifier;
  late final ScrollController _scrollController;
  late final ValueNotifier<bool> _highlightActive;
  GlobalKey _highlightedVerseKey = GlobalKey();
  Timer? _highlightTimer;
  int _highlightGeneration = 0;
  int _highlightScrollToken = 0;
  static const int _maxHighlightSeekSteps = 12;
  List<_ChapterEntry>? _entriesCache;
  final Map<int, Offset> _activePointers = <int, Offset>{};
  final Map<int, int?> _pointerStartVerses = <int, int?>{};
  final Set<int> _twoFingerPointers = <int>{};
  final Map<int, GlobalKey> _verseKeys = <int, GlobalKey>{};
  bool _twoFingerSelectionActive = false;
  bool _twoFingerCancelled = false;
  bool _suppressTileGestures = false;
  int? _twoFingerAnchorVerse;
  int? _twoFingerHoveredVerse;
  Set<int> _twoFingerBaseSelection = const <int>{};

  @override
  void initState() {
    super.initState();
    _selectionNotifier = VerseSelectionNotifier();
    _scrollController = ScrollController();
    _highlightActive = ValueNotifier<bool>(false);
    _scheduleHighlightFade();
    _scheduleScrollToHighlightedVerse();
    _applyWakelock(widget.settings.keepScreenOn);
  }

  @override
  void didUpdateWidget(covariant ReaderScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final chapterChanged =
        oldWidget.book.id != widget.book.id ||
        oldWidget.chapter != widget.chapter;
    final contentChanged =
        chapterChanged ||
        !identical(oldWidget.verses, widget.verses) ||
        !identical(oldWidget.headings, widget.headings);
    if (contentChanged) {
      _entriesCache = null;
      _highlightScrollToken++;
      // Recreate GlobalKeys for new content so lazy sliver children are never
      // reparented with stale semantics parents when chapters switch.
      _verseKeys.clear();
    }
    if (contentChanged ||
        oldWidget.highlightedVerse != widget.highlightedVerse) {
      _highlightedVerseKey = GlobalKey();
    }
    if (chapterChanged) {
      _selectionNotifier.clear();
      _resetGestureTracking();
    }

    if (chapterChanged ||
        oldWidget.highlightedVerse != widget.highlightedVerse) {
      _scheduleHighlightFade();
    }

    if (chapterChanged ||
        oldWidget.highlightedVerse != widget.highlightedVerse ||
        oldWidget.verses.length != widget.verses.length) {
      if (widget.highlightedVerse != null) {
        _scheduleScrollToHighlightedVerse();
      } else if (chapterChanged && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    }

    if (oldWidget.settings.keepScreenOn != widget.settings.keepScreenOn) {
      _applyWakelock(widget.settings.keepScreenOn);
    }
  }

  void _scheduleHighlightFade() {
    _highlightTimer?.cancel();
    _highlightTimer = null;
    final generation = ++_highlightGeneration;
    if (widget.highlightedVerse == null) {
      _highlightActive.value = false;
      return;
    }
    // Start from the plain verse background so the target highlight fades in
    // on defaultEffects once the frame with the verse is on screen, then hold
    // it for [highlightDuration] and fade out again.
    _highlightActive.value = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _highlightGeneration) {
        return;
      }
      _highlightActive.value = true;
      _highlightTimer = Timer(widget.highlightDuration, () {
        if (mounted && generation == _highlightGeneration) {
          _highlightActive.value = false;
        }
      });
    });
  }

  /// Chapter rows in document order: the large header, section headings and
  /// verse tiles. Built once per chapter content and reused by the lazy list
  /// and the highlight scroll seeker.
  List<_ChapterEntry> get _chapterEntries =>
      _entriesCache ??= _buildChapterEntries();

  List<_ChapterEntry> _buildChapterEntries() {
    final entries = <_ChapterEntry>[const _ChapterEntry.header()];
    final sortedHeadings = List<Heading>.of(widget.headings)
      ..sort((a, b) {
        final byVerse = a.afterVerse.compareTo(b.afterVerse);
        return byVerse != 0 ? byVerse : a.order.compareTo(b.order);
      });
    var headingIndex = 0;
    for (final verse in widget.verses) {
      while (headingIndex < sortedHeadings.length &&
          sortedHeadings[headingIndex].afterVerse < verse.verse) {
        entries.add(_ChapterEntry.heading(sortedHeadings[headingIndex]));
        headingIndex++;
      }
      entries.add(_ChapterEntry.verse(verse));
    }
    while (headingIndex < sortedHeadings.length) {
      entries.add(_ChapterEntry.heading(sortedHeadings[headingIndex]));
      headingIndex++;
    }
    return entries;
  }

  void _scheduleScrollToHighlightedVerse() {
    if (widget.highlightedVerse == null) {
      return;
    }
    final token = ++_highlightScrollToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _seekToHighlightedVerse(token, 0);
    });
  }

  /// Brings [ReaderScreen.highlightedVerse] into view in the lazy chapter
  /// list. When the tile is already built the scroll lands on the exact
  /// position; otherwise every frame jumps towards the estimated row offset
  /// (measured from the currently built verse tiles) until the tile is built,
  /// then aligns it once. The step count is bounded and the token drops stale
  /// seeks after the chapter or target changes.
  void _seekToHighlightedVerse(int token, int step) {
    if (!mounted || token != _highlightScrollToken) {
      return;
    }
    final targetVerse = widget.highlightedVerse;
    if (targetVerse == null) {
      return;
    }
    final targetContext = _highlightedVerseKey.currentContext;
    if (targetContext != null) {
      Scrollable.ensureVisible(
        targetContext,
        alignment: 0.25,
        duration: Duration.zero,
      );
      return;
    }
    if (step >= _maxHighlightSeekSteps || !_scrollController.hasClients) {
      return;
    }
    final entries = _chapterEntries;
    var targetIndex = -1;
    final verseIndexes = <int, int>{};
    for (var i = 0; i < entries.length; i++) {
      final verse = entries[i].verse;
      if (verse == null) {
        continue;
      }
      verseIndexes[verse.verse] = i;
      if (verse.verse == targetVerse) {
        targetIndex = i;
      }
    }
    if (targetIndex < 0) {
      return;
    }
    final position = _scrollController.position;
    RenderBox? scrollBox;
    int? nearestIndex;
    double? nearestOffset;
    int? firstIndex;
    double? firstOffset;
    int? lastIndex;
    double? lastOffset;
    for (final entry in _verseKeys.entries) {
      final index = verseIndexes[entry.key];
      final context = entry.value.currentContext;
      if (index == null || context == null) {
        continue;
      }
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) {
        continue;
      }
      if (scrollBox == null) {
        final viewport = RenderAbstractViewport.maybeOf(box);
        final viewportBox = viewport is RenderBox
            ? viewport as RenderBox
            : null;
        if (viewportBox != null &&
            viewportBox.attached &&
            viewportBox.hasSize) {
          scrollBox = viewportBox;
        }
      }
      if (scrollBox == null) {
        continue;
      }
      final scrollTop = scrollBox.localToGlobal(Offset.zero).dy;
      final leading =
          position.pixels + box.localToGlobal(Offset.zero).dy - scrollTop;
      if (firstIndex == null || index < firstIndex) {
        firstIndex = index;
        firstOffset = leading;
      }
      if (lastIndex == null || index > lastIndex) {
        lastIndex = index;
        lastOffset = leading;
      }
      if (nearestIndex == null ||
          (index - targetIndex).abs() < (nearestIndex - targetIndex).abs()) {
        nearestIndex = index;
        nearestOffset = leading;
      }
    }
    if (nearestIndex == null || nearestOffset == null) {
      return;
    }
    double averageExtent = 96;
    if (firstIndex != null &&
        lastIndex != null &&
        lastIndex > firstIndex &&
        firstOffset != null &&
        lastOffset != null) {
      final span = (lastOffset - firstOffset) / (lastIndex - firstIndex);
      if (span > 1) {
        averageExtent = span;
      }
    }
    final estimatedLeading =
        nearestOffset + (targetIndex - nearestIndex) * averageExtent;
    final guess = (estimatedLeading - position.viewportDimension * 0.25).clamp(
      0.0,
      position.maxScrollExtent,
    );
    if ((guess - position.pixels).abs() < 0.5) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _seekToHighlightedVerse(token, step + 1);
    });
    position.jumpTo(guess);
  }

  Future<void> _applyWakelock(bool enable) async {
    final handler = widget.onSetWakelock ?? _defaultSetWakelock;
    await handler(enable);
  }

  static Future<void> _defaultSetWakelock(bool enable) async {
    try {
      await WakelockPlus.toggle(enable: enable);
    } catch (_) {
      // Ignore on unsupported desktop/test bindings without plugin channels.
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _applyWakelock(false);
    _highlightActive.dispose();
    _scrollController.dispose();
    _selectionNotifier.dispose();
    super.dispose();
  }

  String get _resolvedAbbr =>
      bookAbbreviationFor(widget.book, overrideAbbr: widget.bookAbbr);

  static Future<void> _defaultCopyToClipboard(String text) {
    return Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> _copyVerses(List<Verse> targetVerses) async {
    if (targetVerses.isEmpty) {
      return;
    }

    final formatted = formatVerseForCopy(
      bookAbbr: _resolvedAbbr,
      chapter: widget.chapter,
      verses: targetVerses,
    );

    final writer = widget.copyToClipboard ?? _defaultCopyToClipboard;
    await writer(formatted);

    _selectionNotifier.clear();
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Скопировано')));
  }

  Future<void> _openFootnote(Footnote footnote) async {
    if (!mounted) {
      return;
    }
    final reference =
        '${widget.book.name} ${footnote.chapter}:${footnote.verse}';
    final heading = footnote.label.isEmpty
        ? reference
        : '$reference · ${footnote.label}';
    await showAppBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          key: Key('footnote_sheet_${footnote.noteNumber}'),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                0,
                AppSpacing.xl,
                AppSpacing.xxl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Сноска',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    heading,
                    style: AppTypography.reference(theme.textTheme.labelMedium)
                        .copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    footnote.text,
                    key: Key('footnote_text_${footnote.noteNumber}'),
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _openChapterFootnotes() async {
    if (!mounted || widget.footnotes.isEmpty) {
      return;
    }
    final sorted = List<Footnote>.of(widget.footnotes)
      ..sort((a, b) {
        final verseCompare = a.verse.compareTo(b.verse);
        if (verseCompare != 0) {
          return verseCompare;
        }
        final offsetCompare = (a.offset ?? -1).compareTo(b.offset ?? -1);
        if (offsetCompare != 0) {
          return offsetCompare;
        }
        return a.noteNumber.compareTo(b.noteNumber);
      });
    await showAppBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        return SafeArea(
          key: const Key('chapter_footnotes_sheet'),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.75,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    0,
                    AppSpacing.xl,
                    AppSpacing.sm,
                  ),
                  child: Text(
                    'Сноски главы',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xl,
                      0,
                      AppSpacing.xl,
                      AppSpacing.xxl,
                    ),
                    itemCount: sorted.length,
                    separatorBuilder: (context, index) =>
                        const Divider(height: 20),
                    itemBuilder: (context, index) {
                      final footnote = sorted[index];
                      final reference =
                          '${widget.book.name} ${footnote.chapter}:${footnote.verse}';
                      final heading = footnote.label.isEmpty
                          ? reference
                          : '$reference · ${footnote.label}';
                      return InkWell(
                        key: Key('chapter_footnote_${footnote.noteNumber}'),
                        borderRadius: AppRadii.smallAll,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          unawaited(_openFootnote(footnote));
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.sm,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                heading,
                                style:
                                    AppTypography.reference(
                                      theme.textTheme.labelMedium,
                                    ).copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                footnote.text,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleVerseLongPress(Verse verse) async {
    AppHaptics.longPress();
    if (!_selectionNotifier.isSelected(verse.verse)) {
      _selectionNotifier.toggle(verse.verse);
    }
    final selectedVerses = _selectionNotifier.selectedVersesFrom(widget.verses);
    final targetVerses = selectedVerses.isEmpty
        ? <Verse>[verse]
        : selectedVerses;
    final singleVerse = targetVerses.length == 1;
    final primaryVerse = singleVerse ? targetVerses.first : verse;

    final referenceTitle = formatVerseReference(
      bookAbbr: _resolvedAbbr,
      chapter: widget.chapter,
      verses: targetVerses,
    );

    final existingNote = BookmarksController.normalizeNote(
      widget.noteForVerse?.call(primaryVerse),
    );
    final parallelCount = singleVerse
        ? (widget.parallelCountForVerse?.call(primaryVerse) ?? 0)
        : 0;
    final action = await showVerseActionMenu(
      context,
      referenceTitle: referenceTitle,
      showFavouriteAction: singleVerse && widget.onToggleFavouriteVerse != null,
      isFavourite: singleVerse
          ? (widget.isFavouriteVerse?.call(primaryVerse) ?? false)
          : false,
      showBookmarkAction: widget.onToggleBookmark != null,
      isBookmarked: widget.isBookmarked?.call(verse) ?? false,
      showNoteAction: singleVerse && widget.onEditNote != null,
      hasNote: existingNote != null,
      showHighlightAction: singleVerse && widget.onHighlightVerse != null,
      showRecordAction: widget.onAddVersesToRecord != null,
      showParallelAction: singleVerse && widget.onOpenParallelPassages != null,
      showCrossReferencesAction:
          singleVerse && widget.onOpenCrossReferences != null,
      crossReferenceCount: singleVerse && widget.onOpenCrossReferences != null
          ? parallelCount
          : 0,
      showPinShortcutAction: singleVerse && widget.onPinChapterShortcut != null,
    );

    if (!mounted) {
      return;
    }
    if (action == null) {
      // The long press itself selects the verse; keep the selection so the
      // user can extend it with more long presses, taps or two-finger taps.
      return;
    }

    switch (action) {
      case VerseMenuAction.copy:
        await _copyVerses(targetVerses);
      case VerseMenuAction.toggleBookmark:
        await widget.onToggleBookmark?.call(verse);
      case VerseMenuAction.editNote:
        await widget.onEditNote?.call(primaryVerse);
      case VerseMenuAction.highlightText:
        await widget.onHighlightVerse?.call(primaryVerse);
      case VerseMenuAction.parallelPassages:
        await widget.onOpenParallelPassages?.call(primaryVerse);
      case VerseMenuAction.crossReferences:
        await widget.onOpenCrossReferences?.call(primaryVerse);
      case VerseMenuAction.addToRecord:
        await widget.onAddVersesToRecord?.call(targetVerses);
      case VerseMenuAction.pinChapterShortcut:
        widget.onPinChapterShortcut?.call();
      case VerseMenuAction.toggleFavourite:
        await widget.onToggleFavouriteVerse?.call(primaryVerse);
    }
    _selectionNotifier.clear();
  }

  void _resetGestureTracking() {
    _activePointers.clear();
    _pointerStartVerses.clear();
    _twoFingerPointers.clear();
    _twoFingerSelectionActive = false;
    _twoFingerCancelled = false;
    _suppressTileGestures = false;
    _twoFingerAnchorVerse = null;
    _twoFingerHoveredVerse = null;
    _twoFingerBaseSelection = const <int>{};
  }

  void _handlePointerDown(PointerDownEvent event) {
    _activePointers[event.pointer] = event.position;
    _pointerStartVerses[event.pointer] = _verseAtPosition(
      event.position,
      requireDirectHit: true,
    );
    if (_activePointers.length == 2 && !_twoFingerSelectionActive) {
      int? anchor;
      for (final startVerse in _pointerStartVerses.values) {
        if (startVerse != null) {
          anchor = startVerse;
          break;
        }
      }
      if (anchor != null) {
        _beginTwoFingerSelection(anchor);
      }
    }
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (!_activePointers.containsKey(event.pointer)) {
      return;
    }
    _activePointers[event.pointer] = event.position;
    if (!_twoFingerSelectionActive) {
      // Keep the start verse current before a second finger lands.
      _pointerStartVerses[event.pointer] = _verseAtPosition(
        event.position,
        requireDirectHit: true,
      );
      return;
    }
    if (!_twoFingerPointers.contains(event.pointer)) {
      return;
    }
    _updateTwoFingerTarget();
  }

  void _handlePointerUp(PointerUpEvent event) {
    final tracked = _activePointers.remove(event.pointer) != null;
    _pointerStartVerses.remove(event.pointer);
    if (!tracked) {
      return;
    }
    if (!_twoFingerSelectionActive) {
      if (_activePointers.isEmpty) {
        _pointerStartVerses.clear();
      }
      return;
    }
    if (!_twoFingerPointers.remove(event.pointer)) {
      return;
    }
    if (_twoFingerPointers.isNotEmpty) {
      return;
    }
    _finishTwoFingerSelection(copy: !_twoFingerCancelled);
  }

  void _handlePointerCancel(PointerCancelEvent event) {
    _activePointers.remove(event.pointer);
    _pointerStartVerses.remove(event.pointer);
    if (!_twoFingerSelectionActive) {
      return;
    }
    if (_twoFingerPointers.remove(event.pointer)) {
      _twoFingerCancelled = true;
      if (_twoFingerPointers.isEmpty) {
        _finishTwoFingerSelection(copy: false);
      }
    }
  }

  void _beginTwoFingerSelection(int anchorVerse) {
    final baseSelection = Set<int>.of(_selectionNotifier.value);
    _twoFingerSelectionActive = true;
    _twoFingerCancelled = false;
    _suppressTileGestures = true;
    _twoFingerPointers
      ..clear()
      ..addAll(_activePointers.keys.take(2));
    _twoFingerAnchorVerse = anchorVerse;
    _twoFingerHoveredVerse = anchorVerse;
    _twoFingerBaseSelection = baseSelection;
    AppHaptics.selection();
    _selectionNotifier.replaceWith(<int>{...baseSelection, anchorVerse});
    if (mounted) {
      setState(() {});
    }
  }

  void _updateTwoFingerTarget() {
    final positions = <Offset>[
      for (final pointer in _twoFingerPointers)
        if (_activePointers[pointer] != null) _activePointers[pointer]!,
    ];
    if (positions.isEmpty) {
      return;
    }
    var sumX = 0.0;
    var sumY = 0.0;
    for (final position in positions) {
      sumX += position.dx;
      sumY += position.dy;
    }
    final centroid = Offset(sumX / positions.length, sumY / positions.length);
    final targetVerse = _verseAtPosition(centroid);
    final anchorVerse = _twoFingerAnchorVerse;
    if (targetVerse == null ||
        anchorVerse == null ||
        targetVerse == _twoFingerHoveredVerse) {
      return;
    }
    _twoFingerHoveredVerse = targetVerse;
    final lower = anchorVerse <= targetVerse ? anchorVerse : targetVerse;
    final upper = anchorVerse <= targetVerse ? targetVerse : anchorVerse;
    final nextSelection = <int>{..._twoFingerBaseSelection};
    for (final verse in widget.verses) {
      if (verse.verse >= lower && verse.verse <= upper) {
        nextSelection.add(verse.verse);
      }
    }
    AppHaptics.selection();
    _selectionNotifier.replaceWith(nextSelection);
  }

  void _finishTwoFingerSelection({required bool copy}) {
    final wasActive = _twoFingerSelectionActive;
    _twoFingerSelectionActive = false;
    _twoFingerCancelled = false;
    _twoFingerPointers.clear();
    _twoFingerAnchorVerse = null;
    _twoFingerHoveredVerse = null;
    _twoFingerBaseSelection = const <int>{};
    _pointerStartVerses.clear();
    if (!mounted) {
      _suppressTileGestures = false;
      return;
    }
    // Re-enable scrolling as soon as the fingers have left the screen.
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _suppressTileGestures = false;
    });
    if (!wasActive || !copy) {
      return;
    }
    final selectedVerses = _selectionNotifier.selectedVersesFrom(widget.verses);
    if (selectedVerses.isNotEmpty) {
      unawaited(_copyVerses(selectedVerses));
    }
  }

  int? _verseAtPosition(Offset position, {bool requireDirectHit = false}) {
    int? nearestVerse;
    double nearestDistance = double.infinity;
    for (final verse in widget.verses) {
      final renderObject = _verseKeys[verse.verse]?.currentContext
          ?.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.hasSize) {
        continue;
      }
      final rect = renderObject.localToGlobal(Offset.zero) & renderObject.size;
      if (rect.contains(position)) {
        return verse.verse;
      }
      if (requireDirectHit) {
        continue;
      }
      final dx = position.dx < rect.left
          ? rect.left - position.dx
          : (position.dx > rect.right ? position.dx - rect.right : 0.0);
      final dy = position.dy < rect.top
          ? rect.top - position.dy
          : (position.dy > rect.bottom ? position.dy - rect.bottom : 0.0);
      final distance = dx * dx + dy * dy;
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearestVerse = verse.verse;
      }
    }
    return requireDirectHit ? null : nearestVerse;
  }

  Widget _buildChapterPreview({
    required int chapter,
    required TextStyle verseTextStyle,
    required double bottomInset,
  }) {
    return _ChapterPreviewPage(
      bookName: widget.book.name,
      chapter: chapter,
      peekVerses: widget.peekChapterVerses,
      settings: widget.settings,
      verseTextStyle: verseTextStyle,
      bottomInset: bottomInset,
    );
  }

  KeyEventResult _handleHardwareKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return KeyEventResult.ignored;
    }
    final hardware = HardwareKeyboard.instance;
    if (hardware.isControlPressed ||
        hardware.isAltPressed ||
        hardware.isMetaPressed) {
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.arrowLeft &&
        widget.onPreviousChapter != null) {
      widget.onPreviousChapter!();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight &&
        widget.onNextChapter != null) {
      widget.onNextChapter!();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        _selectionNotifier.value.isNotEmpty) {
      _selectionNotifier.clear();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = AppTheme.resolveReaderTheme(
      widget.settings.readerTheme,
      Theme.of(context),
    );
    final colorScheme = theme.colorScheme;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final columnWidth = AppTypography.readingWidth(
      fontSize: widget.settings.fontSize,
      preferredWidth: widget.settings.readingWidth,
      textScaler: MediaQuery.textScalerOf(context),
    );
    final verseTextStyle = AppTypography.verse(
      family: widget.settings.fontFamily,
      fontSize: widget.settings.fontSize,
      lineHeight: widget.settings.lineHeight,
      color: colorScheme.onSurface,
    );
    final entries = _chapterEntries;
    final maxVerseDigits = _maxVerseDigits(widget.verses);

    return Theme(
      data: theme,
      child: ValueListenableBuilder<Set<int>>(
        valueListenable: _selectionNotifier,
        builder: (context, selectedVerses, _) {
          final inSelectionMode = selectedVerses.isNotEmpty;

          return Focus(
            autofocus: true,
            onKeyEvent: _handleHardwareKeyEvent,
            child: AppFocusTraversalGroup(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: _handlePointerDown,
                onPointerMove: _handlePointerMove,
                onPointerUp: _handlePointerUp,
                onPointerCancel: _handlePointerCancel,
                child: Scaffold(
                  appBar: AppBar(
                    leading: inSelectionMode
                        ? IconButton(
                            key: const Key('clear_selection_button'),
                            tooltip: 'Снять выделение',
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            icon: const Icon(Icons.close_rounded),
                            onPressed: _selectionNotifier.clear,
                          )
                        : null,
                    title: inSelectionMode || widget.verses.isEmpty
                        ? Text(
                            inSelectionMode
                                ? 'Выбрано: ${selectedVerses.length}'
                                : '${widget.book.name} ${widget.chapter}',
                            overflow: TextOverflow.ellipsis,
                            style:
                                theme.textTheme.titleLarge?.withTabularFigures,
                          )
                        : ReaderCollapsingTitle(
                            controller: _scrollController,
                            text: '${widget.book.name} ${widget.chapter}',
                          ),
                    bottom: widget.verses.isEmpty
                        ? null
                        : ReaderProgressBar(controller: _scrollController),
                    actions: inSelectionMode
                        ? <Widget>[
                            IconButton(
                              key: const Key('selection_copy_button'),
                              tooltip: 'Копировать',
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: const Icon(Icons.copy_rounded),
                              onPressed: () {
                                final selected = _selectionNotifier
                                    .selectedVersesFrom(widget.verses);
                                _copyVerses(selected);
                              },
                            ),
                          ]
                        : <Widget>[
                            if (widget.footnotes.isNotEmpty)
                              IconButton(
                                key: const Key('reader_footnotes_button'),
                                tooltip: 'Сноски главы',
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                icon: const Icon(Icons.notes_rounded),
                                onPressed: _openChapterFootnotes,
                              ),
                            if (widget.activeTranslation != null &&
                                widget.onToggleTranslation != null)
                              Tooltip(
                                message: 'Переключить перевод',
                                child: ExpressivePress(
                                  pressedScale: ExpressivePress.cardScale,
                                  child: TextButton(
                                    key: const Key('reader_translation_toggle'),
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: AppSpacing.md,
                                      ),
                                    ),
                                    onPressed: widget.onToggleTranslation,
                                    child: Text(
                                      widget.activeTranslation!.shortLabel,
                                      semanticsLabel:
                                          'Переключить перевод: '
                                          '${widget.activeTranslation!.shortName}',
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                            if (widget.onOpenSettings != null)
                              IconButton(
                                key: const Key('reader_settings_button'),
                                tooltip: 'Настройки чтения',
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                icon: const Icon(Icons.tune_rounded),
                                onPressed: widget.onOpenSettings,
                              ),
                          ],
                  ),
                  body: WarmFilterOverlay(
                    enabled: widget.settings.warmFilter,
                    child: SafeArea(
                      bottom: widget.verses.isEmpty,
                      child: ChapterPager(
                        key: ValueKey<String>(
                          'reader_pager_${widget.book.id}_${widget.chapter}',
                        ),
                        scrollEnabled: !_twoFingerSelectionActive,
                        onPreviousChapter: widget.onPreviousChapter,
                        onNextChapter: widget.onNextChapter,
                        previousPage: widget.onPreviousChapter == null
                            ? null
                            : _buildChapterPreview(
                                chapter: widget.chapter - 1,
                                verseTextStyle: verseTextStyle,
                                bottomInset: bottomInset,
                              ),
                        nextPage: widget.onNextChapter == null
                            ? null
                            : _buildChapterPreview(
                                chapter: widget.chapter + 1,
                                verseTextStyle: verseTextStyle,
                                bottomInset: bottomInset,
                              ),
                        currentPage: widget.verses.isEmpty
                            ? EmptyStateView(
                                icon: Icons.menu_book_rounded,
                                title: 'Стихи не найдены',
                                message: 'В выбранном переводе эта глава пока отсутствует.',
                                actionLabel: widget.onToggleTranslation != null
                                    ? 'Переключить перевод'
                                    : 'Назад',
                                actionKey: Key(
                                  widget.onToggleTranslation != null
                                      ? 'empty_chapter_switch_translation_button'
                                      : 'empty_chapter_back_button',
                                ),
                                onAction:
                                    widget.onToggleTranslation ??
                                    () => Navigator.of(context).maybePop(),
                              )
                            : ValueListenableBuilder<bool>(
                                valueListenable: _highlightActive,
                                builder: (context, highlightActive, _) {
                                  return KeyedSubtree(
                                    key: const Key('reader_scroll_view'),
                                    child: CustomScrollView(
                                      controller: _scrollController,
                                      physics: _twoFingerSelectionActive
                                          ? const NeverScrollableScrollPhysics()
                                          : null,
                                      slivers: <Widget>[
                                        SliverPadding(
                                          padding: AppSpacing.reader(
                                            bottomInset,
                                          ),
                                          sliver: SliverList(
                                            delegate:
                                                SliverChildBuilderDelegate((
                                                  context,
                                                  index,
                                                ) {
                                                  final entry = entries[index];
                                                  final Widget child;
                                                  switch (entry.kind) {
                                                    case _ChapterEntryKind
                                                        .header:
                                                      child = ReaderLargeHeader(
                                                        bookName:
                                                            widget.book.name,
                                                        chapter: widget.chapter,
                                                        fontFamily: widget
                                                            .settings
                                                            .fontFamily,
                                                      );
                                                    case _ChapterEntryKind
                                                        .heading:
                                                      child = _buildHeadingItem(
                                                        entry.heading!,
                                                        colorScheme,
                                                      );
                                                    case _ChapterEntryKind
                                                        .verse:
                                                      child = _buildVerseItem(
                                                        verse: entry.verse!,
                                                        maxVerseDigits:
                                                            maxVerseDigits,
                                                        selectedVerses:
                                                            selectedVerses,
                                                        highlightActive:
                                                            highlightActive,
                                                        verseTextStyle:
                                                            verseTextStyle,
                                                        theme: theme,
                                                        colorScheme:
                                                            colorScheme,
                                                      );
                                                  }
                                                  return entry.kind ==
                                                          _ChapterEntryKind
                                                              .header
                                                      ? _readerHeaderContainer(
                                                          child: child,
                                                          maxWidth: columnWidth,
                                                        )
                                                      : _readerColumnItem(
                                                          child: child,
                                                          maxWidth: columnWidth,
                                                        );
                                                }, childCount: entries.length),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Builds the tappable superscript `*` marker rendered at a footnote's
  /// inline UTF-16 [Footnote.offset].
  InlineSpan _buildFootnoteMarkerSpan(
    Footnote footnote,
    ColorScheme colorScheme,
  ) {
    final markerSize = (widget.settings.fontSize * 0.7).clamp(11.0, 18.0);
    return WidgetSpan(
      alignment: PlaceholderAlignment.top,
      child: Semantics(
        button: true,
        label: 'Сноска ${footnote.noteNumber}',
        child: GestureDetector(
          key: Key('footnote_marker_${footnote.noteNumber}'),
          behavior: HitTestBehavior.opaque,
          onTap: () => unawaited(_openFootnote(footnote)),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
              vertical: AppSpacing.xs,
            ),
            child: Transform.translate(
              offset: const Offset(0, -3),
              child: Text(
                '*',
                style: TextStyle(
                  fontSize: markerSize,
                  fontWeight: FontWeight.w700,
                  color: colorScheme.onSurfaceVariant,
                  height: 1.0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Splits a marker [segment] at search [matches] and footnote marker
  /// offsets so matched words get an emphasized style and footnote `*`
  /// widgets are inserted at the exact verse text position.
  List<InlineSpan> _buildSegmentSpans(
    VerseTextSegment segment,
    List<HighlightRange> matches,
    List<Footnote> verseFootnotes,
    int verseTextLength,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final baseStyle = segment.color == null
        ? null
        : TextStyle(
            backgroundColor: resolveHighlightDisplayColor(
              segment.color!,
              theme.brightness,
            ),
          );
    final matchStyle = (baseStyle ?? const TextStyle()).copyWith(
      fontWeight: FontWeight.w700,
      color: colorScheme.onPrimaryContainer,
      backgroundColor: segment.color == null
          ? colorScheme.primaryContainer
          : baseStyle!.backgroundColor,
      decoration: TextDecoration.underline,
      decorationColor: colorScheme.primary,
    );

    final markersByOffset = <int, List<Footnote>>{};
    for (final footnote in verseFootnotes) {
      final offset = footnote.offset;
      if (offset == null) {
        continue;
      }
      final ownsMarker =
          offset >= segment.start &&
          (offset < segment.end ||
              (offset == segment.end && segment.end == verseTextLength));
      if (!ownsMarker) {
        continue;
      }
      (markersByOffset[offset] ??= <Footnote>[]).add(footnote);
    }

    final cuts = <int>{segment.start, segment.end};
    final clippedMatches = <HighlightRange>[];
    for (final m in matches) {
      final start = m.start < segment.start ? segment.start : m.start;
      final end = m.end > segment.end ? segment.end : m.end;
      if (end <= start) {
        continue;
      }
      clippedMatches.add(HighlightRange(start, end));
      cuts.add(start);
      cuts.add(end);
    }
    cuts.addAll(markersByOffset.keys);

    final sortedCuts = cuts.toList()..sort();
    final spans = <InlineSpan>[];
    for (var i = 0; i < sortedCuts.length; i++) {
      final cut = sortedCuts[i];
      final markers = markersByOffset[cut];
      if (markers != null) {
        for (final marker in markers) {
          spans.add(_buildFootnoteMarkerSpan(marker, colorScheme));
        }
      }
      if (i == sortedCuts.length - 1 || cut < segment.start) {
        continue;
      }
      final next = sortedCuts[i + 1];
      if (next <= cut) {
        continue;
      }
      var inMatch = false;
      for (final m in clippedMatches) {
        if (m.start <= cut && cut < m.end) {
          inMatch = true;
          break;
        }
      }
      spans.add(
        TextSpan(
          text: segment.text.substring(
            cut - segment.start,
            next - segment.start,
          ),
          style: inMatch ? matchStyle : baseStyle,
        ),
      );
    }
    return spans;
  }

  Widget _buildHeadingItem(Heading heading, ColorScheme colorScheme) {
    final baseSize = widget.settings.fontSize;
    final double fontSize;
    final TextStyle style;
    final EdgeInsets padding;
    switch (heading.kind) {
      case HeadingKind.superscription:
        fontSize = (baseSize * 0.95).clamp(14.0, 26.0);
        style = AppTypography.scripture(
          family: widget.settings.fontFamily,
          fontSize: fontSize,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.w600,
          height: 1.35,
          color: colorScheme.onSurfaceVariant,
        );
        padding = const EdgeInsets.fromLTRB(
          AppSpacing.md,
          0,
          AppSpacing.md,
          AppSpacing.sm,
        );
      case HeadingKind.section:
        fontSize = (baseSize * 0.85).clamp(12.0, 22.0);
        style = AppTypography.scripture(
          family: widget.settings.fontFamily,
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          height: 1.3,
          color: colorScheme.onSurface,
        );
        padding = const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.xs,
        );
      case HeadingKind.note:
        fontSize = (baseSize * 0.8).clamp(12.0, 20.0);
        style = AppTypography.scripture(
          family: widget.settings.fontFamily,
          fontSize: fontSize,
          fontStyle: FontStyle.italic,
          height: 1.35,
          color: colorScheme.onSurfaceVariant,
        );
        padding = const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.xs,
        );
    }
    return Padding(
      key: Key(
        'chapter_heading_${heading.kind.name}_${heading.afterVerse}_${heading.order}',
      ),
      padding: padding,
      child: Semantics(
        header: heading.kind != HeadingKind.note,
        child: Text(heading.text, style: style),
      ),
    );
  }

  Widget _buildVerseItem({
    required Verse verse,
    required int maxVerseDigits,
    required Set<int> selectedVerses,
    required bool highlightActive,
    required TextStyle verseTextStyle,
    required ThemeData theme,
    required ColorScheme colorScheme,
  }) {
    final isSelected = selectedVerses.contains(verse.verse);
    final isTarget = verse.verse == widget.highlightedVerse;
    final verseBookmarked = widget.isBookmarked?.call(verse) ?? false;
    final verseNote = BookmarksController.normalizeNote(
      widget.noteForVerse?.call(verse),
    );
    final verseHighlights =
        widget.highlightsForVerse?.call(verse) ?? const <VerseHighlight>[];
    final textSegments = buildVerseHighlightSegments(
      verse.text,
      verseHighlights,
    );
    final searchMatches =
        widget.searchQuery?.findMatches(verse.text) ?? const <HighlightRange>[];
    final verseFootnotes = <Footnote>[
      for (final footnote in widget.footnotes)
        if (footnote.verse == verse.verse && footnote.offset != null) footnote,
    ];

    final Color backgroundColor;
    if (isSelected) {
      backgroundColor = colorScheme.primaryContainer;
    } else if (isTarget && highlightActive) {
      backgroundColor = colorScheme.secondaryContainer;
    } else {
      backgroundColor = AppPalette.transparent;
    }

    final superscriptSize = (widget.settings.fontSize * 0.65).clamp(10.0, 16.0);
    final numberGutter = _verseNumberGutter(
      context,
      maxDigits: maxVerseDigits,
      superscriptSize: superscriptSize,
    );
    final verseKey = _verseKeys.putIfAbsent(verse.verse, () => GlobalKey());

    return Padding(
      key: isTarget ? _highlightedVerseKey : null,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: AnimatedContainer(
        key: verseKey,
        duration: AppMotion.defaultEffectsDuration,
        curve: AppMotion.defaultEffectsCurve,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: AppRadii.smallAll,
        ),
        child: Material(
          color: AppPalette.transparent,
          borderRadius: AppRadii.smallAll,
          child: InkWell(
            key: Key('verse_tile_${verse.verse}'),
            borderRadius: AppRadii.smallAll,
            // The long press has its own AppHaptics.longPress(); Material's
            // Feedback.forLongPress vibration would duplicate it.
            enableFeedback: false,
            onTap: () {
              if (_suppressTileGestures) {
                return;
              }
              AppHaptics.selection();
              _selectionNotifier.toggle(verse.verse);
            },
            onLongPress: () {
              if (_suppressTileGestures) {
                return;
              }
              _handleVerseLongPress(verse);
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              SizedBox(
                                width: numberGutter,
                                child: Transform.translate(
                                  offset: const Offset(0, -3),
                                  child: Text(
                                    '${verse.verse}',
                                    key: Key('verse_number_${verse.verse}'),
                                    semanticsLabel: 'Стих ${verse.verse}',
                                    style: TextStyle(
                                      fontSize: superscriptSize,
                                      fontWeight: FontWeight.w700,
                                      color: colorScheme.primary,
                                      height: 1.0,
                                    ).withTabularFigures,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    style: verseTextStyle,
                                    children: <InlineSpan>[
                                      for (final segment in textSegments)
                                        ..._buildSegmentSpans(
                                          segment,
                                          searchMatches,
                                          verseFootnotes,
                                          verse.text.length,
                                          theme,
                                          colorScheme,
                                        ),
                                    ],
                                  ),
                                  key: Key('verse_text_${verse.verse}'),
                                ),
                              ),
                            ],
                          ),
                          if (verseNote != null)
                            Padding(
                              padding: EdgeInsets.only(
                                left: numberGutter,
                                top: AppSpacing.sm,
                              ),
                              child: InkWell(
                                key: Key('verse_note_preview_${verse.verse}'),
                                borderRadius: AppRadii.smallAll,
                                onTap: widget.onEditNote == null
                                    ? null
                                    : () => widget.onEditNote!(verse),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.xs,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          top: AppSpacing.xs,
                                        ),
                                        child: Icon(
                                          Icons.sticky_note_2_rounded,
                                          size: 14,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          verseNote,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (verseBookmarked)
                      Padding(
                        padding: const EdgeInsets.only(
                          left: AppSpacing.sm,
                          top: AppSpacing.xs,
                        ),
                        child: Icon(
                          Icons.bookmark_rounded,
                          key: Key('verse_bookmarked_icon_${verse.verse}'),
                          size: 16,
                          color: colorScheme.onSurfaceVariant,
                          semanticLabel: 'Закладка',
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Static preview of a neighbouring chapter shown while the chapter pager
/// follows the finger. It mirrors the reading geometry (header + verse
/// tiles) but stays non-interactive and never reuses the current chapter's
/// widget keys. When the neighbour is not cached yet, only the heading shows.
class _ChapterPreviewPage extends StatelessWidget {
  const _ChapterPreviewPage({
    required this.bookName,
    required this.chapter,
    required this.peekVerses,
    required this.settings,
    required this.verseTextStyle,
    required this.bottomInset,
  });

  final String bookName;
  final int chapter;
  final List<Verse>? Function(int chapter)? peekVerses;
  final AppSettings settings;
  final TextStyle verseTextStyle;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final verses = peekVerses?.call(chapter);
    final superscriptSize = (settings.fontSize * 0.65).clamp(10.0, 16.0);
    final numberGutter = _verseNumberGutter(
      context,
      maxDigits: _maxVerseDigits(verses ?? const <Verse>[]),
      superscriptSize: superscriptSize,
    );
    final readingWidth = AppTypography.readingWidth(
      fontSize: settings.fontSize,
      preferredWidth: settings.readingWidth,
      textScaler: MediaQuery.textScalerOf(context),
    );
    final header = ReaderLargeHeader(
      bookName: bookName,
      chapter: chapter,
      fontFamily: settings.fontFamily,
      headerKey: Key('reader_preview_header_$chapter'),
    );
    final verseCount = verses?.length ?? 0;
    return CustomScrollView(
      key: Key('chapter_preview_$chapter'),
      physics: const NeverScrollableScrollPhysics(),
      slivers: <Widget>[
        SliverPadding(
          padding: AppSpacing.reader(bottomInset),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate((context, index) {
              if (index == 0) {
                return _readerHeaderContainer(
                  child: header,
                  maxWidth: readingWidth,
                );
              }
              final verse = verses![index - 1];
              return _readerColumnItem(
                maxWidth: readingWidth,
                child: Padding(
                  key: Key('chapter_preview_verse_${chapter}_${verse.verse}'),
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SizedBox(
                            width: numberGutter,
                            child: Transform.translate(
                              offset: const Offset(0, -3),
                              child: Text(
                                '${verse.verse}',
                                style: TextStyle(
                                  fontSize: superscriptSize,
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.primary,
                                  height: 1.0,
                                ).withTabularFigures,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                style: verseTextStyle,
                                children: <InlineSpan>[
                                  TextSpan(text: verse.text),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }, childCount: 1 + verseCount),
          ),
        ),
      ],
    );
  }
}

class _ReaderChapterState {
  const _ReaderChapterState({
    required this.chapter,
    required this.verses,
    required this.isLoading,
    this.footnotes = const <Footnote>[],
    this.headings = const <Heading>[],
    this.highlightedVerse,
  });

  final int chapter;
  final List<Verse> verses;
  final List<Footnote> footnotes;
  final List<Heading> headings;
  final bool isLoading;
  final int? highlightedVerse;
}

/// Repository-backed reader page loading chapter verses, bookmarks, settings,
/// and recording recent passages via [ValueNotifier]s.
class BibleReaderPage extends StatefulWidget {
  /// Creates a [BibleReaderPage].
  const BibleReaderPage({
    required this.repository,
    required this.book,
    required this.initialChapter,
    this.highlightedVerse,
    this.searchQuery,
    this.bookmarksNotifier,
    this.settingsNotifier,
    this.recentPassagesNotifier,
    this.launcherBridge,
    this.copyToClipboard,
    this.onSwitchTranslation,
    this.hasNwtImported = true,
    this.importedTranslations,
    super.key,
  });

  /// SQLite repository providing verses, bookmarks, settings, and history.
  final BibleRepository repository;

  /// Book to read.
  final Book book;

  /// Initial chapter number (1-based).
  final int initialChapter;

  /// Optional verse number to highlight in [initialChapter].
  final int? highlightedVerse;

  /// Search query whose matched words are emphasized in verse text.
  final CompiledSearchQuery? searchQuery;

  /// Optional shared bookmarks notifier.
  final BookmarksNotifier? bookmarksNotifier;

  /// Optional shared app settings notifier.
  final AppSettingsNotifier? settingsNotifier;

  /// Optional shared recent-passages notifier.
  final RecentPassagesNotifier? recentPassagesNotifier;

  /// Optional Android launcher bridge for home screen shortcuts.
  final AndroidLauncherBridge? launcherBridge;

  /// Optional clipboard writer forwarded to [ReaderScreen].
  final Future<void> Function(String text)? copyToClipboard;

  /// Optional translation-switch callback invoked by toggle or settings sheet.
  final Future<bool> Function(BibleTranslation target)? onSwitchTranslation;

  /// Whether NWT EPUB is already imported into SQLite.
  final bool hasNwtImported;

  /// Optional set of translations currently imported in SQLite.
  final Set<BibleTranslation>? importedTranslations;

  @override
  State<BibleReaderPage> createState() => _BibleReaderPageState();
}

class _BibleReaderPageState extends State<BibleReaderPage> {
  late final ValueNotifier<_ReaderChapterState> _chapterState;
  late final BookmarksNotifier _bookmarksNotifier;
  late final VerseHighlightsNotifier _highlightsNotifier;
  late final AppSettingsNotifier _settingsNotifier;
  late final bool _ownsBookmarksNotifier;
  late final bool _ownsSettingsNotifier;
  late BibleTranslation _loadedTranslation;
  bool _isSwitchingTranslation = false;

  @override
  void initState() {
    super.initState();
    _chapterState = ValueNotifier<_ReaderChapterState>(
      _ReaderChapterState(
        chapter: widget.initialChapter,
        verses: const <Verse>[],
        isLoading: true,
        highlightedVerse: widget.highlightedVerse,
      ),
    );
    if (widget.bookmarksNotifier != null) {
      _bookmarksNotifier = widget.bookmarksNotifier!;
      _ownsBookmarksNotifier = false;
    } else {
      _bookmarksNotifier = BookmarksNotifier(widget.repository);
      _ownsBookmarksNotifier = true;
    }
    if (widget.settingsNotifier != null) {
      _settingsNotifier = widget.settingsNotifier!;
      _ownsSettingsNotifier = false;
    } else {
      _settingsNotifier = AppSettingsNotifier(widget.repository);
      _ownsSettingsNotifier = true;
    }
    _loadedTranslation = _settingsNotifier.value.translation;
    _highlightsNotifier = VerseHighlightsNotifier(
      widget.repository,
      translation: _loadedTranslation,
    );
    _settingsNotifier.addListener(_handleSettingsChanged);
    _loadInitial();
  }

  void _handleSettingsChanged() {
    final nextTranslation = _settingsNotifier.value.translation;
    if (nextTranslation != _loadedTranslation && !_isSwitchingTranslation) {
      _applyTranslationChange(nextTranslation, announceMapping: true);
    }
  }

  Future<void> _loadInitial() async {
    final bookmarksLoad = _bookmarksNotifier.load();
    final settingsLoad = _ownsSettingsNotifier
        ? _settingsNotifier.load()
        : Future<void>.value();
    await Future.wait<void>(<Future<void>>[bookmarksLoad, settingsLoad]);
    _loadedTranslation = _settingsNotifier.value.translation;
    _highlightsNotifier.setTranslation(_loadedTranslation);
    await _loadChapter(
      widget.initialChapter,
      highlightedVerse: widget.highlightedVerse,
      recordHistory: false,
      translation: _loadedTranslation,
    );
  }

  Future<void> _loadChapter(
    int chapter, {
    int? highlightedVerse,
    bool recordHistory = true,
    BibleTranslation? translation,
  }) async {
    final activeTranslation = translation ?? _loadedTranslation;
    _loadedTranslation = activeTranslation;
    _highlightsNotifier.setTranslation(activeTranslation);

    final cachedVerses = widget.repository.peekChapter(
      widget.book.id,
      chapter,
      translation: activeTranslation,
    );
    _chapterState.value = _ReaderChapterState(
      chapter: chapter,
      verses: cachedVerses ?? _chapterState.value.verses,
      isLoading: cachedVerses == null,
      highlightedVerse: highlightedVerse,
    );
    final results = await Future.wait<Object>(<Future<Object>>[
      widget.repository.getChapter(
        widget.book.id,
        chapter,
        translation: activeTranslation,
      ),
      _highlightsNotifier
          .loadChapter(widget.book.id, chapter)
          .then((_) => true),
      widget.repository.getChapterFootnotes(
        widget.book.id,
        chapter,
        translation: activeTranslation,
      ),
      widget.repository.getChapterHeadings(
        widget.book.id,
        chapter,
        translation: activeTranslation,
      ),
    ]);
    final verses = results[0] as List<Verse>;
    final footnotes = results[2] as List<Footnote>;
    final headings = results[3] as List<Heading>;
    if (!mounted) {
      return;
    }
    for (final neighbour in <int>[chapter + 1, chapter - 1]) {
      if (neighbour >= 1 && neighbour <= widget.book.chapters) {
        widget.repository.prefetchChapter(
          widget.book.id,
          neighbour,
          translation: activeTranslation,
        );
      }
    }
    _chapterState.value = _ReaderChapterState(
      chapter: chapter,
      verses: verses,
      footnotes: footnotes,
      headings: headings,
      isLoading: false,
      highlightedVerse: highlightedVerse,
    );

    if (recordHistory) {
      final canonicalRef = convertVerseReference(
        VerseRef(
          bookId: widget.book.id,
          chapter: chapter,
          verse: highlightedVerse ?? 1,
        ),
        from: activeTranslation,
        to: BibleTranslation.nwt,
      );
      await widget.recentPassagesNotifier?.record(
        bookId: canonicalRef.bookId,
        chapter: canonicalRef.chapter,
        verse: canonicalRef.verse,
      );
    }
  }

  Future<void> _applyTranslationChange(
    BibleTranslation target, {
    bool announceMapping = true,
  }) async {
    if (_isSwitchingTranslation || target == _loadedTranslation) {
      return;
    }
    _isSwitchingTranslation = true;
    final oldTranslation = _loadedTranslation;
    final oldChapter = _chapterState.value.chapter;
    final oldVerse =
        _chapterState.value.highlightedVerse ??
        (_chapterState.value.verses.isNotEmpty
            ? _chapterState.value.verses.first.verse
            : 1);
    final mapped = convertVerseReference(
      VerseRef(bookId: widget.book.id, chapter: oldChapter, verse: oldVerse),
      from: oldTranslation,
      to: target,
    );
    try {
      await _loadChapter(
        mapped.chapter,
        highlightedVerse: mapped.verse,
        recordHistory: false,
        translation: target,
      );
      if (announceMapping &&
          mounted &&
          (mapped.chapter != oldChapter || mapped.verse != oldVerse)) {
        final localizedNewBook = localizeBookForTranslation(
          widget.book,
          target,
        );
        final localizedOldBook = localizeBookForTranslation(
          widget.book,
          oldTranslation,
        );
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                '${target.shortLabel}: ${localizedNewBook.abbr} ${mapped.chapter}:${mapped.verse} '
                '(в ${oldTranslation.shortLabel}: ${localizedOldBook.abbr} $oldChapter:$oldVerse)',
                style: AppTypography.reference(null),
              ),
            ),
          );
      }
    } finally {
      _isSwitchingTranslation = false;
    }
  }

  Future<bool> _switchTranslationRequested(BibleTranslation target) async {
    final oldTranslation = _loadedTranslation;
    if (target == oldTranslation) {
      return true;
    }
    if (widget.onSwitchTranslation != null) {
      final switched = await widget.onSwitchTranslation!(target);
      if (!switched || !mounted) {
        return false;
      }
    } else {
      await _settingsNotifier.update(
        _settingsNotifier.value.copyWith(translation: target),
      );
    }
    if (!mounted) {
      return false;
    }
    if (_loadedTranslation != target) {
      await _applyTranslationChange(target, announceMapping: true);
    }
    return true;
  }

  Future<void> _handleReaderTranslationTap(
    BibleTranslation activeTranslation,
  ) async {
    final imported = widget.importedTranslations;
    final hasExtraTranslations =
        imported != null &&
        (imported.any(
              (t) => t != BibleTranslation.nwt && t != BibleTranslation.synodal,
            ) ||
            !visibleTranslations().contains(activeTranslation.toggled));
    if (!hasExtraTranslations) {
      await _switchTranslationRequested(activeTranslation.toggled);
      return;
    }

    await showAppBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          key: const Key('reader_translation_picker_sheet'),
          child: ListView(
            shrinkWrap: true,
            children: <Widget>[
              const ListTile(
                title: Text(
                  'Перевод Библии',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              for (final t in visibleTranslations())
                ExpressivePress(
                  pressedScale: ExpressivePress.cardScale,
                  child: ListTile(
                    key: Key('reader_translation_option_${t.id}'),
                    minTileHeight: 48,
                    leading: Icon(
                      t == activeTranslation
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                    ),
                    title: Text(t.displayName),
                    subtitle: t.requiresEpubImport && !imported.contains(t)
                        ? const Text('Требуется импорт EPUB')
                        : null,
                    onTap: () {
                      AppHaptics.selection();
                      Navigator.of(sheetContext).pop();
                      if (t != activeTranslation) {
                        _switchTranslationRequested(t);
                      }
                    },
                  ),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  VerseRef _canonicalCoordinate(int chapter, int verse) {
    return convertVerseReference(
      VerseRef(bookId: widget.book.id, chapter: chapter, verse: verse),
      from: _loadedTranslation,
      to: BibleTranslation.nwt,
    );
  }

  Future<void> _handleToggleBookmark(Verse verse) async {
    final canonical = _canonicalCoordinate(verse.chapter, verse.verse);
    final added = await _bookmarksNotifier.toggle(
      bookId: canonical.bookId,
      chapter: canonical.chapter,
      verse: canonical.verse,
    );
    if (!mounted) {
      return;
    }
    AppHaptics.tap();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(added ? 'Добавлено в закладки' : 'Закладка удалена'),
        ),
      );
  }

  bool _isFavouriteVerse(Verse verse) {
    final favourite = _settingsNotifier.value.favouriteVerse;
    if (favourite == null) {
      return false;
    }
    final canonical = _canonicalCoordinate(verse.chapter, verse.verse);
    return favourite.bookId == canonical.bookId &&
        favourite.chapter == canonical.chapter &&
        favourite.verse == canonical.verse;
  }

  Future<void> _handleToggleFavouriteVerse(Verse verse) async {
    final canonical = _canonicalCoordinate(verse.chapter, verse.verse);
    final target = FavouriteVerse(
      bookId: canonical.bookId,
      chapter: canonical.chapter,
      verse: canonical.verse,
    );
    final wasFavourite = _settingsNotifier.value.favouriteVerse == target;
    await _settingsNotifier.setFavouriteVerse(wasFavourite ? null : target);
    if (!mounted) {
      return;
    }
    AppHaptics.confirm();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            wasFavourite ? 'Стих убран из любимых' : 'Стих добавлен в любимые',
          ),
        ),
      );
  }

  Future<void> _addVersesToRecord(List<Verse> verses) async {
    if (verses.isEmpty) {
      return;
    }
    final localizedBook = localizeBookForTranslation(
      widget.book,
      _loadedTranslation,
    );
    final versesText = formatVerseForCopy(
      bookAbbr: bookAbbreviationFor(localizedBook),
      chapter: _chapterState.value.chapter,
      verses: verses,
    );
    final List<Book> books;
    try {
      books = await widget.repository.getAllBooks();
    } catch (_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Не удалось загрузить список книг')),
        );
      return;
    }
    if (!mounted) {
      return;
    }
    final message = await showAddVersesToRecordSheet(
      context,
      repository: widget.repository,
      books: books,
      versesText: versesText,
    );
    if (!mounted || message == null) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleEditNote(Verse verse) async {
    final localizedBook = localizeBookForTranslation(
      widget.book,
      _loadedTranslation,
    );
    final referenceTitle =
        '${bookAbbreviationFor(localizedBook)} ${verse.chapter}:${verse.verse}';
    final canonical = _canonicalCoordinate(verse.chapter, verse.verse);
    final initialNote = _bookmarksNotifier.noteFor(
      bookId: canonical.bookId,
      chapter: canonical.chapter,
      verse: canonical.verse,
    );
    final result = await showVerseNoteDialog(
      context,
      referenceTitle: referenceTitle,
      initialNote: initialNote,
    );
    if (!mounted || result == null) {
      return;
    }

    await _bookmarksNotifier.saveNote(
      bookId: canonical.bookId,
      chapter: canonical.chapter,
      verse: canonical.verse,
      note: result.note,
    );
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result.note != null ? 'Заметка сохранена' : 'Заметка удалена',
          ),
        ),
      );
  }

  int _parallelCountForVerse(Verse verse) => _crossReferencesFor(
    VerseRef(bookId: verse.bookId, chapter: verse.chapter, verse: verse.verse),
  ).length;

  /// Curated parallels first, then OpenBible.info references, deduplicated.
  List<VerseRef> _crossReferencesFor(VerseRef ref) {
    final result = <VerseRef>[
      ...findParallelPassages(ref, translation: _loadedTranslation),
    ];
    final seen = result.toSet();
    for (final item in crossReferenceIndexNotifier.value.lookup(
      ref,
      _loadedTranslation,
    )) {
      if (seen.add(item.start)) result.add(item.start);
    }
    return result;
  }

  Future<void> _handleOpenParallelPassages(
    Verse verse, {
    ParallelSheetMode mode = ParallelSheetMode.translations,
  }) async {
    final sourceRef = VerseRef(
      bookId: verse.bookId,
      chapter: verse.chapter,
      verse: verse.verse,
    );
    final parallels = mode == ParallelSheetMode.crossReferences
        ? _crossReferencesFor(sourceRef)
        : const <VerseRef>[];
    final localizedBook = localizeBookForTranslation(
      widget.book,
      _loadedTranslation,
    );
    final sourceTitle =
        '${bookAbbreviationFor(localizedBook)} ${verse.chapter}:${verse.verse}';
    final action = await showParallelPassagesSheet(
      context,
      repository: widget.repository,
      sourceRef: sourceRef,
      sourceTitle: sourceTitle,
      parallels: parallels,
      translation: _loadedTranslation,
      mode: mode,
    );
    if (!mounted || action == null) {
      return;
    }

    switch (action) {
      case SwitchParallelTranslationAction(:final translation):
        _chapterState.value = _ReaderChapterState(
          chapter: _chapterState.value.chapter,
          verses: _chapterState.value.verses,
          footnotes: _chapterState.value.footnotes,
          headings: _chapterState.value.headings,
          isLoading: false,
          highlightedVerse: verse.verse,
        );
        await _switchTranslationRequested(translation);
      case OpenParallelReferenceAction(ref: final selected):
        final rawTargetBook = await widget.repository.getBookById(
          selected.bookId,
        );
        if (!mounted || rawTargetBook == null) {
          return;
        }
        final targetBook = localizeBookForTranslation(
          rawTargetBook,
          _loadedTranslation,
        );
        final canonical = convertVerseReference(
          selected,
          from: _loadedTranslation,
          to: BibleTranslation.nwt,
        );
        await widget.recentPassagesNotifier?.record(
          bookId: canonical.bookId,
          chapter: canonical.chapter,
          verse: canonical.verse,
        );
        if (!mounted) {
          return;
        }
        await Navigator.of(context).push<void>(
          FastPageRoute<void>(
            builder: (_) => BibleReaderPage(
              repository: widget.repository,
              book: targetBook,
              initialChapter: selected.chapter,
              highlightedVerse: selected.verse,
              bookmarksNotifier: _bookmarksNotifier,
              settingsNotifier: _settingsNotifier,
              recentPassagesNotifier: widget.recentPassagesNotifier,
              launcherBridge: widget.launcherBridge,
              copyToClipboard: widget.copyToClipboard,
              onSwitchTranslation: widget.onSwitchTranslation,
              hasNwtImported: widget.hasNwtImported,
              importedTranslations: widget.importedTranslations,
            ),
          ),
        );
    }
  }

  Future<void> _handleHighlightVerse(Verse verse) async {
    final localizedBook = localizeBookForTranslation(
      widget.book,
      _loadedTranslation,
    );
    final referenceTitle =
        '${bookAbbreviationFor(localizedBook)} ${verse.chapter}:${verse.verse}';
    await showVerseHighlightSheet(
      context,
      referenceTitle: referenceTitle,
      verse: verse,
      highlightsNotifier: _highlightsNotifier,
    );
  }

  Future<void> _handlePinChapterShortcut() async {
    final bridge = widget.launcherBridge ?? AndroidLauncherBridge();
    final pinned = await bridge.pinChapterShortcut(
      book: widget.book,
      chapter: _chapterState.value.chapter,
    );
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            pinned
                ? 'Ярлык добавлен на рабочий стол'
                : 'Ярлыки не поддерживаются на этом устройстве',
          ),
        ),
      );
  }

  @override
  void dispose() {
    _settingsNotifier.removeListener(_handleSettingsChanged);
    _chapterState.dispose();
    _highlightsNotifier.dispose();
    if (_ownsBookmarksNotifier) {
      _bookmarksNotifier.dispose();
    }
    if (_ownsSettingsNotifier) {
      _settingsNotifier.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_ReaderChapterState>(
      valueListenable: _chapterState,
      builder: (context, chapterState, _) {
        final localizedBook = localizeBookForTranslation(
          widget.book,
          _settingsNotifier.value.translation,
        );
        if (chapterState.isLoading && chapterState.verses.isEmpty) {
          final loadingSettings = _settingsNotifier.value;
          return Theme(
            data: AppTheme.resolveReaderTheme(
              loadingSettings.readerTheme,
              Theme.of(context),
            ),
            child: Scaffold(
              appBar: AppBar(
                title: Text(
                  '${localizedBook.name} ${chapterState.chapter}',
                  style: AppTypography.reference(null),
                ),
              ),
              body: ReaderSkeleton(
                maxWidth: AppTypography.readingWidth(
                  fontSize: loadingSettings.fontSize,
                  preferredWidth: loadingSettings.readingWidth,
                  textScaler: MediaQuery.textScalerOf(context),
                ),
                fontSize: loadingSettings.fontSize,
                lineHeight: loadingSettings.lineHeight,
                fontFamily: loadingSettings.fontFamily,
              ),
            ),
          );
        }

        return ValueListenableBuilder<AppSettings>(
          valueListenable: _settingsNotifier,
          builder: (context, settings, _) {
            final activeTranslation = settings.translation;
            final displayBook = localizeBookForTranslation(
              widget.book,
              activeTranslation,
            );
            return ValueListenableBuilder<List<Bookmark>>(
              valueListenable: _bookmarksNotifier,
              builder: (context, _, _) {
                return ValueListenableBuilder<List<VerseHighlight>>(
                  valueListenable: _highlightsNotifier,
                  builder: (context, _, _) {
                    return ReaderScreen(
                      book: displayBook,
                      chapter: chapterState.chapter,
                      verses: chapterState.verses,
                      footnotes: chapterState.footnotes,
                      headings: chapterState.headings,
                      highlightedVerse: chapterState.highlightedVerse,
                      searchQuery: widget.searchQuery,
                      settings: settings,
                      activeTranslation: widget.onSwitchTranslation != null
                          ? activeTranslation
                          : null,
                      onToggleTranslation: widget.onSwitchTranslation != null
                          ? () => _handleReaderTranslationTap(activeTranslation)
                          : null,
                      onOpenSettings: () => showReaderSettingsSheet(
                        context,
                        _settingsNotifier,
                        onSelectTranslation: widget.onSwitchTranslation,
                        hasNwtImported: widget.hasNwtImported,
                        importedTranslations: widget.importedTranslations,
                      ),
                      onPreviousChapter: chapterState.chapter > 1
                          ? () => _loadChapter(chapterState.chapter - 1)
                          : null,
                      onNextChapter: chapterState.chapter < displayBook.chapters
                          ? () => _loadChapter(chapterState.chapter + 1)
                          : null,
                      isBookmarked: (verse) {
                        final canonical = _canonicalCoordinate(
                          verse.chapter,
                          verse.verse,
                        );
                        return _bookmarksNotifier.isBookmarked(
                          bookId: canonical.bookId,
                          chapter: canonical.chapter,
                          verse: canonical.verse,
                        );
                      },
                      onToggleBookmark: _handleToggleBookmark,
                      isFavouriteVerse: _isFavouriteVerse,
                      onToggleFavouriteVerse: _handleToggleFavouriteVerse,
                      noteForVerse: (verse) {
                        final canonical = _canonicalCoordinate(
                          verse.chapter,
                          verse.verse,
                        );
                        return _bookmarksNotifier.noteFor(
                          bookId: canonical.bookId,
                          chapter: canonical.chapter,
                          verse: canonical.verse,
                        );
                      },
                      onEditNote: _handleEditNote,
                      onAddVersesToRecord: _addVersesToRecord,
                      highlightsForVerse: (verse) =>
                          _highlightsNotifier.highlightsForVerse(
                            bookId: verse.bookId,
                            chapter: verse.chapter,
                            verse: verse.verse,
                          ),
                      onHighlightVerse: _handleHighlightVerse,
                      parallelCountForVerse: _parallelCountForVerse,
                      onOpenParallelPassages: _handleOpenParallelPassages,
                      onOpenCrossReferences: (verse) =>
                          _handleOpenParallelPassages(
                            verse,
                            mode: ParallelSheetMode.crossReferences,
                          ),
                      onPinChapterShortcut:
                          !kIsWeb &&
                              defaultTargetPlatform == TargetPlatform.android
                          ? _handlePinChapterShortcut
                          : null,
                      copyToClipboard: widget.copyToClipboard,
                      peekChapterVerses: (chapter) =>
                          widget.repository.peekChapter(
                            widget.book.id,
                            chapter,
                            translation: _loadedTranslation,
                          ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
