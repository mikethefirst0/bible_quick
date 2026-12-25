import 'book_abbreviations.dart';
import 'book_code_search.dart';
import 'models/book.dart';

/// Maximum verse number keyed by `(bookId, chapter)`, computed dynamically
/// from the imported Bible verses table.
typedef ChapterVerseCounts = Map<({int bookId, int chapter}), int>;

/// Current stage of the quick scripture reference input flow.
enum InputPhase { selectingBook, enteringChapter, enteringVerse }

/// Validation or input error emitted by [InputController].
enum InputError {
  invalidCodeCharacter,
  ambiguousBookCode,
  chapterOutOfRange,
  chapterRequired,
  invalidVerseNumber,
  verseOutOfRange,
}

/// Resolved Bible reference ready to open in the reader screen.
class ScriptureReference {
  /// Creates a [ScriptureReference].
  const ScriptureReference({
    required this.book,
    required this.chapter,
    this.verse,
    this.endVerse,
  });

  /// Target book.
  final Book book;

  /// Target chapter (1-based).
  final int chapter;

  /// Optional target verse (1-based).
  final int? verse;

  /// Optional inclusive range end verse (1-based).
  final int? endVerse;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ScriptureReference &&
        other.book == book &&
        other.chapter == chapter &&
        other.verse == verse &&
        other.endVerse == endVerse;
  }

  @override
  int get hashCode => Object.hash(book, chapter, verse, endVerse);

  @override
  String toString() {
    if (verse == null) {
      return '${book.name} $chapter';
    }
    if (endVerse != null) {
      return '${book.name} $chapter:$verse-$endVerse';
    }
    return '${book.name} $chapter:$verse';
  }
}

/// Immutable snapshot of [InputController] state.
class InputState {
  /// Creates an [InputState].
  InputState({
    required this.phase,
    required this.bookCodePrefix,
    required List<Book> matchingBooks,
    required this.exactBookMatch,
    required Set<String> allowedCodeKeys,
    required this.selectedBook,
    required this.chapterInput,
    required this.verseInput,
    this.endVerseInput = '',
    this.hasVerseDash = false,
    required this.error,
    required this.errorMessage,
    this.currentChapterMaxVerse,
    this.isAutoColon = false,
  }) : matchingBooks = List<Book>.unmodifiable(matchingBooks),
       allowedCodeKeys = Set<String>.unmodifiable(allowedCodeKeys);

  /// Current input phase.
  final InputPhase phase;

  /// Normalized book code prefix entered so far.
  final String bookCodePrefix;

  /// Books matching [bookCodePrefix].
  final List<Book> matchingBooks;

  /// Book whose code matches [bookCodePrefix] exactly, if any.
  final Book? exactBookMatch;

  /// Allowed next characters during [InputPhase.selectingBook].
  final Set<String> allowedCodeKeys;

  /// Locked book once chapter/verse entry begins.
  final Book? selectedBook;

  /// Digits entered for chapter number.
  final String chapterInput;

  /// Digits entered for verse number.
  final String verseInput;

  /// Digits entered for the inclusive range end verse after `-`.
  final String endVerseInput;

  /// Whether `-` has been entered in verse phase to specify a verse range.
  final bool hasVerseDash;

  /// Last validation error, cleared on the next valid input or backspace.
  final InputError? error;

  /// Human-readable description of [error].
  final String? errorMessage;

  /// Maximum valid verse number for `(selectedBook, chapterNumber)`, or `null`
  /// when verse bounds have not been loaded for that chapter.
  final int? currentChapterMaxVerse;

  /// Whether `:` was inserted automatically because the entered chapter number
  /// cannot be extended by another digit (e.g. `Мф 28`, `Пс 104`).
  final bool isAutoColon;

  /// Parsed chapter number, or `null` when [chapterInput] is empty.
  int? get chapterNumber =>
      chapterInput.isEmpty ? null : int.tryParse(chapterInput);

  /// Parsed verse number, or `null` when [verseInput] is empty.
  int? get verseNumber => verseInput.isEmpty ? null : int.tryParse(verseInput);

