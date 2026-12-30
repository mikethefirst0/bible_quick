import 'extended_mode_notifier.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/ambient_backdrop.dart';
import 'widgets/book_grid_keypad.dart';
import 'widgets/number_grid_keypad.dart';
import 'widgets/book_number_keypad.dart';
import '../domain/book_number_input.dart';

import '../domain/book_abbreviations.dart';
import '../domain/book_code_search.dart';
import '../domain/clipboard_reference.dart';
import '../domain/book_sections.dart';
import '../domain/hardware_keyboard_mapper.dart';
import '../domain/extended_mode.dart';
import '../domain/input_controller.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/book.dart';
import '../domain/models/home_verse.dart';
import '../domain/models/recent_passage.dart';
import '../domain/recent_marks.dart';
import '../domain/versification_mapper.dart';
import 'app_theme.dart';
import 'focus_order.dart';
import 'haptics.dart';
import 'input_controller_notifier.dart';
import 'motion.dart';
import 'tabular_figures.dart';
import 'typography.dart';
import 'widgets/book_code_scheme_card.dart';
import 'widgets/book_codes_sheet.dart';
import 'widgets/expressive_press.dart';
import 'widgets/last_read_preview.dart';
import 'widgets/letter_keypad.dart';
import 'widgets/metallic_shimmer.dart';
import 'widgets/numeric_keypad.dart';
import 'widgets/paper_pattern_background.dart';
import 'widgets/recent_passages_bar.dart';
import 'widgets/responsive_container.dart';
import 'widgets/app_surface_motion.dart';

enum _MoreMenuAction {
  translation,
  addBookmark,
  bookmarks,
  verseList,
  memorization,
  settings,
  reimport,
  checkUpdates,
  about,
}

/// Main quick-input screen with zero system keyboard, live preview, optional
/// 400ms auto-open, recent places bar, left-handed numeric layout, and >=48dp keys.
class QuickInputScreen extends StatefulWidget {
  /// Creates a [QuickInputScreen].
  const QuickInputScreen({
    required this.books,
    this.maxVersesByChapter = const <({int bookId, int chapter}), int>{},
    this.recentPassages = const <RecentPassage>[],
    this.loadRecentVerseText,
    this.homeVerseSource = HomeVerseSource.lastRead,
    this.homeVerseToken,
    this.loadHomeVerse,
    this.onOpenHomeVerse,
    this.autoOpenVerse = false,
    this.bookNumberInput = false,
    this.bookGridInput = false,
    this.onToggleBookGrid,
    this.frequentBookIds = const <int>[],
    this.frequentBooksExpanded = false,
    this.onToggleFrequentBooks,
    this.collectingVerseList = false,
    this.verseListCount = 0,
    this.onOpenVerseList,
    this.onFinishCollecting,
    this.autoOpenDelay = const Duration(milliseconds: 400),
    this.leftHandedMode = false,
    this.backgroundAssetPath,
    this.activeTranslation = BibleTranslation.nwt,
    this.onToggleTranslation,
    this.onSelectTranslation,
    this.importedTranslations,
    this.onOpenReference,
    this.onOpenRecent,
    this.onOpenBookmarks,
    this.onOpenNotebook,
    this.onCheckUpdates,
    this.onAddBookmark,
    this.onOpenSearch,
    this.onOpenMemorization,
    this.onImportEpub,
    this.onOpenSettings,
    this.onOpenAbout,
    this.onPrefetchChapter,
    this.onSecretGesture,
    super.key,
  });

  /// Catalog of Bible books.
  final List<Book> books;

  /// Per-chapter maximum verse numbers used to disable invalid verse digits.
  final ChapterVerseCounts maxVersesByChapter;

  /// Up to 5 recently opened Bible passages (newest first).
  final List<RecentPassage> recentPassages;

  /// Loads the verse text of a recent passage for the home last-read card.
  /// Returns `null` when the verse is not available locally.
  final Future<String?> Function(RecentPassage passage)? loadRecentVerseText;

  /// Which verse the home card shows (default: last read).
  final HomeVerseSource homeVerseSource;

  /// Host-computed token identifying the currently selected home verse
  /// (favourite, rotation cursor, verse-of-day date, random seed). Changing
  /// it triggers a fresh [loadHomeVerse] call.
  final String? homeVerseToken;

  /// Resolves the home card verse for [homeVerseSource] in the active
  /// translation. When null, the legacy last-read path via
  /// [loadRecentVerseText] and [recentPassages] is used.
  final Future<HomeVerse?> Function()? loadHomeVerse;

  /// Opens the verse shown on the home card.
  final ValueChanged<HomeVerse>? onOpenHomeVerse;

  /// Advanced mode: pick the book by its canonical number (1 = Бытие).
  final bool bookNumberInput;

  /// Optional book-tile grid instead of letter keys (canon order, by section).
  final bool bookGridInput;

  /// Switches between letter keys and the book list right on this screen.
  final VoidCallback? onToggleBookGrid;

  /// Most opened books, shown as a row above the book list.
  final List<int> frequentBookIds;

  /// Whether the «Частые» panel in the book list is open (closed by default).
  final bool frequentBooksExpanded;

  /// Opens or closes the «Частые» panel; the state lives in app settings.
  final VoidCallback? onToggleFrequentBooks;

  /// While true every confirmed reference goes to the «список стихов»
  /// (through [onOpenReference]) and the input is cleared for the next one.
  final bool collectingVerseList;

  /// Number of entries in the «список стихов», shown while collecting.
  final int verseListCount;

  /// Opens the «список стихов» screen.
  final VoidCallback? onOpenVerseList;

  /// Ends collecting verses for the list.
  final VoidCallback? onFinishCollecting;

  /// Whether entering verse digits after `:` auto-opens reading after [autoOpenDelay].
  final bool autoOpenVerse;

  /// Delay before auto-opening after the last verse digit is entered.
  final Duration autoOpenDelay;

  /// Whether to mirror the numeric keypad horizontally for left-handed users.
  final bool leftHandedMode;

  /// Optional subtle background image asset rendered behind the light/dark surface.
  final String? backgroundAssetPath;

  /// Active Bible translation used by book names and navigation hints.
  final BibleTranslation activeTranslation;

  /// Optional callback to toggle between NWT and Synodal translations.
  final VoidCallback? onToggleTranslation;

  /// Optional callback to select any supported [BibleTranslation].
  final Future<void> Function(BibleTranslation target)? onSelectTranslation;

  /// Set of translations currently imported in the local database.
  final Set<BibleTranslation>? importedTranslations;

  /// Callback invoked when the user confirms a valid chapter/verse reference.
  final ValueChanged<ScriptureReference>? onOpenReference;

  /// Callback invoked when tapping «Последнее» or a recent passage chip.
  final ValueChanged<RecentPassage>? onOpenRecent;

  /// Optional callback invoked when tapping the bookmarks screen button.
  final VoidCallback? onOpenBookmarks;

  /// Opens the notebook (Bible records tab of the bookmarks screen).
  final VoidCallback? onOpenNotebook;

  /// Checks GitHub Releases for a newer app version.
  final VoidCallback? onCheckUpdates;

  /// Optional callback invoked when bookmarking the current valid input without
  /// leaving [QuickInputScreen].
  final Future<void> Function(ScriptureReference reference)? onAddBookmark;

  /// Optional callback invoked when tapping the search screen button.
  final VoidCallback? onOpenSearch;

  /// Optional callback opening the isolated verse memorization game.
  final VoidCallback? onOpenMemorization;

  /// Optional callback invoked when choosing to import or re-import an EPUB.
  final VoidCallback? onImportEpub;

  /// Optional callback opening the settings modal sheet.
  final VoidCallback? onOpenSettings;

  /// Optional callback opening the About screen.
  final VoidCallback? onOpenAbout;

  /// Optional callback asking the host to preload [chapter] of [book] in the
  /// background while the user is still typing the reference.
  final void Function(Book book, int chapter)? onPrefetchChapter;

  /// Called after [extendedModeTapCount] quick taps on the Bible icon in the
  /// top-left corner (toggles hidden translations).
  final VoidCallback? onSecretGesture;

  @override
  State<QuickInputScreen> createState() => _QuickInputScreenState();
}

