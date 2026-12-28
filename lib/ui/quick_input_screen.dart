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
import '../domain/models/recent_passage.dart';
import '../domain/recent_marks.dart';
import '../domain/versification_mapper.dart';
import 'app_theme.dart';
import 'haptics.dart';
import 'input_controller_notifier.dart';
import 'motion.dart';
import 'tabular_figures.dart';
import 'widgets/book_code_scheme_card.dart';
import 'widgets/book_codes_sheet.dart';
import 'widgets/expressive_press.dart';
import 'widgets/letter_keypad.dart';
import 'widgets/metallic_shimmer.dart';
import 'widgets/numeric_keypad.dart';
import 'widgets/responsive_container.dart';
import 'widgets/app_surface_motion.dart';

enum _MoreMenuAction {
  translation,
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
    this.autoOpenVerse = false,
    this.bookNumberInput = false,
    this.bookGridInput = false,
    this.onToggleBookGrid,
    this.frequentBookIds = const <int>[],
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

  /// Advanced mode: pick the book by its canonical number (1 = Бытие).
  final bool bookNumberInput;

  /// Optional book-tile grid instead of letter keys (canon order, by section).
  final bool bookGridInput;

  /// Switches between letter keys and the book list right on this screen.
  final VoidCallback? onToggleBookGrid;

  /// Most opened books, shown as a row above the book list.
  final List<int> frequentBookIds;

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

class _QuickInputScreenState extends State<QuickInputScreen> {
  late InputControllerNotifier _notifier;
  late List<String> _letters;

  /// Letters that can start a code; others appear only when reachable.
  late Set<String> _startLetters;
  late Map<int, Book> _booksById;
  final SecretTapCounter _secretTaps = SecretTapCounter();
  Timer? _autoOpenTimer;