  /// Whether the verse being typed is ambiguous: another digit could still
  /// form a valid verse (e.g. `Деян 12:1` may become `12:10`…`12:19`).
  /// Unknown chapter bounds count as ambiguous.
  bool get isVerseInputExtendable {
    final number = hasVerseDash ? endVerseNumber : verseNumber;
    if (number == null || number == 0) {
      return false;
    }
    final max = currentChapterMaxVerse;
    return max == null || number * 10 <= max;
  }

  /// Parsed range end verse number, or `null` when [endVerseInput] is empty.
  int? get endVerseNumber =>
      endVerseInput.isEmpty ? null : int.tryParse(endVerseInput);

  /// Whether an explicit book confirmation action is available.
  bool get canConfirmBook =>
      phase == InputPhase.selectingBook && exactBookMatch != null;

  /// Whether `-` can be entered to start a verse range in memorization mode.
  bool get canEnterDash =>
      phase == InputPhase.enteringVerse &&
      !hasVerseDash &&
      verseNumber != null &&
      verseNumber! >= 1;

  /// Whether `:` can transition from chapter entry to verse entry.
  bool get canEnterColon {
    if (phase == InputPhase.enteringVerse) {
      // Explicit ':' after an automatic one is accepted as a harmless confirm.
      return isAutoColon && verseInput.isEmpty;
    }
    final chapter = chapterNumber;
    final book = selectedBook;
    return phase == InputPhase.enteringChapter &&
        book != null &&
        chapter != null &&
        chapter >= 1 &&
        chapter <= book.chapters;
  }

  /// Whether submitting the current reference produces a valid target.
  bool get canSubmit {
    final book = selectedBook;
    final chapter = chapterNumber;
    if (book == null ||
        chapter == null ||
        chapter < 1 ||
        chapter > book.chapters) {
      return false;
    }
    return switch (phase) {
      InputPhase.selectingBook => false,
      InputPhase.enteringChapter => true,
      InputPhase.enteringVerse =>
        (isAutoColon && verseInput.isEmpty) ||
            (verseNumber != null &&
                verseNumber! >= 1 &&
                (currentChapterMaxVerse == null ||
                    verseNumber! <= currentChapterMaxVerse!) &&
                (!hasVerseDash ||
                    (endVerseNumber != null &&
                        endVerseNumber! > verseNumber! &&
                        (currentChapterMaxVerse == null ||
                            endVerseNumber! <= currentChapterMaxVerse!)))),
    };
  }

  /// Digits `0..9` permitted at the current cursor position.
  Set<int> get allowedDigits {
    switch (phase) {
      case InputPhase.selectingBook:
        return <int>{
          for (final d in const <int>[1, 2, 3])
            if (allowedCodeKeys.contains('$d')) d,
        };
      case InputPhase.enteringChapter:
        final book = selectedBook;
        if (book == null) return const <int>{};
        final allowed = <int>{};
        for (var d = 0; d <= 9; d++) {
          if (chapterInput.isEmpty && d == 0) continue;
          final candidate = int.parse('$chapterInput$d');
          if (candidate <= book.chapters) {
            allowed.add(d);
          }
        }
        return allowed;
      case InputPhase.enteringVerse:
        final maxVerse = currentChapterMaxVerse;
        final activeSegment = hasVerseDash ? endVerseInput : verseInput;
        final allowed = <int>{};
        for (var d = 0; d <= 9; d++) {
          if (activeSegment.isEmpty && d == 0) continue;
          if (maxVerse != null) {
            final candidate = int.parse('$activeSegment$d');
            if (candidate <= maxVerse) {
              allowed.add(d);
            }
          } else if (activeSegment.length < 3) {
            allowed.add(d);
          }
        }
        return allowed;
    }
  }

  /// Formatted reference string for display in the input header.
  String get formattedDisplay {
    switch (phase) {
      case InputPhase.selectingBook:
        return bookCodePrefix;
      case InputPhase.enteringChapter:
        final bookName = selectedBook?.name ?? '';
        return chapterInput.isEmpty ? bookName : '$bookName $chapterInput';
      case InputPhase.enteringVerse:
        final bookName = selectedBook?.name ?? '';
        return hasVerseDash
            ? '$bookName $chapterInput:$verseInput-$endVerseInput'
            : '$bookName $chapterInput:$verseInput';
    }
  }