/// Extra wait before auto-opening when the typed verse could still grow by a
/// digit (e.g. `1` in a chapter with 10+ verses).
const Duration ambiguousVerseExtraDelay = Duration(milliseconds: 650);

/// Header height budget at text scale 1.0 used to size the home last-read
/// card so the input block always stays pinned to the keypad: recent bar (48)
/// + control gap (8) + input card (116: phase/action row 48 + gap 4 + hero
/// row 48 + padding 16). The old permanent «Схема ввода сокращений» row (48 +
/// 8) is gone (G6): its entry is the small «Сокращения» text button inside the
/// input card.
const double kHomeHeaderBudget = 172.0;

/// Extra header height budget per unit of text scale above 1.0. Only the hero
/// text line of the input card grows with the text scale (measured: 116 dp at
/// 1.0, 164 dp at 2.0 → +48); the phase/action row stays 48 dp high because
/// of the 48 dp «Сокращения» button, and the recent chips row keeps its
/// height, so the real header at scale 2.0 is 220 dp rather than 2 × 172 dp.
const double kHomeHeaderScaleGrowth = 48.0;

/// Minimum free space above the header budget needed to show the home hint.
const double kHomeHintMinRoom = 40.0;

class _QuickInputScreenState extends State<QuickInputScreen> {
  late InputControllerNotifier _notifier;
  late List<String> _letters;

  /// Letters that can start a code; others appear only when reachable.
  late Set<String> _startLetters;
  late Map<int, Book> _booksById;
  final SecretTapCounter _secretTaps = SecretTapCounter();
  Timer? _autoOpenTimer;

  /// Whether the scheme/continuation card is collapsed on the home screen.
  /// The idle scheme starts collapsed; live continuations expand
  /// automatically as soon as a book-code prefix is present.
  bool _schemeCollapsed = true;

  /// Whether a book-code prefix was present at the last scheme sync; drives
  /// the automatic expand/collapse when the user starts or clears a code.
  bool _hadCodePrefix = false;

  /// Text of the newest recent passage for the home last-read card.
  String? _lastReadText;

  /// Identity of the passage the current [_lastReadText] belongs to.
  String? _lastReadKey;

  /// Whether the last-read lookup has settled (prevents a hint flash while
  /// the verse text is still loading).
  bool _lastReadResolved = true;

  /// Monotonic token used to drop stale async verse loads.
  int _lastReadRequest = 0;

  /// Resolved verse for the selected non-legacy [HomeVerseSource].
  HomeVerse? _homeVerse;

  /// Identity of the request behind [_homeVerse].
  String? _homeVerseKey;

  /// Whether the selected home verse lookup has settled.
  bool _homeVerseResolved = true;

  /// Monotonic token used to drop stale [_homeVerse] loads.
  int _homeVerseRequest = 0;

  @override
  void initState() {
    super.initState();
    _initController();
    _syncHomePreview();
  }

  /// Reloads the home card content for the active source and translation.
  ///
  /// Hidden mode clears the card and skips the hint. With [loadHomeVerse] the
  /// host resolves the verse (favourite, random, rotation, verse of day, or
  /// last read through the same contract); without it the legacy last-read
  /// lookup keeps working for callers that only pass [loadRecentVerseText].
  void _syncHomePreview() {
    if (widget.homeVerseSource == HomeVerseSource.hidden) {
      _lastReadRequest++;
      _lastReadKey = null;
      _lastReadText = null;
      _lastReadResolved = true;
      _homeVerseRequest++;
      _homeVerseKey = null;
      _homeVerse = null;
      _homeVerseResolved = true;
      return;
    }
    final loader = widget.loadHomeVerse;
    if (loader != null) {
      _lastReadRequest++;
      _lastReadKey = null;
      _lastReadText = null;
      _lastReadResolved = true;
      final key =
          '${widget.homeVerseSource.name}|${widget.activeTranslation.id}|'
          '${widget.homeVerseToken ?? ''}';
      if (key == _homeVerseKey) {
        return;
      }
      _homeVerseKey = key;
      _homeVerseResolved = false;
      final request = ++_homeVerseRequest;
      loader().then(
        (verse) {
          if (!mounted || request != _homeVerseRequest) {
            return;
          }
          final trimmed = verse?.text.trim();
          setState(() {
            _homeVerse = (verse == null || trimmed == null || trimmed.isEmpty)
                ? null
                : verse;
            _homeVerseResolved = true;
          });
        },
        onError: (Object _) {
          if (!mounted || request != _homeVerseRequest) {
            return;
          }
          setState(() {
            _homeVerse = null;
            _homeVerseResolved = true;
          });
        },
      );
      return;
    }
    _homeVerseRequest++;
    _homeVerseKey = null;
    _homeVerse = null;
    _homeVerseResolved = true;
    _syncLastReadPreview();
  }

  /// Loads the verse text for the newest recent passage when the passage or
  /// the active translation changes.
  void _syncLastReadPreview() {
    final passages = widget.recentPassages;
    final loader = widget.loadRecentVerseText;
    if (passages.isEmpty || loader == null) {
      _lastReadRequest++;
      _lastReadKey = null;
      _lastReadText = null;
      _lastReadResolved = true;
      return;
    }
    final latest = passages.first;
    final key =
        '${widget.activeTranslation.id}|${latest.bookId}:${latest.chapter}'
        ':${latest.verse}|${latest.openedAt}';
    if (key == _lastReadKey) {
      return;
    }
    _lastReadKey = key;
    _lastReadResolved = false;
    final request = ++_lastReadRequest;
    loader(latest).then(
      (text) {
        if (!mounted || request != _lastReadRequest) {
          return;
        }
        final trimmed = text?.trim();
        setState(() {
          _lastReadText = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
          _lastReadResolved = true;
        });
      },
      onError: (Object _) {
        if (!mounted || request != _lastReadRequest) {
          return;
        }
        setState(() {
          _lastReadText = null;
          _lastReadResolved = true;
        });
      },
    );
  }

  void _initController() {
    _notifier = InputControllerNotifier(
      InputController(
        widget.books,
        maxVersesByChapter: widget.maxVersesByChapter,
      ),
    );
    _letters = BookCodeSearch.extractBookCodeLetters(widget.books);
    _startLetters = _notifier.value.allowedCodeKeys;
    _booksById = <int, Book>{for (final b in widget.books) b.id: b};
    _lastPrefetchKey = null;
    _schemeCollapsed = true;
    _hadCodePrefix = false;
    _notifier.addListener(_maybePrefetchChapter);
    _notifier.addListener(_handleSchemeModeChange);
  }

  void _handleSchemeModeChange() {
    if (!mounted) {
      return;
    }
    final state = _notifier.value;
    final hasPrefix =
        state.phase == InputPhase.selectingBook &&
        state.bookCodePrefix.isNotEmpty;
    if (hasPrefix == _hadCodePrefix) {
      return;
    }
    _hadCodePrefix = hasPrefix;
    setState(() => _schemeCollapsed = !hasPrefix);
  }

  void _toggleSchemeCollapsed() {
    setState(() => _schemeCollapsed = !_schemeCollapsed);
  }

  String? _lastPrefetchKey;

  void _maybePrefetchChapter() {
    final callback = widget.onPrefetchChapter;
    final state = _notifier.value;
    final book = state.selectedBook;
    if (callback == null || book == null) {
      return;
    }
    final chapter = int.tryParse(state.chapterInput) ?? 1;
    if (chapter < 1 || chapter > book.chapters) {
      return;
    }
    final key = '${book.id}:$chapter';
    if (key == _lastPrefetchKey) {
      return;
    }
    _lastPrefetchKey = key;
    callback(book, chapter);
  }