  @override
  void initState() {
    super.initState();
    _initController();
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
    _notifier.addListener(_maybePrefetchChapter);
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
      return;
    }
    if (!identical(oldWidget.maxVersesByChapter, widget.maxVersesByChapter)) {
      _notifier.updateMaxVersesByChapter(widget.maxVersesByChapter);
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
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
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
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.playlist_add,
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasOverflowMenu =
        _hasTranslationAction ||
        widget.onOpenMemorization != null ||
        widget.onOpenVerseList != null ||
        widget.onOpenSettings != null ||
        widget.onCheckUpdates != null ||
        widget.onOpenAbout != null;
    final showBackgroundImage =
        widget.backgroundAssetPath != null &&
        theme.scaffoldBackgroundColor != Colors.black;

    return Focus(
      autofocus: true,
      onKeyEvent: _handleHardwareKeyEvent,
      child: LayoutBuilder(
        builder: (context, viewport) {
          final isDesktopWorkspace =
              viewport.maxWidth >= kDesktopWorkspaceBreakpoint;
          final isExtendedRail =
              viewport.maxWidth >= kDesktopExpandedRailBreakpoint;

          return ValueListenableBuilder<InputState>(
            valueListenable: _notifier,
            builder: (context, state, _) {
              final hasInput =
                  state.bookCodePrefix.isNotEmpty || state.selectedBook != null;
              final canAddBookmark =
                  widget.onAddBookmark != null &&
                  state.selectedBook != null &&
                  state.chapterInput.isNotEmpty;

              final scaffold = Scaffold(
                appBar: AppBar(
                  title: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      GestureDetector(
                        key: const Key('app_bible_icon'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          if (_secretTaps.registerTap(DateTime.now())) {
                            AppHaptics.confirm();
                            widget.onSecretGesture?.call();
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            Icons.auto_stories,
                            size: 26,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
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
                                  horizontal: 4,
                                  vertical: 8,
                                ),
                                child: AnimatedSwitcher(
                                  duration: AppMotion.resolveDuration(
                                    AppMotion.defaultEffectsDuration,
                                    reduceMotion: AppMotion.reduceMotionOf(
                                      context,
                                    ),
                                  ),
                                  switchInCurve: AppMotion.defaultEffectsCurve,
                                  switchOutCurve:
                                      AppMotion.defaultEffectsCurve,
                                  child: Text(
                                    widget.activeTranslation.shortLabel,
                                    key: ValueKey<String>(
                                      widget.activeTranslation.id,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: colorScheme.onSurface,
                                        ),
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
                          if (widget.onAddBookmark != null)
                            IconButton(
                              key: const Key('quick_add_bookmark_button'),
                              tooltip: 'Добавить закладку',
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              icon: const Icon(Icons.bookmark_add_outlined),
                              onPressed: canAddBookmark
                                  ? _handleQuickAddBookmark
                                  : null,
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
                        child: IgnorePointer(
                          child: Opacity(
                            opacity: theme.brightness == Brightness.dark
                                ? 0.08
                                : 0.35,
                            child: Image.asset(
                              widget.backgroundAssetPath!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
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
                child: scaffold,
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
    return <Widget>[
      if (widget.onOpenSearch != null)
        IconButton(
          key: const Key('open_search_button'),
          tooltip: 'Поиск',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.search),
          onPressed: () {
            _cancelAutoOpen();
            widget.onOpenSearch!();
          },
        ),
      if (widget.onAddBookmark != null)
        IconButton(
          key: const Key('quick_add_bookmark_button'),
          tooltip: 'Добавить закладку',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.bookmark_add_outlined),
          onPressed: canAddBookmark ? _handleQuickAddBookmark : null,
        ),
      if (widget.onOpenBookmarks != null)
        IconButton(
          key: const Key('open_bookmarks_button'),
          tooltip: 'Закладки',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.bookmarks_outlined),
          onPressed: () {
            _cancelAutoOpen();
            widget.onOpenBookmarks!();
          },
        ),
      if (widget.onOpenNotebook != null)
        IconButton(
          key: const Key('open_notebook_button'),
          tooltip: 'Блокнот',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.edit),
          onPressed: () {
            _cancelAutoOpen();
            widget.onOpenNotebook!();
          },
        ),
      if (hasOverflowMenu)
        PopupMenuButton<_MoreMenuAction>(
          key: const Key('app_more_menu'),
          tooltip: 'Меню',
          icon: const Icon(Icons.more_vert),
          onOpened: _cancelAutoOpen,
          onSelected: (action) {
            _cancelAutoOpen();
            switch (action) {
              case _MoreMenuAction.translation:
                _handleTranslationAction();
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
                  leading: const Icon(Icons.translate),
                  title: const Text('Сменить перевод'),
                  subtitle: Text(widget.activeTranslation.displayName),
                ),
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
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.file_upload_outlined),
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
    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _phaseLabel(state),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        state.formattedDisplay.isEmpty
                            ? (widget.bookGridInput ? 'Книга' : 'Код книги')
                            : state.formattedDisplay,
                        key: const Key('input_display_text'),
                        maxLines: 2,
                        softWrap: true,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: state.formattedDisplay.isEmpty
                                  ? colorScheme.onSurfaceVariant
                                  : colorScheme.onSurface,
                            )
                            .withTabularFigures,
                      ),
                    ],
                  ),
                ),
                if (hasInput)
                  IconButton(
                    key: const Key('clear_input_button'),
                    onPressed: _handleClearAll,
                    tooltip: 'Очистить',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.close),
                  )
                else if (widget.onOpenReference != null)
                  IconButton(
                    key: const Key('paste_reference_button'),
                    onPressed: _openClipboardReference,
                    tooltip: 'Открыть ссылку из буфера обмена',
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: const Icon(Icons.content_paste_go),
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
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    icon: Icon(
                      widget.bookGridInput
                          ? Icons.keyboard_alt_outlined
                          : Icons.apps,
                    ),
                  ),
              ],
            ),
            if (state.phase == InputPhase.selectingBook &&
                state.livePreview.isNotEmpty) ...<Widget>[
              const SizedBox(height: 4),
              Text(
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
            ],
            if (state.errorMessage != null) ...<Widget>[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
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
            ],
          ],
        ),
      ),
    );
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
    final faded = keypad
        .animate()
        .fadeIn(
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
              icon: const Icon(Icons.dialpad),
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

  Widget _buildMobileBody({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required InputState state,
    required bool hasInput,
  }) {
    final isGrid = _gridStep(state) != null;
    final header = SingleChildScrollView(
      key: const Key('quick_input_scroll'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (widget.collectingVerseList)
            _buildCollectBanner(theme, colorScheme),
          if (widget.recentPassages.isNotEmpty) ...<Widget>[
            _RecentPassagesBar(
              recentPassages: widget.recentPassages,
              formatLabel: _formatRecentLabel,
              onOpenRecent: widget.onOpenRecent,
            ),
            const SizedBox(height: 4),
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
          const SizedBox(height: 4),
          _buildHintOrCandidatePanel(state),
          const SizedBox(height: 4),
        ],
      ),
    );
    final keypad = StaggeredEntrance(
      index: 3,
      // Tile grids scroll by themselves and use the full height.
      child: isGrid
          ? _buildKeypadWidget(state)
          : SingleChildScrollView(child: _buildKeypadWidget(state)),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      child: LayoutBuilder(
        builder: (context, box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: isGrid
              ? <Widget>[
                  // Tile grids: the header is capped at 40% and the grid
                  // takes everything below it.
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: box.maxHeight * 0.4),
                    child: header,
                  ),
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: keypad,
                    ),
                  ),
                ]
              : <Widget>[
                  // Keys: the keypad keeps its natural height at the bottom
                  // (at most 62%), and the hint card with the possible
                  // continuations gets all the space above it.
                  Expanded(
                    child: Align(alignment: Alignment.topCenter, child: header),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: box.maxHeight * 0.62,
                    ),
                    child: keypad,
                  ),
                ],
        ),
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
            icon: Icons.bolt_outlined,
            label: 'Переход',
            action: null,
          ),
          (
            key: const Key('rail_dest_codes'),
            icon: Icons.help_outline,
            label: 'Сокращения',
            action: _openBookCodesSheet,
          ),
          if (widget.onOpenSearch != null)
            (
              key: const Key('rail_dest_search'),
              icon: Icons.search,
              label: 'Поиск',
              action: widget.onOpenSearch,
            ),
          if (widget.onOpenBookmarks != null)
            (
              key: const Key('rail_dest_bookmarks'),
              icon: Icons.bookmarks_outlined,
              label: 'Закладки',
              action: widget.onOpenBookmarks,
            ),
          if (widget.onOpenNotebook != null)
            (
              key: const Key('rail_dest_notebook'),
              icon: Icons.edit,
              label: 'Блокнот',
              action: widget.onOpenNotebook,
            ),
          if (widget.onOpenMemorization != null)
            (
              key: const Key('rail_dest_memorization'),
              icon: Icons.psychology_outlined,
              label: 'Тренажёр',
              action: widget.onOpenMemorization,
            ),
          if (widget.onOpenSettings != null)
            (
              key: const Key('rail_dest_settings'),
              icon: Icons.tune,
              label: 'Настройки',
              action: widget.onOpenSettings,
            ),
          if (_hasTranslationAction)
            (
              key: const Key('rail_dest_translation'),
              icon: Icons.translate,
              label: widget.activeTranslation.shortLabel,
              action: _handleTranslationAction,
            ),
          if (widget.onImportEpub != null)
            (
              key: const Key('rail_dest_import'),
              icon: Icons.file_upload_outlined,
              label: 'Импорт EPUB',
              action: widget.onImportEpub,
            ),
          if (widget.onOpenAbout != null)
            (
              key: const Key('rail_dest_about'),
              icon: Icons.info_outline,
              label: 'О приложении',
              action: widget.onOpenAbout,
            ),
        ];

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
                padding: const EdgeInsets.all(20),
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
                              _RecentPassagesBar(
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
                            const SizedBox(height: 12),
                            _buildHintOrCandidatePanel(state),
                            const SizedBox(height: 12),
                            Card(
                              key: const Key('desktop_keyboard_hints'),
                              elevation: 0,
                              color: colorScheme.surfaceContainerLow,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Icon(
                                      Icons.keyboard_alt_outlined,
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
                                padding: const EdgeInsets.all(16),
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

  Widget _buildHintOrCandidatePanel(InputState state) {
    // Tile grids need the room; the letter-code scheme is irrelevant there.
    if (_gridStep(state) != null) return const SizedBox.shrink();
    if (state.phase == InputPhase.selectingBook) {
      if (state.bookCodePrefix.isEmpty) {
        return BookCodeSchemeCard(
          translation: widget.activeTranslation,
          onTap: _openBookCodesSheet,
        );
      }
      return BookCodeSchemeCard.continuations(
        prefix: state.bookCodePrefix,
        matchingBooks: state.matchingBooks,
        onTap: _openBookCodesSheet,
      );
    }
    if (state.selectedBook != null) {
      return _SelectedBookChipBar(book: state.selectedBook!);
    }
    return const SizedBox.shrink();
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

class _RecentPassagesBar extends StatelessWidget {
  const _RecentPassagesBar({
    required this.recentPassages,
    required this.formatLabel,
    required this.onOpenRecent,
  });

  final List<RecentPassage> recentPassages;
  final String Function(RecentPassage) formatLabel;
  final ValueChanged<RecentPassage>? onOpenRecent;

  @override
  Widget build(BuildContext context) {
    final latest = recentPassages.first;
    final latestLabel = formatLabel(latest);
    final rest = recentPassages.skip(1).take(4).toList(growable: false);

    return SizedBox(
      height: 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 1 + rest.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Semantics(
              button: true,
              label: 'Вернуться к последнему месту $latestLabel',
              child: HapticPress(
                kind: HapticKind.tap,
                enabled: onOpenRecent != null,
                child: ExpressivePress(
                  pressedScale: ExpressivePress.cardScale,
                  child: FilledButton.tonalIcon(
                    key: const Key('last_opened_button'),
                    onPressed: onOpenRecent == null
                        ? null
                        : () => onOpenRecent!(latest),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    icon: const Icon(Icons.history, size: 18),
                    label: Text('Последнее: $latestLabel'),
                  ),
                ),
              ),
            );
          }

          final item = rest[index - 1];
          final label = formatLabel(item);
          return Center(
            child: HapticPress(
              enabled: onOpenRecent != null,
              child: ActionChip(
                key: Key('recent_chip_${index - 1}'),
                label: Text(label),
                onPressed: onOpenRecent == null
                    ? null
                    : () => onOpenRecent!(item),
              ),
            ),
          );
        },
      ),
    );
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