  /// Live human-readable scripture preview shown above the keypad during entry
  /// (including the full candidate book name while selecting by prefix).
  String get livePreview {
    switch (phase) {
      case InputPhase.selectingBook:
        if (bookCodePrefix.isEmpty) {
          return '';
        }
        final exact = exactBookMatch;
        if (exact != null) {
          return exact.name;
        }
        if (matchingBooks.length == 1) {
          return matchingBooks.first.name;
        }
        if (matchingBooks.isNotEmpty) {
          return '${matchingBooks.first.name} (+${matchingBooks.length - 1})';
        }
        return '';
      case InputPhase.enteringChapter:
      case InputPhase.enteringVerse:
        return formattedDisplay;
    }
  }
}

/// Pure state machine driving quick scripture entry without Flutter dependencies.
class InputController {
  /// Creates an [InputController] over the catalog of [books].
  InputController(
    List<Book> books, {
    ChapterVerseCounts maxVersesByChapter =
        const <({int bookId, int chapter}), int>{},
  }) : _books = List<Book>.unmodifiable(books),
       _maxVersesByChapter = ChapterVerseCounts.unmodifiable(
         maxVersesByChapter,
       ) {
    _state = _buildSelectingState('');
  }

  final List<Book> _books;
  ChapterVerseCounts _maxVersesByChapter;
  late InputState _state;

  int? _maxVerseFor(Book? book, int? chapter) {
    if (book == null || chapter == null) {
      return null;
    }
    return _maxVersesByChapter[(bookId: book.id, chapter: chapter)];
  }

  /// Replaces the known per-chapter maximum verse counts and refreshes [_state].
  InputState updateMaxVersesByChapter(ChapterVerseCounts counts) {
    _maxVersesByChapter = ChapterVerseCounts.unmodifiable(counts);
    if (_state.phase == InputPhase.enteringVerse) {
      final book = _state.selectedBook!;
      final chapter = _state.chapterNumber!;
      final maxVerse = _maxVerseFor(book, chapter);
      final currentVerse = _state.verseNumber;
      final exceeded =
          maxVerse != null && currentVerse != null && currentVerse > maxVerse;
      _state = InputState(
        phase: InputPhase.enteringVerse,
        bookCodePrefix: _state.bookCodePrefix,
        matchingBooks: _state.matchingBooks,
        exactBookMatch: _state.exactBookMatch,
        allowedCodeKeys: const <String>{},
        selectedBook: book,
        chapterInput: _state.chapterInput,
        verseInput: exceeded ? '' : _state.verseInput,
        error: null,
        errorMessage: null,
        currentChapterMaxVerse: maxVerse,
        isAutoColon: _state.isAutoColon,
      );
    }
    return _state;
  }

  /// Catalog of books available for selection.
  List<Book> get books => _books;

  /// Current immutable input state.
  InputState get state => _state;

  /// Handles a letter or leading book-number key press.
  InputState inputCodeChar(String char) {
    if (_state.phase != InputPhase.selectingBook) {
      return _state;
    }

    final key = normalizeBookCode(char);
    if (key.isEmpty) {
      return _state;
    }

    final nextPrefix = '${_state.bookCodePrefix}$key';
    final result = BookCodeSearch.searchPrefix(_books, nextPrefix);

    if (result.hasNoMatches) {
      _state = InputState(
        phase: InputPhase.selectingBook,
        bookCodePrefix: _state.bookCodePrefix,
        matchingBooks: _state.matchingBooks,
        exactBookMatch: _state.exactBookMatch,
        allowedCodeKeys: _state.allowedCodeKeys,
        selectedBook: null,
        chapterInput: '',
        verseInput: '',
        error: InputError.invalidCodeCharacter,
        errorMessage: 'Нет книг с кодом «$nextPrefix»',
      );
      return _state;
    }

    if (result.isUniqueMatch) {
      _state = InputState(
        phase: InputPhase.enteringChapter,
        bookCodePrefix: nextPrefix,
        matchingBooks: result.matches,
        exactBookMatch: result.resolvedBook,
        allowedCodeKeys: const <String>{},
        selectedBook: result.resolvedBook,
        chapterInput: '',
        verseInput: '',
        error: null,
        errorMessage: null,
      );
      return _state;
    }

    // Ambiguous prefix: do not auto-advance even if exactMatch != null.
    _state = InputState(
      phase: InputPhase.selectingBook,
      bookCodePrefix: nextPrefix,
      matchingBooks: result.matches,
      exactBookMatch: result.exactMatch,
      allowedCodeKeys: result.nextCharacters,
      selectedBook: null,
      chapterInput: '',
      verseInput: '',
      error: null,
      errorMessage: null,
    );
    return _state;
  }