  @override
  void didUpdateWidget(covariant QuickInputScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeTranslation != widget.activeTranslation) {
      _cancelAutoOpen();
      _notifier.dispose();
      _initController();
      _syncHomePreview();
      return;
    }
    if (!identical(oldWidget.maxVersesByChapter, widget.maxVersesByChapter)) {
      _notifier.updateMaxVersesByChapter(widget.maxVersesByChapter);
    }
    if (oldWidget.recentPassages != widget.recentPassages ||
        oldWidget.loadRecentVerseText != widget.loadRecentVerseText ||
        oldWidget.homeVerseSource != widget.homeVerseSource ||
        oldWidget.homeVerseToken != widget.homeVerseToken ||
        oldWidget.loadHomeVerse != widget.loadHomeVerse) {
      _syncHomePreview();
    }
  }

  @override
  void dispose() {
    _cancelAutoOpen();
    _notifier.dispose();
    _bookNumberBuffer.dispose();
    super.dispose();
  }

  void _cancelAutoOpen() {
    _autoOpenTimer?.cancel();
    _autoOpenTimer = null;
  }

  void _handleDigitPressed(int digit) {
    _cancelAutoOpen();
    _notifier.inputDigit(digit);
    final state = _notifier.value;
    // Wait for an actual verse digit: an automatic ':' after the chapter
    // (e.g. «Мф 28:») must not auto-open the whole chapter.
    if (widget.autoOpenVerse &&
        state.phase == InputPhase.enteringVerse &&
        state.verseNumber != null &&
        state.canSubmit) {
      // Ambiguous numbers (Деян 12:1 → maybe 12:10) get a little extra time.
      final delay = state.isVerseInputExtendable
          ? widget.autoOpenDelay + ambiguousVerseExtraDelay
          : widget.autoOpenDelay;
      _autoOpenTimer = Timer(delay, _handleSubmit);
    }
  }

  void _handleColonPressed() {
    _cancelAutoOpen();
    _notifier.inputColon();
  }

  void _handleBackspacePressed() {
    _cancelAutoOpen();
    _notifier.backspace();
  }

  void _handleClearAll() {
    _cancelAutoOpen();
    _gridUsesDigits = false;
    _rangeStart = null;
    _bookNumberBuffer.value = '';
    _notifier.clear();
  }

  bool get _hasTranslationAction =>
      (widget.onSelectTranslation != null ||
          widget.onToggleTranslation != null) &&
      visibleTranslations().length > 1;

  void _handleTranslationAction() {
    _cancelAutoOpen();
    final select = widget.onSelectTranslation;
    if (select == null) {
      widget.onToggleTranslation?.call();
      return;
    }
    final imported =
        widget.importedTranslations ??
        const <BibleTranslation>{BibleTranslation.synodal};
    showAppBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          key: const Key('translation_picker_sheet'),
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
                    key: Key('translation_option_${t.id}'),
                    minTileHeight: 48,
                    leading: Icon(
                      t == widget.activeTranslation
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
                      if (t != widget.activeTranslation) {
                        select(t);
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

  void _openBookCodesSheet() {
    _cancelAutoOpen();
    showBookCodesSheet(
      context,
      books: widget.books,
      onSelectBook: (book) {
        _cancelAutoOpen();
        _notifier.selectBook(book);
      },
    );
  }

  KeyEventResult _handleHardwareKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return KeyEventResult.ignored;
    }

    final hardware = HardwareKeyboard.instance;
    final hasModifier =
        hardware.isControlPressed ||
        hardware.isAltPressed ||
        hardware.isMetaPressed;

    final action = mapHardwareKeyToQuickInputAction(
      state: _notifier.value,
      character: event.character,
      isEnter:
          event.logicalKey == LogicalKeyboardKey.enter ||
          event.logicalKey == LogicalKeyboardKey.numpadEnter,
      isBackspace: event.logicalKey == LogicalKeyboardKey.backspace,
      isEscape: event.logicalKey == LogicalKeyboardKey.escape,
      isSpace: event.logicalKey == LogicalKeyboardKey.space,
      hasModifierKey: hasModifier,
    );
    if (action == null) {
      return KeyEventResult.ignored;
    }

    switch (action) {
      case QuickInputCodeChar(:final char):
        _cancelAutoOpen();
        _notifier.inputCodeChar(char);
      case QuickInputDigit(:final digit):
        _handleDigitPressed(digit);
      case QuickInputColon():
        _handleColonPressed();
      case QuickInputBackspace():
        _handleBackspacePressed();
      case QuickInputClear():
        _handleClearAll();
      case QuickInputConfirmBook():
        _cancelAutoOpen();
        _notifier.confirmBook();
      case QuickInputSubmit():
        _handleSubmit();
    }
    return KeyEventResult.handled;
  }

  void _handleSubmit({bool keepInput = false, bool haptic = true}) {
    _cancelAutoOpen();
    if (!mounted) {
      return;
    }
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) {
      return;
    }
    final reference = _notifier.submit();
    if (reference == null) {
      AppHaptics.reject();
      return;
    }
    if (haptic) AppHaptics.tap();
    widget.onOpenReference?.call(reference);
    // Going back from the reader lands on a clean input screen; the opened
    // verse stays reachable through the recent history. Collecting for the
    // verse list also starts the next entry here. Only the collecting verse
    // grid opts out with [keepInput] so several verses are quick to add.
    if (!keepInput) _handleClearAll();
  }

  /// Reads the clipboard on demand and opens the first reference found in
  /// it («см. Ин 3:16» copied from a message or a publication).
  Future<void> _openClipboardReference() async {
    _cancelAutoOpen();
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } catch (_) {
      text = null;
    }
    if (!mounted) {
      return;
    }
    final reference = text == null
        ? null
        : findReferenceInText(
            text,
            widget.books,
            maxVersesByChapter: widget.maxVersesByChapter,
          );
    if (reference == null) {
      AppHaptics.reject();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('В буфере обмена нет ссылки на стих')),
        );
      return;
    }
    AppHaptics.tap();
    widget.onOpenReference?.call(reference);
  }

  Widget _buildCollectBanner(ThemeData theme, ColorScheme colorScheme) {
    return Card(
      key: const Key('collect_banner'),
      elevation: 0,
      color: colorScheme.primaryContainer,
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xs,
          AppSpacing.sm,
          AppSpacing.xs,
        ),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.playlist_add_rounded,
              size: 20,
              color: colorScheme.onPrimaryContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'В список стихов · ${widget.verseListCount}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: TextButton(
                key: const Key('collect_done_button'),
                onPressed: widget.onFinishCollecting,
                child: const Text('Готово'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleQuickAddBookmark() async {
    _cancelAutoOpen();
    final callback = widget.onAddBookmark;
    if (callback == null) {
      return;
    }

    final reference = _notifier.submit();
    if (reference == null) {
      AppHaptics.reject();
      return;
    }

    final resolvedRef = ScriptureReference(
      book: reference.book,
      chapter: reference.chapter,
      verse: reference.verse ?? 1,
    );
    await callback(resolvedRef);

    if (!mounted) {
      return;
    }
    AppHaptics.tap();
    final abbr = bookAbbreviationFor(resolvedRef.book);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Закладка добавлена: $abbr ${resolvedRef.chapter}:${resolvedRef.verse}',
            style: AppTypography.reference(null),
          ),
        ),
      );
  }

  String _formatRecentLabel(RecentPassage passage) {
    final mapped = widget.activeTranslation == BibleTranslation.nwt
        ? null
        : convertVerseReference(
            VerseRef(
              bookId: passage.bookId,
              chapter: passage.chapter,
              verse: passage.verse,
            ),
            from: BibleTranslation.nwt,
            to: widget.activeTranslation,
          );
    final bookId = mapped?.bookId ?? passage.bookId;
    final chapter = mapped?.chapter ?? passage.chapter;
    final verse = mapped?.verse ?? passage.verse;
    final book = _booksById[bookId];
    final abbr = book != null ? bookAbbreviationFor(book) : 'Кн.$bookId';
    return '$abbr $chapter:$verse';
  }

  String _formatHomeVerseLabel(HomeVerse verse) {
    final book = _booksById[verse.bookId];
    final abbr = book != null
        ? bookAbbreviationFor(book)
        : 'Кн.${verse.bookId}';
    return '$abbr ${verse.chapter}:${verse.verse}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    // The watercolor paper pattern is a light-theme decoration only: in dark
    // themes it would wash the tonal umber or black page with pale beige.
    final showBackgroundImage =
        widget.backgroundAssetPath != null &&
        theme.brightness == Brightness.light;

    return Focus(
      autofocus: true,
      onKeyEvent: _handleHardwareKeyEvent,
      child: LayoutBuilder(
        builder: (context, viewport) {
          final isDesktopWorkspace =
              viewport.maxWidth >= kDesktopWorkspaceBreakpoint;
          final isExtendedRail =
              viewport.maxWidth >= kDesktopExpandedRailBreakpoint;
          // Tablet portrait (700-859 dp) and landscape phones (available
          // width >= 700 dp, e.g. 800 x 360) use the two-pane home instead of
          // stretching the phone keyboard across the whole width.
          final isTabletTwoPane =
              !isDesktopWorkspace && viewport.maxWidth >= kTabletBreakpoint;

          return ValueListenableBuilder<InputState>(
            valueListenable: _notifier,
            builder: (context, state, _) {
              final hasInput =
                  state.bookCodePrefix.isNotEmpty || state.selectedBook != null;
              final canAddBookmark =
                  widget.onAddBookmark != null &&
                  state.selectedBook != null &&
                  state.chapterInput.isNotEmpty;
              final hasOverflowMenu =
                  _hasTranslationAction ||
                  canAddBookmark ||
                  widget.onOpenBookmarks != null ||
                  widget.onOpenMemorization != null ||
                  widget.onOpenVerseList != null ||
                  widget.onOpenSettings != null ||
                  widget.onCheckUpdates != null ||
                  widget.onOpenAbout != null;

              final scaffold = Scaffold(
                appBar: AppBar(
                  title: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      // Decorative logo with a secret ten-tap gesture:
                      // excluded from semantics so TalkBack never stops on an
                      // unlabeled tappable area.
                      ExcludeSemantics(
                        child: GestureDetector(
                          key: const Key('app_bible_icon'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            if (_secretTaps.registerTap(DateTime.now())) {
                              AppHaptics.confirm();
                              widget.onSecretGesture?.call();
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.xs),
                            child: Icon(
                              Icons.auto_stories_rounded,
                              size: AppIconSize.standard,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Flexible(
                        child: Tooltip(
                          message: widget.activeTranslation.displayName,
                          child: ExpressivePress(
                            pressedScale: ExpressivePress.cardScale,
                            child: InkWell(
                              key: const Key('app_title_translation'),
                              borderRadius: AppRadii.mediumAll,
                              onTap: _hasTranslationAction
                                  ? _handleTranslationAction
                                  : null,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.xs,
                                  vertical: AppSpacing.sm,
                                ),
                                child: AnimatedSwitcher(
                                  duration: AppMotion.resolveDuration(
                                    AppMotion.defaultEffectsDuration,
                                    reduceMotion: AppMotion.reduceMotionOf(
                                      context,
                                    ),
                                  ),
                                  switchInCurve: AppMotion.defaultEffectsCurve,
                                  switchOutCurve: AppMotion.defaultEffectsCurve,
                                  // The bar names the translation in plain
                                  // words; the compact code badge stays in
                                  // the reader and sheets.
                                  child: Row(
                                    key: ValueKey<String>(
                                      widget.activeTranslation.id,
                                    ),
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Flexible(
                                        child: Text(
                                          widget.activeTranslation.shortName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color: colorScheme.onSurface,
                                              ),
                                        ),
                                      ),
                                      if (_hasTranslationAction) ...<Widget>[
                                        const SizedBox(width: AppSpacing.xs),
                                        Icon(
                                          Icons.expand_more_rounded,
                                          key: const Key('app_title_chevron'),
                                          size: AppIconSize.standard,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  actions: isDesktopWorkspace
                      ? <Widget>[
                          // Never render a disabled action: the bookmark button
                          // only exists once there is a chapter to bookmark.
                          if (widget.onAddBookmark != null && canAddBookmark)
                            IconButton(
                              key: const Key('quick_add_bookmark_button'),
                              tooltip: 'Добавить закладку',
                              iconSize: AppIconSize.standard,
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: const Icon(Icons.bookmark_add_rounded),
                              onPressed: _handleQuickAddBookmark,
                            ),
                        ]
                      : _buildMobileAppBarActions(
                          hasOverflowMenu: hasOverflowMenu,
                          canAddBookmark: canAddBookmark,
                        ),
                ),
                body: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    if (showBackgroundImage)
                      Positioned.fill(
                        child: PaperPatternBackground(
                          key: const Key('home_background_pattern'),
                          assetPath: widget.backgroundAssetPath!,
                        ),
                      ),
                    SafeArea(
                      child: isDesktopWorkspace
                          ? _buildDesktopWorkspace(
                              context,
                              theme: theme,
                              colorScheme: colorScheme,
                              state: state,
                              hasInput: hasInput,
                              isExtendedRail: isExtendedRail,
                            )
                          : isTabletTwoPane
                          ? _buildTabletBody(
                              theme: theme,
                              colorScheme: colorScheme,
                              state: state,
                              hasInput: hasInput,
                            )
                          : _buildMobileBody(
                              theme: theme,
                              colorScheme: colorScheme,
                              state: state,
                              hasInput: hasInput,
                            ),
                    ),
                  ],
                ),
              );
              // «Выбор книги из списка»: system back returns one step
              // (verse → chapter → book) instead of leaving the app.
              final gridBack =
                  widget.bookGridInput && state.selectedBook != null;
              return PopScope(
                canPop: !gridBack,
                onPopInvokedWithResult: (didPop, _) {
                  if (!didPop) _handleGridBack();
                },
                // Deterministic Tab order: app bar, then body top to bottom.
                child: AppFocusTraversalGroup(child: scaffold),
              );
            },
          );
        },
      ),
    );
  }

  List<Widget> _buildMobileAppBarActions({
    required bool hasOverflowMenu,
    required bool canAddBookmark,
  }) {
    // Quiet chrome: the bar carries only the two everyday destinations -
    // search and records. Everything else lives in the overflow menu, and no
    // action is ever rendered in a disabled state (items appear only when
    // they can actually run).
    return <Widget>[
      if (widget.onOpenSearch != null)
        IconButton(
          key: const Key('open_search_button'),
          tooltip: 'Поиск',
          iconSize: AppIconSize.standard,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.search_rounded),
          onPressed: () {
            _cancelAutoOpen();
            widget.onOpenSearch!();
          },
        ),
      if (widget.onOpenNotebook != null)
        IconButton(
          key: const Key('open_notebook_button'),
          tooltip: 'Записи',
          iconSize: AppIconSize.standard,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.edit_rounded),
          onPressed: () {
            _cancelAutoOpen();
            widget.onOpenNotebook!();
          },
        ),
      if (hasOverflowMenu)
        PopupMenuButton<_MoreMenuAction>(
          key: const Key('app_more_menu'),
          tooltip: 'Меню',
          iconSize: AppIconSize.standard,
          icon: const Icon(Icons.more_vert_rounded),
          onOpened: _cancelAutoOpen,
          onSelected: (action) {
            _cancelAutoOpen();
            switch (action) {
              case _MoreMenuAction.translation:
                _handleTranslationAction();
              case _MoreMenuAction.addBookmark:
                _handleQuickAddBookmark();
              case _MoreMenuAction.bookmarks:
                widget.onOpenBookmarks?.call();
              case _MoreMenuAction.verseList:
                widget.onOpenVerseList?.call();
              case _MoreMenuAction.memorization:
                widget.onOpenMemorization?.call();
              case _MoreMenuAction.settings:
                widget.onOpenSettings?.call();
              case _MoreMenuAction.reimport:
                widget.onImportEpub?.call();
              case _MoreMenuAction.checkUpdates:
                widget.onCheckUpdates?.call();
              case _MoreMenuAction.about:
                widget.onOpenAbout?.call();
            }
          },
          itemBuilder: (context) => <PopupMenuEntry<_MoreMenuAction>>[
            if (_hasTranslationAction)
              PopupMenuItem<_MoreMenuAction>(
                key: const Key('menu_item_translation'),
                value: _MoreMenuAction.translation,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.translate_rounded),
                  title: const Text('Сменить перевод'),
                  subtitle: Text(widget.activeTranslation.displayName),
                ),
              ),
            // Only offered once a chapter is typed, so the menu never carries
            // a greyed-out "add bookmark" entry.
            if (widget.onAddBookmark != null && canAddBookmark)
              const PopupMenuItem<_MoreMenuAction>(
                key: Key('menu_item_add_bookmark'),
                value: _MoreMenuAction.addBookmark,
                child: Text('Добавить закладку'),
              ),
            if (widget.onOpenBookmarks != null)
              const PopupMenuItem<_MoreMenuAction>(
                key: Key('menu_item_bookmarks'),
                value: _MoreMenuAction.bookmarks,
                child: Text('Закладки'),
              ),
            if (widget.onOpenVerseList != null)
              const PopupMenuItem<_MoreMenuAction>(
                key: Key('menu_item_verse_list'),
                value: _MoreMenuAction.verseList,
                child: Text('Список стихов'),
              ),
            if (widget.onOpenMemorization != null)
              const PopupMenuItem<_MoreMenuAction>(
                key: Key('menu_item_memorization'),
                value: _MoreMenuAction.memorization,
                child: Text('Тренажёр стихов'),
              ),
            if (widget.onOpenSettings != null)
              const PopupMenuItem<_MoreMenuAction>(
                key: Key('menu_item_settings'),
                value: _MoreMenuAction.settings,
                child: Text('Настройки'),
              ),
            if (widget.onImportEpub != null)
              const PopupMenuItem<_MoreMenuAction>(
                key: Key('menu_item_reimport'),
                value: _MoreMenuAction.reimport,
                child: Text('Импорт EPUB'),
              ),
            if (widget.onCheckUpdates != null)
              const PopupMenuItem<_MoreMenuAction>(
                key: Key('menu_item_check_updates'),
                value: _MoreMenuAction.checkUpdates,
                child: Text('Проверить обновления'),
              ),
            if (widget.onOpenAbout != null)
              const PopupMenuItem<_MoreMenuAction>(
                key: Key('menu_item_about'),
                value: _MoreMenuAction.about,
                child: Text('О приложении'),
              ),
          ],
        )
      else if (widget.onImportEpub != null)
        IconButton(
          key: const Key('reimport_epub_button'),
          tooltip: 'Импорт EPUB',
          iconSize: AppIconSize.standard,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.file_upload_rounded),
          onPressed: widget.onImportEpub,
        ),
    ];
  }

  Widget _buildInputCard({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required InputState state,
    required bool hasInput,
  }) {
    final display = state.formattedDisplay;
    final hasValue = display.isNotEmpty;
    final placeholder = widget.bookGridInput ? 'Книга' : 'Код книги';
    // G6: the idle letter-code entry lives inside the input card instead of a
    // permanent scheme row between the card and the keyboard. It is shown only
    // when the letter keypad is the active input (not tile grids or numeric
    // book-number entry) and nothing has been typed yet.
    final showCodesButton =
        state.phase == InputPhase.selectingBook &&
        !hasInput &&
        !widget.bookGridInput &&
        !widget.bookNumberInput;
    final surfaces = AppSurfaces.of(context);
    // Hero input: a real reference is the largest, boldest text on the screen
    // and carries the accent colour, while the placeholder drops to a
    // secondary weight so it never competes with the app bar title.
    final valueStyle = hasValue
        ? theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: colorScheme.primary,
          )
        : theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w500,
            color: colorScheme.onSurfaceVariant,
          );
    final actions = <Widget>[
      if (hasInput)
        IconButton(
          key: const Key('clear_input_button'),
          onPressed: _handleClearAll,
          tooltip: 'Очистить',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.close_rounded),
        )
      else if (widget.onOpenReference != null)
        IconButton(
          key: const Key('paste_reference_button'),
          onPressed: _openClipboardReference,
          tooltip: 'Открыть ссылку из буфера обмена',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.content_paste_go_rounded),
        ),
      if (!hasInput && widget.onToggleBookGrid != null)
        // One tap between letter keys and the book list.
        IconButton(
          key: const Key('input_mode_toggle_button'),
          onPressed: () {
            AppHaptics.selection();
            widget.onToggleBookGrid!();
          },
          tooltip: widget.bookGridInput
              ? 'Буквенная клавиатура'
              : 'Список книг',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: Icon(
            widget.bookGridInput
                ? Icons.keyboard_alt_rounded
                : Icons.apps_rounded,
          ),
        ),
    ];
    final heroText = hasValue ? display : placeholder;
    return Card(
      elevation: AppElevation.raised,
      color: surfaces.raised,
      surfaceTintColor: AppPalette.transparent,
      // Same 16 dp page gutter as the verse card, chips and keypad.
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.xs,
          AppSpacing.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.sm),
                    child: Text(
                      _phaseLabel(state),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                // Small text entry for the abbreviations: opens the full
                // sheet of 66 codes (the low-value idle diagram row is gone).
                if (showCodesButton)
                  Tooltip(
                    message: 'Схема ввода сокращений и все 66 кодов',
                    child: TextButton(
                      key: const Key('input_codes_button'),
                      onPressed: _openBookCodesSheet,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.only(
                          left: AppSpacing.sm,
                          right: AppSpacing.md,
                        ),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        foregroundColor: colorScheme.onSurfaceVariant,
                        textStyle: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Text('Сокращения'),
                          const SizedBox(width: AppSpacing.xs),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 16,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            // Trailing actions are vertically centred on the first line of
            // the title (not on its baseline, which made the 48 dp slots hang
            // below the line and stretched the card). When the title wraps,
            // the actions stay on the first line instead of floating between
            // the two lines.
            LayoutBuilder(
              builder: (context, constraints) {
                final resolvedStyle = DefaultTextStyle.of(context).style
                    .merge(valueStyle.withTabularFigures);
                final textWidth =
                    constraints.maxWidth -
                    actions.length * _heroActionSlot -
                    AppSpacing.md;
                final metrics = _measureHeroText(
                  context,
                  heroText,
                  resolvedStyle,
                  textWidth,
                );
                final shift = metrics.firstLineCenter < _heroActionSlot / 2
                    ? _heroActionSlot / 2 - metrics.firstLineCenter
                    : 0.0;
                final iconTop =
                    metrics.firstLineCenter - _heroActionSlot / 2 + shift;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          top: shift,
                          right: AppSpacing.md,
                        ),
                        child: Text(
                          heroText,
                          key: const Key('input_display_text'),
                          maxLines: 2,
                          softWrap: true,
                          overflow: TextOverflow.ellipsis,
                          style: resolvedStyle,
                        ),
                      ),
                    ),
                    for (final action in actions)
                      Padding(
                        padding: EdgeInsets.only(top: iconTop),
                        child: action,
                      ),
                  ],
                );
              },
            ),
            if (state.phase == InputPhase.selectingBook &&
                state.livePreview.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.md),
                child: Text(
                  state.livePreview,
                  key: const Key('live_preview_text'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      )
                      .withTabularFigures,
                ),
              ),
            ],
            if (state.errorMessage != null) ...<Widget>[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.md),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer,
                    borderRadius: AppRadii.smallAll,
                  ),
                  child: Text(
                    state.errorMessage!,
                    key: const Key('input_error_text'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Touch target of one trailing action in the input card (clear, paste,
  /// book list): the icons are centred on the hero text's first line while
  /// keeping a full 48 dp target.
  static const double _heroActionSlot = 48;

  /// Measures [text] with the same style and scaler as the hero [Text] and
  /// returns the vertical centre of its first line and its total height.
  ({double firstLineCenter, double height}) _measureHeroText(
    BuildContext context,
    String text,
    TextStyle style,
    double maxWidth,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 2,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    )..layout(maxWidth: maxWidth < 0 ? 0 : maxWidth);
    final lines = painter.computeLineMetrics();
    final center = lines.isEmpty
        ? 0.0
        : lines.first.baseline - (lines.first.ascent - lines.first.descent) / 2;
    final result = (firstLineCenter: center, height: painter.height);
    painter.dispose();
    return result;
  }

  final ValueNotifier<String> _bookNumberBuffer = ValueNotifier<String>('');

  void _selectBookByNumber(String buffer) {
    final number = BookNumberInput.bookNumber(buffer);
    if (number == null) return;
    for (final book in widget.books) {
      if (book.id == number) {
        _bookNumberBuffer.value = '';
        _notifier.selectBook(book);
        return;
      }
    }
  }

  Widget _buildKeypadWidget(InputState state) {
    final keypad = _buildKeypadRaw(state);
    if (!MetallicShimmer.enabled) return keypad;
    final reduceMotion = AppMotion.reduceMotionOf(context);
    // Letter → digit layout change: soft fade + rise, keyed by phase.
    final faded = keypad.animate().fadeIn(
      duration: reduceMotion
          ? AppMotion.fastEffectsDuration
          : AppMotion.defaultEffectsDuration,
      curve: reduceMotion
          ? AppMotion.fastEffectsCurve
          : AppMotion.defaultEffectsCurve,
    );
    final animated = reduceMotion
        ? faded
        : faded
              .slideY(
                begin: 0.05,
                end: 0,
                duration: AppMotion.fastSpatialDuration,
                curve: AppMotion.fastSpatialCurve,
              )
              .scaleXY(
                begin: 0.98,
                end: 1,
                duration: AppMotion.fastSpatialDuration,
                curve: AppMotion.fastSpatialCurve,
              );
    return KeyedSubtree(
      key: ValueKey<String>(
        '${state.phase.name}-${_gridStep(state)?.name ?? 'keys'}',
      ),
      child: animated,
    );
  }

  /// In «выбор книги из списка» mode the user typed digits instead of
  /// tapping tiles (needed for verse ranges such as 3:5-8).
  bool _gridUsesDigits = false;

  /// First verse of a range being picked on the verse tiles.
  int? _rangeStart;

  /// Which tile grid replaces the keypad for [state], if any.
  _GridStep? _gridStep(InputState state) {
    if (!widget.bookGridInput) return null;
    if (state.phase == InputPhase.selectingBook) return _GridStep.book;
    if (_gridUsesDigits) return null;
    if (state.phase == InputPhase.enteringChapter &&
        state.chapterInput.isEmpty) {
      return _GridStep.chapter;
    }
    if (state.phase == InputPhase.enteringVerse &&
        state.verseInput.isEmpty &&
        !state.hasVerseDash &&
        state.currentChapterMaxVerse != null) {
      return _GridStep.verse;
    }
    return null;
  }

  /// One step back in «выбор книги из списка» mode: digits → verse grid →
  /// chapter grid → book grid.
  void _handleGridBack() {
    _cancelAutoOpen();
    final state = _notifier.value;
    final book = state.selectedBook;
    if (book == null) return;
    if (_rangeStart != null) {
      // First back only drops the half-picked range.
      setState(() => _rangeStart = null);
      return;
    }
    if (state.phase == InputPhase.enteringVerse) {
      final chapter = state.chapterNumber;
      // From the digit keypad go back to the verse tiles when there are any.
      final toVerseGrid =
          _gridUsesDigits &&
          chapter != null &&
          state.currentChapterMaxVerse != null;
      if (_gridUsesDigits) setState(() => _gridUsesDigits = false);
      if (toVerseGrid) {
        _notifier.selectChapter(chapter);
      } else {
        _notifier.selectBook(book);
      }
    } else if (state.chapterInput.isNotEmpty) {
      _notifier.selectBook(book);
    } else {
      _handleClearAll();
    }
  }

  /// Opens the tapped verse and resets the input so returning from the reader
  /// starts the next reference from an empty panel. While collecting for the
  /// verse list the grid stays on the same chapter for quick multiple picks.
  void _openVerseFromGrid(int verse) {
    final chapter = _notifier.value.chapterNumber;
    final start = _rangeStart;
    if (start != null) {
      setState(() => _rangeStart = null);
      // Tapping the marked verse again just cancels the range.
      if (start == verse) return;
      _notifier.selectVerseRange(start, verse);
    } else {
      _notifier.selectVerse(verse);
    }
    final keepGrid = widget.collectingVerseList;
    _handleSubmit(keepInput: keepGrid, haptic: false);
    if (keepGrid && chapter != null) _notifier.selectChapter(chapter);
  }

  Widget _buildKeypadRaw(InputState state) {
    final book = state.selectedBook;
    final recentMarks = widget.bookGridInput
        ? recentChaptersByBook(widget.recentPassages, widget.activeTranslation)
        : const <int, Set<int>>{};
    switch (_gridStep(state)) {
      case _GridStep.book:
        return BookGridKeypad(
          books: widget.books,
          recentBookIds: recentMarks.keys.toSet(),
          frequentBookIds: widget.frequentBookIds,
          frequentExpanded: widget.frequentBooksExpanded,
          onToggleFrequent: widget.onToggleFrequentBooks,
          newWorldNaming: widget.activeTranslation.id.startsWith('nwt'),
          onBookSelected: (b) {
            _gridUsesDigits = false;
            _notifier.selectBook(b);
          },
        );
      case _GridStep.chapter:
        return NumberGridKeypad(
          keyPrefix: 'chapter_grid',
          title: '${bookAbbreviationFor(book!)} · глава',
          hint: 'Удерживайте номер, чтобы открыть главу целиком',
          itemLabel: 'Глава',
          count: book.chapters,
          hue: BookSection.of(book.id).hue,
          onSelected: _notifier.selectChapter,
          // Long press skips the verse step and opens the whole chapter.
          onLongPress: (chapter) {
            _notifier.selectChapter(chapter);
            _handleSubmit(haptic: false);
          },
          onBack: _handleClearAll,
          backTooltip: 'К списку книг',
          marked: recentMarks[book.id] ?? const <int>{},
        );
      case _GridStep.verse:
        return NumberGridKeypad(
          keyPrefix: 'verse_grid',
          title: '${bookAbbreviationFor(book!)} ${state.chapterNumber} · стих',
          itemLabel: 'Стих',
          hint: _rangeStart == null
              ? 'Удерживайте стих, чтобы выбрать диапазон'
              : 'От стиха $_rangeStart — нажмите последний стих',
          count: state.currentChapterMaxVerse!,
          hue: BookSection.of(book.id).hue,
          selected: _rangeStart,
          onSelected: _openVerseFromGrid,
          onLongPress: (verse) =>
              setState(() => _rangeStart = _rangeStart == verse ? null : verse),
          onBack: _handleGridBack,
          backTooltip: 'К списку глав',
          actions: <Widget>[
            IconButton(
              key: const Key('verse_grid_digits'),
              tooltip: 'Ввести цифрами (диапазон стихов)',
              onPressed: () {
                AppHaptics.selection();
                setState(() {
                  _gridUsesDigits = true;
                  _rangeStart = null;
                });
              },
              icon: const Icon(Icons.dialpad_rounded),
            ),
            HapticPress(
              kind: HapticKind.tap,
              child: ExpressivePress(
                pressedScale: ExpressivePress.cardScale,
                child: TextButton(
                  key: const Key('verse_grid_whole_chapter'),
                  // Opening resets the input so returning from the reader
                  // starts a clean entry (collecting finishes and returns to
                  // the book list).
                  onPressed: () => _handleSubmit(haptic: false),
                  child: const Text('Вся глава'),
                ),
              ),
            ),
          ],
        );
      case null:
        break;
    }
    if (state.phase == InputPhase.selectingBook && widget.bookNumberInput) {
      return ValueListenableBuilder<String>(
        valueListenable: _bookNumberBuffer,
        builder: (context, buffer, _) => BookNumberKeypad(
          buffer: buffer,
          books: widget.books,
          onDigit: (digit) {
            final next = '$buffer$digit';
            if (BookNumberInput.isComplete(next)) {
              _selectBookByNumber(next);
            } else {
              _bookNumberBuffer.value = next;
            }
          },
          onBackspace: () => _bookNumberBuffer.value = buffer.isEmpty
              ? ''
              : buffer.substring(0, buffer.length - 1),
          onConfirm: () => _selectBookByNumber(buffer),
        ),
      );
    }
    return state.phase == InputPhase.selectingBook
        ? LetterKeypad(
            state: state,
            // First letters keep fixed places; letters that only continue a
            // code (У, Х, Ц…) appear after them while reachable.
            letters: <String>[
              for (final l in _letters)
                if (_startLetters.contains(l)) l,
              for (final l in _letters)
                if (!_startLetters.contains(l) &&
                    state.allowedCodeKeys.contains(l))
                  l,
            ],
            onCharPressed: _notifier.inputCodeChar,
            onBackspace: _handleBackspacePressed,
            onClearAll: _handleClearAll,
            onConfirmBook: state.canConfirmBook ? _notifier.confirmBook : null,
          )
        : NumericKeypad(
            state: state,
            leftHandedMode: widget.leftHandedMode,
            onDigitPressed: _handleDigitPressed,
            onColonPressed: _handleColonPressed,
            onBackspace: _handleBackspacePressed,
            onClearAll: _handleClearAll,
            onSubmit: () => _handleSubmit(haptic: false),
          );
  }

  /// Free room (in dp) left above the input block for the last-read preview.
  /// The header budget grows sublinearly with [scale] because only the input
  /// card text scales; see [kHomeHeaderScaleGrowth].
  double _homePreviewRoom(double areaHeight, double scale) {
    final headerBudget =
        kHomeHeaderBudget + kHomeHeaderScaleGrowth * (scale - 1);
    return areaHeight - headerBudget - AppSpacing.groupGap;
  }

  /// Number of verse lines (0..[kLastReadPreviewMaxLines]) the content-sized
  /// home card can show inside [room] dp. Returns 0 when even the minimum
  /// card does not fit, so the input block keeps its room on short screens.
  int _lastReadCardLines(double room, double scale) {
    if (room < kLastReadPreviewMinHeight) {
      return 0;
    }
    final labelMedium = AppTypography.labelMedium;
    final referenceHeight =
        (labelMedium.fontSize ?? 12) * (labelMedium.height ?? 1.33) * scale;
    final verseLineHeight =
        kLastReadPreviewFontSize * kLastReadPreviewLineHeight * scale;
    // Card padding (top and bottom), the reference row and the gap before the
    // verse text; 1 dp guards against sub-pixel rounding.
    final chrome =
        AppSpacing.card.vertical + referenceHeight + AppSpacing.sm + 1;
    final fits = ((room - chrome) / verseLineHeight).floor();
    return fits.clamp(0, kLastReadPreviewMaxLines);
  }

  /// Top block of the idle home screen: the content-sized last-read verse
  /// card when the newest recent passage has text, otherwise a calm one-line
  /// hint. The card is dropped (or shows fewer lines) when free room above the
  /// input block is short, so the input always keeps its room.
  List<Widget> _buildHomeTopPreview(
    double areaHeight,
    ThemeData theme,
    ColorScheme colorScheme,
  ) {
    final source = widget.homeVerseSource;
    if (source == HomeVerseSource.hidden) {
      return const <Widget>[];
    }
    final useLoader = widget.loadHomeVerse != null;
    if (!_lastReadResolved || (useLoader && !_homeVerseResolved)) {
      return const <Widget>[];
    }
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0);
    final room = _homePreviewRoom(areaHeight, scale);
    final String? reference;
    final String? text;
    final VoidCallback? onTap;
    if (useLoader) {
      final verse = _homeVerse;
      reference = verse == null ? null : _formatHomeVerseLabel(verse);
      text = verse?.text;
      final open = widget.onOpenHomeVerse;
      onTap = verse == null || open == null ? null : () => open(verse);
    } else {
      final latest = widget.recentPassages.isEmpty
          ? null
          : widget.recentPassages.first;
      reference = latest == null ? null : _formatRecentLabel(latest);
      text = _lastReadText;
      final openRecent = widget.onOpenRecent;
      onTap = latest == null || openRecent == null
          ? null
          : () => openRecent(latest);
    }
    if (reference != null && text != null) {
      final lines = _lastReadCardLines(room, scale);
      if (lines > 0) {
        return <Widget>[
          LastReadPreview(
            reference: reference,
            verseText: text,
            maxLines: lines,
            semanticsLabel: 'Открыть стих: $reference',
            onTap: onTap,
          ),
          const SizedBox(height: AppSpacing.groupGap),
        ];
      }
      // A verse exists but the area is too short for the card.
      return const <Widget>[];
    }
    if (room >= kHomeHintMinRoom) {
      return <Widget>[
        LastReadHint(
          text: source == HomeVerseSource.favourite
              ? 'Отметьте стих любимым в читалке: меню стиха → «Сделать любимым»'
              : LastReadHint.defaultText,
        ),
        const SizedBox(height: AppSpacing.groupGap),
      ];
    }
    return const <Widget>[];
  }

  Widget _buildMobileBody({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required InputState state,
    required bool hasInput,
  }) {
    final isGrid = _gridStep(state) != null;
    // The last-read card above already opens the newest passage, so the
    // mobile recent row only lists older places (no «Последнее» duplicate)
    // and disappears when there is nothing older to show.
    final hasOlderRecents = widget.recentPassages.length > 1;
    final panel = _buildHintOrCandidatePanel(state);
    // Vertical rhythm: control gap (8) inside the input group, group gap (12)
    // between the input group and the keyboard. Gaps are only emitted for
    // blocks that are actually present, so a hidden panel never leaves a
    // stray 4 dp pair behind.
    final headerChildren = <Widget>[
      if (widget.collectingVerseList) _buildCollectBanner(theme, colorScheme),
      if (hasOlderRecents) ...<Widget>[
        RecentPassagesBar(
          recentPassages: widget.recentPassages,
          formatLabel: _formatRecentLabel,
          onOpenRecent: widget.onOpenRecent,
          showLatest: false,
        ),
        const SizedBox(height: AppSpacing.controlGap),
      ],
      StaggeredEntrance(
        index: 1,
        child: _buildInputCard(
          theme: theme,
          colorScheme: colorScheme,
          state: state,
          hasInput: hasInput,
        ),
      ),
      if (panel != null) ...<Widget>[
        const SizedBox(height: AppSpacing.controlGap),
        panel,
      ],
    ];
    final keypad = StaggeredEntrance(
      index: 3,
      // Tile grids scroll by themselves and use the full height.
      child: isGrid
          ? _buildKeypadWidget(state)
          : SingleChildScrollView(child: _buildKeypadWidget(state)),
    );
    return Padding(
      // One 16 dp page gutter on the top and sides, 8 dp control gap at the
      // bottom: the verse card, recent chips, input card, scheme row and
      // keypad share the same gutters.
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sectionGap,
        AppSpacing.lg,
        AppSpacing.controlGap,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          if (isGrid) {
            // Tile grids: the header is capped at 40% and the grid takes
            // everything below it, separated by the group gap.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.4),
                  child: SingleChildScrollView(
                    key: const Key('quick_input_scroll'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: headerChildren,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.groupGap),
                Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: keypad,
                  ),
                ),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              // Keys: the header sits directly above the keypad and the
              // whole block is anchored to the bottom, so tall phones do
              // not keep a dead gap between the input and the keyboard.
              // The free area above it carries the last-read verse card.
              Flexible(
                child: LayoutBuilder(
                  builder: (context, area) => Align(
                    alignment: Alignment.bottomCenter,
                    child: SingleChildScrollView(
                      key: const Key('quick_input_scroll'),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (!hasInput && !widget.collectingVerseList)
                            ..._buildHomeTopPreview(
                              area.maxHeight,
                              theme,
                              colorScheme,
                            ),
                          ...headerChildren,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.groupGap),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: box.maxHeight * 0.62),
                child: keypad,
              ),
            ],
          );
        },
      ),
    );
  }

  /// Two-pane home for tablets (700-859 dp) and landscape phones (>=700 dp
  /// wide, e.g. 800 x 360). The left pane carries the context - last-read
  /// card, recent chips, input card and continuation panel - while the right
  /// pane carries the active keypad or tile grid at a sane key width instead
  /// of stretching six keys across the whole tablet. Both panes are centred
  /// on tall screens and scroll independently when the height is short.
  Widget _buildTabletBody({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required InputState state,
    required bool hasInput,
  }) {
    final isGrid = _gridStep(state) != null;
    final hasOlderRecents = widget.recentPassages.length > 1;
    final panel = _buildHintOrCandidatePanel(state);
    final keypad = StaggeredEntrance(index: 3, child: _buildKeypadWidget(state));
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sectionGap,
        AppSpacing.lg,
        AppSpacing.controlGap,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          return Row(
            key: const Key('home_tablet_layout'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                flex: 5,
                child: KeyedSubtree(
                  key: const Key('home_tablet_header_pane'),
                  child: Center(
                    child: SingleChildScrollView(
                      key: const Key('home_tablet_header_scroll'),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          if (widget.collectingVerseList)
                            _buildCollectBanner(theme, colorScheme),
                          if (!hasInput && !widget.collectingVerseList)
                            ..._buildHomeTopPreview(
                              box.maxHeight,
                              theme,
                              colorScheme,
                            ),
                          if (hasOlderRecents) ...<Widget>[
                            RecentPassagesBar(
                              recentPassages: widget.recentPassages,
                              formatLabel: _formatRecentLabel,
                              onOpenRecent: widget.onOpenRecent,
                              showLatest: false,
                            ),
                            const SizedBox(height: AppSpacing.controlGap),
                          ],
                          StaggeredEntrance(
                            index: 1,
                            child: _buildInputCard(
                              theme: theme,
                              colorScheme: colorScheme,
                              state: state,
                              hasInput: hasInput,
                            ),
                          ),
                          if (panel != null) ...<Widget>[
                            const SizedBox(height: AppSpacing.controlGap),
                            panel,
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.xxl),
              Expanded(
                flex: 6,
                child: KeyedSubtree(
                  key: const Key('home_tablet_keypad_pane'),
                  child: Center(
                    child: isGrid
                        ? keypad
                        : SingleChildScrollView(
                            key: const Key('home_tablet_keypad_scroll'),
                            child: keypad,
                          ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDesktopWorkspace(
    BuildContext context, {
    required ThemeData theme,
    required ColorScheme colorScheme,
    required InputState state,
    required bool hasInput,
    required bool isExtendedRail,
  }) {
    final destinations =
        <({Key key, IconData icon, String label, VoidCallback? action})>[
          (
            key: const Key('rail_dest_quick_input'),
            icon: Icons.bolt_rounded,
            label: 'Переход',
            action: null,
          ),
          (
            key: const Key('rail_dest_codes'),
            icon: Icons.help_outline_rounded,
            label: 'Сокращения',
            action: _openBookCodesSheet,
          ),
          if (widget.onOpenSearch != null)
            (
              key: const Key('rail_dest_search'),
              icon: Icons.search_rounded,
              label: 'Поиск',
              action: widget.onOpenSearch,
            ),
          if (widget.onOpenBookmarks != null)
            (
              key: const Key('rail_dest_bookmarks'),
              icon: Icons.bookmarks_rounded,
              label: 'Закладки',
              action: widget.onOpenBookmarks,
            ),
          if (widget.onOpenNotebook != null)
            (
              key: const Key('rail_dest_notebook'),
              icon: Icons.edit_rounded,
              label: 'Блокнот',
              action: widget.onOpenNotebook,
            ),
          if (widget.onOpenMemorization != null)
            (
              key: const Key('rail_dest_memorization'),
              icon: Icons.psychology_rounded,
              label: 'Тренажёр',
              action: widget.onOpenMemorization,
            ),
          if (widget.onOpenSettings != null)
            (
              key: const Key('rail_dest_settings'),
              icon: Icons.tune_rounded,
              label: 'Настройки',
              action: widget.onOpenSettings,
            ),
          if (_hasTranslationAction)
            (
              key: const Key('rail_dest_translation'),
              icon: Icons.translate_rounded,
              label: widget.activeTranslation.shortName,
              action: _handleTranslationAction,
            ),
          if (widget.onImportEpub != null)
            (
              key: const Key('rail_dest_import'),
              icon: Icons.file_upload_rounded,
              label: 'Импорт EPUB',
              action: widget.onImportEpub,
            ),
          if (widget.onOpenAbout != null)
            (
              key: const Key('rail_dest_about'),
              icon: Icons.info_outline_rounded,
              label: 'О приложении',
              action: widget.onOpenAbout,
            ),
        ];
    final panel = _buildHintOrCandidatePanel(state);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        NavigationRail(
          key: const Key('desktop_navigation_rail'),
          extended: isExtendedRail,
          labelType: isExtendedRail
              ? NavigationRailLabelType.none
              : NavigationRailLabelType.all,
          selectedIndex: 0,
          onDestinationSelected: (index) {
            final action = destinations[index].action;
            if (action != null) {
              _cancelAutoOpen();
              action();
            }
          },
          destinations: <NavigationRailDestination>[
            for (final item in destinations)
              NavigationRailDestination(
                icon: Icon(item.icon, key: item.key),
                label: Text(item.label),
              ),
          ],
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1080),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      flex: 5,
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            if (widget.recentPassages.isNotEmpty) ...<Widget>[
                              RecentPassagesBar(
                                recentPassages: widget.recentPassages,
                                formatLabel: _formatRecentLabel,
                                onOpenRecent: widget.onOpenRecent,
                              ),
                              const SizedBox(height: 12),
                            ],
                            _buildInputCard(
                              theme: theme,
                              colorScheme: colorScheme,
                              state: state,
                              hasInput: hasInput,
                            ),
                            if (panel != null) ...<Widget>[
                              const SizedBox(height: AppSpacing.md),
                              panel,
                            ],
                            const SizedBox(height: AppSpacing.md),
                            Card(
                              key: const Key('desktop_keyboard_hints'),
                              elevation: 0,
                              color: colorScheme.surfaceContainerLow,
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Icon(
                                      Icons.keyboard_alt_rounded,
                                      size: 20,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        'Клавиатура: код книги (МФ), глава и стих (6:33), '
                                        'Enter — открыть, Backspace — назад, Esc — очистить.',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      flex: 6,
                      child: Center(
                        child: SingleChildScrollView(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: Card(
                              elevation: 0,
                              color: colorScheme.surfaceContainerLow,
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                child: _buildKeypadWidget(state),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Scheme/continuation card or the selected-book chip bar above the keypad.
  /// Returns null when there is no panel, so callers only insert a gap when
  /// the panel really takes vertical space and the rhythm stays even.
  Widget? _buildHintOrCandidatePanel(InputState state) {
    // Tile grids need the room; the letter-code scheme is irrelevant there.
    if (_gridStep(state) != null) return null;
    if (state.phase == InputPhase.selectingBook) {
      // Idle: no permanent scheme row under the input card (G6). The codes
      // entry is the small text button inside the input card; the space goes
      // to the keyboard side of the home layout.
      if (state.bookCodePrefix.isEmpty) return null;
      // The continuation card renders nothing when no book matches the prefix.
      if (state.matchingBooks.isEmpty) return null;
      return BookCodeSchemeCard(
        prefix: state.bookCodePrefix,
        matchingBooks: state.matchingBooks,
        collapsed: _schemeCollapsed,
        onToggleCollapsed: _toggleSchemeCollapsed,
        onTap: _openBookCodesSheet,
      );
    }
    if (state.selectedBook != null) {
      return _SelectedBookChipBar(book: state.selectedBook!);
    }
    return null;
  }

  String _phaseLabel(InputState state) {
    switch (_gridStep(state)) {
      case _GridStep.chapter:
        return 'Выберите главу (1–${state.selectedBook!.chapters})';
      case _GridStep.verse:
        return 'Выберите стих (1–${state.currentChapterMaxVerse})';
      case _GridStep.book:
      case null:
        break;
    }
    return switch (state.phase) {
      InputPhase.selectingBook =>
        'Выберите книгу (${state.matchingBooks.length})',
      InputPhase.enteringChapter =>
        'Введите главу (1–${state.selectedBook!.chapters})',
      InputPhase.enteringVerse =>
        state.currentChapterMaxVerse != null
            ? 'Введите стих (1–${state.currentChapterMaxVerse})'
            : 'Введите стих',
    };
  }
}

class _SelectedBookChipBar extends StatelessWidget {
  const _SelectedBookChipBar({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SizedBox(
      key: const Key('selected_book_chip_bar'),
      height: 44,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Chip(
          avatar: CircleAvatar(
            backgroundColor: colorScheme.primaryContainer,
            child: Text(
              book.code,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          label: Text('${book.name} · ${book.chapters} гл.'),
        ),
      ),
    );
  }
}

/// Tile grids of the «выбор книги из списка» mode.
enum _GridStep { book, chapter, verse }