  /// Explicitly confirms [InputState.exactBookMatch] when a prefix is ambiguous.
  InputState confirmBook() {
    if (_state.phase != InputPhase.selectingBook) {
      return _state;
    }
    final exact = _state.exactBookMatch;
    if (exact == null) {
      _state = _withError(InputError.ambiguousBookCode, 'Уточните код книги');
      return _state;
    }

    _state = InputState(
      phase: InputPhase.enteringChapter,
      bookCodePrefix: _state.bookCodePrefix,
      matchingBooks: <Book>[exact],
      exactBookMatch: exact,
      allowedCodeKeys: const <String>{},
      selectedBook: exact,
      chapterInput: '',
      verseInput: '',
      error: null,
      errorMessage: null,
    );
    return _state;
  }

  /// Directly selects [book] and transitions to [InputPhase.enteringChapter].
  InputState selectBook(Book book) {
    _state = InputState(
      phase: InputPhase.enteringChapter,
      bookCodePrefix: book.code,
      matchingBooks: <Book>[book],
      exactBookMatch: book,
      allowedCodeKeys: const <String>{},
      selectedBook: book,
      chapterInput: '',
      verseInput: '',
      error: null,
      errorMessage: null,
    );
    return _state;
  }

  /// Picks [chapter] of the selected book in one tap (chapter grid) and
  /// moves straight to verse entry. Out-of-range values are rejected.
  InputState selectChapter(int chapter) {
    final book = _state.selectedBook;
    if (book == null || _state.phase == InputPhase.selectingBook) {
      return _state;
    }
    if (chapter < 1 || chapter > book.chapters) {
      _state = _withError(
        InputError.chapterOutOfRange,
        'В книге «${book.name}» только ${book.chapters} гл.',
      );
      return _state;
    }
    _state = InputState(
      phase: InputPhase.enteringVerse,
      bookCodePrefix: _state.bookCodePrefix,
      matchingBooks: _state.matchingBooks,
      exactBookMatch: _state.exactBookMatch,
      allowedCodeKeys: const <String>{},
      selectedBook: book,
      chapterInput: '$chapter',
      verseInput: '',
      error: null,
      errorMessage: null,
      currentChapterMaxVerse: _maxVerseFor(book, chapter),
      isAutoColon: true,
    );
    return _state;
  }

  /// Picks [verse] of the current chapter in one tap (verse grid).
  /// Replaces any typed verse or range; out-of-range values are rejected.
  InputState selectVerse(int verse) {
    final book = _state.selectedBook;
    final chapter = _state.chapterNumber;
    if (_state.phase != InputPhase.enteringVerse ||
        book == null ||
        chapter == null) {
      return _state;
    }
    final maxVerse = _maxVerseFor(book, chapter);
    if (verse < 1 || (maxVerse != null && verse > maxVerse)) {
      _state = _withError(
        InputError.verseOutOfRange,
        maxVerse != null
            ? 'В главе ${bookAbbreviationFor(book)} $chapter только $maxVerse ст.'
            : 'Номер стиха должен быть больше 0',
      );
      return _state;
    }
    _state = InputState(
      phase: InputPhase.enteringVerse,
      bookCodePrefix: _state.bookCodePrefix,
      matchingBooks: _state.matchingBooks,
      exactBookMatch: _state.exactBookMatch,
      allowedCodeKeys: const <String>{},
      selectedBook: book,
      chapterInput: _state.chapterInput,
      verseInput: '$verse',
      error: null,
      errorMessage: null,
      currentChapterMaxVerse: maxVerse,
      isAutoColon: _state.isAutoColon,
    );
    return _state;
  }

  /// Picks the inclusive range between two tapped verses (verse grid), in
  /// either order. Equal numbers select that single verse.
  InputState selectVerseRange(int first, int last) {
    if (first == last) return selectVerse(first);
    final from = first < last ? first : last;
    final to = first < last ? last : first;
    final book = _state.selectedBook;
    final chapter = _state.chapterNumber;
    if (_state.phase != InputPhase.enteringVerse ||
        book == null ||
        chapter == null) {
      return _state;
    }
    final maxVerse = _maxVerseFor(book, chapter);
    if (from < 1 || (maxVerse != null && to > maxVerse)) {
      _state = _withError(
        InputError.verseOutOfRange,
        maxVerse != null
            ? 'В главе ${bookAbbreviationFor(book)} $chapter только $maxVerse ст.'
            : 'Номер стиха должен быть больше 0',
      );
      return _state;
    }
    _state = InputState(
      phase: InputPhase.enteringVerse,
      bookCodePrefix: _state.bookCodePrefix,
      matchingBooks: _state.matchingBooks,
      exactBookMatch: _state.exactBookMatch,
      allowedCodeKeys: const <String>{},
      selectedBook: book,
      chapterInput: _state.chapterInput,
      verseInput: '$from',
      endVerseInput: '$to',
      hasVerseDash: true,
      error: null,
      errorMessage: null,
      currentChapterMaxVerse: maxVerse,
      isAutoColon: _state.isAutoColon,
    );
    return _state;
  }

  /// Handles a digit press (`0..9`) across book, chapter, or verse phases.
  InputState inputDigit(int digit) {
    if (digit < 0 || digit > 9) {
      throw RangeError.range(digit, 0, 9, 'digit');
    }

    switch (_state.phase) {
      case InputPhase.selectingBook:
        return inputCodeChar('$digit');

      case InputPhase.enteringChapter:
        final book = _state.selectedBook!;
        if (_state.chapterInput.isEmpty && digit == 0) {
          _state = _withError(
            InputError.chapterOutOfRange,
            'Номер главы не может начинаться с 0',
          );
          return _state;
        }
        final candidate = '${_state.chapterInput}$digit';
        final parsed = int.parse(candidate);
        if (parsed > book.chapters) {
          _state = _withError(
            InputError.chapterOutOfRange,
            'В книге «${book.name}» только ${book.chapters} гл.',
          );
          return _state;
        }
        if (parsed * 10 > book.chapters) {
          // No further chapter digit can be valid, so the chapter is final:
          // insert ':' automatically and continue with verse entry.
          _state = InputState(
            phase: InputPhase.enteringVerse,
            bookCodePrefix: _state.bookCodePrefix,
            matchingBooks: _state.matchingBooks,
            exactBookMatch: _state.exactBookMatch,
            allowedCodeKeys: const <String>{},
            selectedBook: book,
            chapterInput: candidate,
            verseInput: '',
            error: null,
            errorMessage: null,
            currentChapterMaxVerse: _maxVerseFor(book, parsed),
            isAutoColon: true,
          );
          return _state;
        }
        _state = InputState(
          phase: InputPhase.enteringChapter,
          bookCodePrefix: _state.bookCodePrefix,
          matchingBooks: _state.matchingBooks,
          exactBookMatch: _state.exactBookMatch,
          allowedCodeKeys: const <String>{},
          selectedBook: book,
          chapterInput: candidate,
          verseInput: '',
          error: null,
          errorMessage: null,
        );
        return _state;

      case InputPhase.enteringVerse:
        final book = _state.selectedBook!;
        final chapter = _state.chapterNumber!;
        final maxVerse = _maxVerseFor(book, chapter);
        final activeSegment = _state.hasVerseDash
            ? _state.endVerseInput
            : _state.verseInput;
        if (activeSegment.isEmpty && digit == 0) {
          _state = _withError(
            InputError.invalidVerseNumber,
            'Номер стиха не может начинаться с 0',
          );
          return _state;
        }
        final candidate = '$activeSegment$digit';
        final parsed = int.parse(candidate);
        if (maxVerse != null) {
          if (parsed > maxVerse) {
            _state = _withError(
              InputError.verseOutOfRange,
              'В главе ${bookAbbreviationFor(book)} $chapter только $maxVerse ст.',
            );
            return _state;
          }
        } else if (activeSegment.length >= 3) {
          _state = _withError(
            InputError.invalidVerseNumber,
            'Слишком большой номер стиха',
          );
          return _state;
        }
        _state = InputState(
          phase: InputPhase.enteringVerse,
          bookCodePrefix: _state.bookCodePrefix,
          matchingBooks: _state.matchingBooks,
          exactBookMatch: _state.exactBookMatch,
          allowedCodeKeys: const <String>{},
          selectedBook: book,
          chapterInput: _state.chapterInput,
          verseInput: _state.hasVerseDash ? _state.verseInput : candidate,
          endVerseInput: _state.hasVerseDash ? candidate : _state.endVerseInput,
          hasVerseDash: _state.hasVerseDash,
          error: null,
          errorMessage: null,
          currentChapterMaxVerse: maxVerse,
          isAutoColon: _state.isAutoColon,
        );
        return _state;
    }
  }

  /// Switches from chapter entry to verse entry (`:`).
  InputState inputColon() {
    if (_state.phase == InputPhase.enteringVerse) {
      if (_state.isAutoColon && _state.verseInput.isEmpty) {
        // User typed ':' out of habit after an automatic one: keep the input
        // and treat ':' as explicit (backspace then keeps the chapter).
        _state = InputState(
          phase: InputPhase.enteringVerse,
          bookCodePrefix: _state.bookCodePrefix,
          matchingBooks: _state.matchingBooks,
          exactBookMatch: _state.exactBookMatch,
          allowedCodeKeys: const <String>{},
          selectedBook: _state.selectedBook,
          chapterInput: _state.chapterInput,
          verseInput: '',
          error: null,
          errorMessage: null,
          currentChapterMaxVerse: _state.currentChapterMaxVerse,
        );
      }
      return _state;
    }
    if (_state.phase != InputPhase.enteringChapter) {
      return _state;
    }
    if (_state.chapterInput.isEmpty) {
      _state = _withError(
        InputError.chapterRequired,
        'Сначала введите номер главы',
      );
      return _state;
    }

    final book = _state.selectedBook!;
    final chapter = _state.chapterNumber!;
    _state = InputState(
      phase: InputPhase.enteringVerse,
      bookCodePrefix: _state.bookCodePrefix,
      matchingBooks: _state.matchingBooks,
      exactBookMatch: _state.exactBookMatch,
      allowedCodeKeys: const <String>{},
      selectedBook: book,
      chapterInput: _state.chapterInput,
      verseInput: '',
      error: null,
      errorMessage: null,
      currentChapterMaxVerse: _maxVerseFor(book, chapter),
    );
    return _state;
  }

  /// Starts entering an inclusive verse range (`-`) during verse entry.
  InputState inputDash() {
    if (!_state.canEnterDash) {
      return _state;
    }
    _state = InputState(
      phase: InputPhase.enteringVerse,
      bookCodePrefix: _state.bookCodePrefix,
      matchingBooks: _state.matchingBooks,
      exactBookMatch: _state.exactBookMatch,
      allowedCodeKeys: const <String>{},
      selectedBook: _state.selectedBook,
      chapterInput: _state.chapterInput,
      verseInput: _state.verseInput,
      endVerseInput: '',
      hasVerseDash: true,
      error: null,
      errorMessage: null,
      currentChapterMaxVerse: _state.currentChapterMaxVerse,
      isAutoColon: _state.isAutoColon,
    );
    return _state;
  }

  /// Removes the last entered character or returns to the previous phase.
  InputState backspace() {
    switch (_state.phase) {
      case InputPhase.enteringVerse:
        if (_state.endVerseInput.isNotEmpty) {
          final book = _state.selectedBook!;
          final chapter = _state.chapterNumber!;
          _state = InputState(
            phase: InputPhase.enteringVerse,
            bookCodePrefix: _state.bookCodePrefix,
            matchingBooks: _state.matchingBooks,
            exactBookMatch: _state.exactBookMatch,
            allowedCodeKeys: const <String>{},
            selectedBook: book,
            chapterInput: _state.chapterInput,
            verseInput: _state.verseInput,
            endVerseInput: _state.endVerseInput.substring(
              0,
              _state.endVerseInput.length - 1,
            ),
            hasVerseDash: true,
            error: null,
            errorMessage: null,
            currentChapterMaxVerse: _maxVerseFor(book, chapter),
            isAutoColon: _state.isAutoColon,
          );
        } else if (_state.hasVerseDash) {
          final book = _state.selectedBook!;
          final chapter = _state.chapterNumber!;
          _state = InputState(
            phase: InputPhase.enteringVerse,
            bookCodePrefix: _state.bookCodePrefix,
            matchingBooks: _state.matchingBooks,
            exactBookMatch: _state.exactBookMatch,
            allowedCodeKeys: const <String>{},
            selectedBook: book,
            chapterInput: _state.chapterInput,
            verseInput: _state.verseInput,
            error: null,
            errorMessage: null,
            currentChapterMaxVerse: _maxVerseFor(book, chapter),
            isAutoColon: _state.isAutoColon,
          );
        } else if (_state.verseInput.isNotEmpty) {
          final book = _state.selectedBook!;
          final chapter = _state.chapterNumber!;
          _state = InputState(
            phase: InputPhase.enteringVerse,
            bookCodePrefix: _state.bookCodePrefix,
            matchingBooks: _state.matchingBooks,
            exactBookMatch: _state.exactBookMatch,
            allowedCodeKeys: const <String>{},
            selectedBook: book,
            chapterInput: _state.chapterInput,
            verseInput: _state.verseInput.substring(
              0,
              _state.verseInput.length - 1,
            ),
            error: null,
            errorMessage: null,
            currentChapterMaxVerse: _maxVerseFor(book, chapter),
            isAutoColon: _state.isAutoColon,
          );
        } else {
          // An automatic ':' is removed together with the last chapter digit
          // («Мф 28:» -> «Мф 2»); an explicit ':' only returns to the chapter.
          final chapterInput = _state.isAutoColon
              ? _state.chapterInput.substring(0, _state.chapterInput.length - 1)
              : _state.chapterInput;
          _state = InputState(
            phase: InputPhase.enteringChapter,
            bookCodePrefix: _state.bookCodePrefix,
            matchingBooks: _state.matchingBooks,
            exactBookMatch: _state.exactBookMatch,
            allowedCodeKeys: const <String>{},
            selectedBook: _state.selectedBook,
            chapterInput: chapterInput,
            verseInput: '',
            error: null,
            errorMessage: null,
          );
        }
        return _state;

      case InputPhase.enteringChapter:
        if (_state.chapterInput.isNotEmpty) {
          _state = InputState(
            phase: InputPhase.enteringChapter,
            bookCodePrefix: _state.bookCodePrefix,
            matchingBooks: _state.matchingBooks,
            exactBookMatch: _state.exactBookMatch,
            allowedCodeKeys: const <String>{},
            selectedBook: _state.selectedBook,
            chapterInput: _state.chapterInput.substring(
              0,
              _state.chapterInput.length - 1,
            ),
            verseInput: '',
            error: null,
            errorMessage: null,
          );
          return _state;
        }
        final trimmedPrefix = _state.bookCodePrefix.isEmpty
            ? ''
            : _state.bookCodePrefix.substring(
                0,
                _state.bookCodePrefix.length - 1,
              );
        _state = _buildSelectingState(trimmedPrefix);
        return _state;

      case InputPhase.selectingBook:
        if (_state.bookCodePrefix.isEmpty) {
          _state = _buildSelectingState('');
          return _state;
        }
        final trimmedPrefix = _state.bookCodePrefix.substring(
          0,
          _state.bookCodePrefix.length - 1,
        );
        _state = _buildSelectingState(trimmedPrefix);
        return _state;
    }
  }

  /// Resets input back to the initial book-selection state.
  InputState clear() {
    _state = _buildSelectingState('');
    return _state;
  }

  /// Validates and returns the completed [ScriptureReference], or `null`
  /// while setting an error on [_state].
  ScriptureReference? submit() {
    switch (_state.phase) {
      case InputPhase.selectingBook:
        _state = _withError(
          InputError.chapterRequired,
          'Сначала выберите книгу и главу',
        );
        return null;

      case InputPhase.enteringChapter:
        final book = _state.selectedBook!;
        final chapter = _state.chapterNumber;
        if (chapter == null) {
          _state = _withError(
            InputError.chapterRequired,
            'Введите номер главы',
          );
          return null;
        }
        if (chapter < 1 || chapter > book.chapters) {
          _state = _withError(
            InputError.chapterOutOfRange,
            'В книге «${book.name}» только ${book.chapters} гл.',
          );
          return null;
        }
        _state = InputState(
          phase: InputPhase.enteringChapter,
          bookCodePrefix: _state.bookCodePrefix,
          matchingBooks: _state.matchingBooks,
          exactBookMatch: _state.exactBookMatch,
          allowedCodeKeys: const <String>{},
          selectedBook: book,
          chapterInput: _state.chapterInput,
          verseInput: '',
          error: null,
          errorMessage: null,
        );
        return ScriptureReference(book: book, chapter: chapter);

      case InputPhase.enteringVerse:
        final book = _state.selectedBook!;
        final chapter = _state.chapterNumber!;
        final maxVerse = _maxVerseFor(book, chapter);
        final verse = _state.verseNumber;
        if (verse == null && _state.isAutoColon) {
          // Chapter was auto-completed and no verse typed: open whole chapter.
          return ScriptureReference(book: book, chapter: chapter);
        }
        if (verse == null || verse < 1) {
          _state = _withError(
            InputError.invalidVerseNumber,
            'Введите номер стиха',
          );
          return null;
        }
        if (maxVerse != null && verse > maxVerse) {
          _state = _withError(
            InputError.verseOutOfRange,
            'В главе ${bookAbbreviationFor(book)} $chapter только $maxVerse ст.',
          );
          return null;
        }
        final endVerse = _state.hasVerseDash ? _state.endVerseNumber : null;
        if (_state.hasVerseDash) {
          if (endVerse == null || endVerse <= verse) {
            _state = _withError(
              InputError.invalidVerseNumber,
              'Введите конечный стих диапазона',
            );
            return null;
          }
          if (maxVerse != null && endVerse > maxVerse) {
            _state = _withError(
              InputError.verseOutOfRange,
              'В главе ${bookAbbreviationFor(book)} $chapter только $maxVerse ст.',
            );
            return null;
          }
        }
        _state = InputState(
          phase: InputPhase.enteringVerse,
          bookCodePrefix: _state.bookCodePrefix,
          matchingBooks: _state.matchingBooks,
          exactBookMatch: _state.exactBookMatch,
          allowedCodeKeys: const <String>{},
          selectedBook: book,
          chapterInput: _state.chapterInput,
          verseInput: _state.verseInput,
          endVerseInput: _state.endVerseInput,
          hasVerseDash: _state.hasVerseDash,
          error: null,
          errorMessage: null,
          currentChapterMaxVerse: maxVerse,
          isAutoColon: _state.isAutoColon,
        );
        return ScriptureReference(
          book: book,
          chapter: chapter,
          verse: verse,
          endVerse: endVerse,
        );
    }
  }

  InputState _buildSelectingState(String prefix) {
    final result = BookCodeSearch.searchPrefix(_books, prefix);
    return InputState(
      phase: InputPhase.selectingBook,
      bookCodePrefix: result.normalizedPrefix,
      matchingBooks: result.matches,
      exactBookMatch: result.exactMatch,
      allowedCodeKeys: result.nextCharacters,
      selectedBook: null,
      chapterInput: '',
      verseInput: '',
      error: null,
      errorMessage: null,
    );
  }

  InputState _withError(InputError error, String message) {
    return InputState(
      phase: _state.phase,
      bookCodePrefix: _state.bookCodePrefix,
      matchingBooks: _state.matchingBooks,
      exactBookMatch: _state.exactBookMatch,
      allowedCodeKeys: _state.allowedCodeKeys,
      selectedBook: _state.selectedBook,
      chapterInput: _state.chapterInput,
      verseInput: _state.verseInput,
      endVerseInput: _state.endVerseInput,
      hasVerseDash: _state.hasVerseDash,
      error: error,
      errorMessage: message,
      currentChapterMaxVerse: _state.currentChapterMaxVerse,
      isAutoColon: _state.isAutoColon,
    );
  }
}
