import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const List<RecentPassage> _recents = <RecentPassage>[
  RecentPassage(bookId: 40, chapter: 6, verse: 33, openedAt: 3000),
  RecentPassage(bookId: 19, chapter: 19, verse: 1, openedAt: 2000),
  RecentPassage(bookId: 40, chapter: 5, verse: 3, openedAt: 1000),
];

const String _verse =
    'Ищите же прежде Царства Божия и правды Его, и это все приложится вам.';

const Key _codesKey = Key('input_codes_button');
const Key _schemeKey = Key('abbreviation_scheme_card');
const Key _continuationKey = Key('book_continuation_scheme_card');

void main() {
  late List<Book> books;

  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  Future<void> pumpHome(
    WidgetTester tester, {
    Size size = const Size(360, 800),
    double textScale = 1.0,
    List<RecentPassage> recentPassages = _recents,
    bool bookGridInput = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    if (textScale != 1.0) {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
    }
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: AppTheme.goldLightTheme(),
        home: QuickInputScreen(
          books: books,
          bookGridInput: bookGridInput,
          recentPassages: recentPassages,
          loadRecentVerseText: (RecentPassage passage) async => _verse,
          onOpenRecent: (_) {},
          onOpenReference: (_) {},
          onToggleBookGrid: bookGridInput ? null : () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  Rect rectOf(WidgetTester tester, String key) =>
      tester.getRect(find.byKey(Key(key)));

  Finder inputCard() => find
      .ancestor(
        of: find.byKey(const Key('input_display_text')),
        matching: find.byType(Card),
      )
      .first;

  /// Top edge of the keypad's first key row (letters or digits).
  double keypadTop(WidgetTester tester) {
    double? top;
    for (final Element element in find
        .byWidgetPredicate(
          (Widget widget) =>
              widget.key is ValueKey<String> &&
              ((widget.key! as ValueKey<String>).value.startsWith('code_key_') ||
                  (widget.key! as ValueKey<String>).value.startsWith('num_key_') ||
                  widget.key == const Key('code_backspace_key') ||
                  widget.key == const Key('num_backspace_key')),
        )
        .evaluate()) {
      final Rect rect = tester.getRect(find.byKey(element.widget.key!));
      top = top == null || rect.top < top ? rect.top : top;
    }
    expect(top, isNotNull, reason: 'keypad keys must be laid out');
    return top!;
  }

  void expectCodesButtonInsideCard(WidgetTester tester, Rect cardRect) {
    final Finder button = find.byKey(_codesKey);
    expect(button, findsOneWidget);
    final Rect buttonRect = tester.getRect(button);
    expect(buttonRect.width, greaterThanOrEqualTo(48));
    expect(buttonRect.height, greaterThanOrEqualTo(48));
    expect(buttonRect.left, greaterThanOrEqualTo(cardRect.left));
    expect(buttonRect.right, lessThanOrEqualTo(cardRect.right));
    expect(buttonRect.top, greaterThanOrEqualTo(cardRect.top));
    expect(buttonRect.bottom, lessThanOrEqualTo(cardRect.bottom));
    expect(
      find.descendant(of: button, matching: find.text('Сокращения')),
      findsOneWidget,
    );
  }

  testWidgets('G6: idle home has no scheme row; card sits 12 dp above keypad', (
    tester,
  ) async {
    await pumpHome(tester);

    // The low-value permanent scheme row between the input card and the
    // keyboard is gone entirely.
    expect(find.byKey(_schemeKey), findsNothing);
    expect(find.text('Схема ввода сокращений'), findsNothing);
    expect(find.byKey(const Key('scheme_toggle_button')), findsNothing);

    final Rect card = tester.getRect(inputCard());
    final Rect chips = rectOf(tester, 'recent_chips_fade');
    final double keyTop = keypadTop(tester);

    // Space freed by the row goes to the keyboard side: the input card is now
    // the last header block, on the exact 12 dp group gap above the keypad.
    expect(card.top - chips.bottom, moreOrLessEquals(AppSpacing.controlGap, epsilon: 0.5));
    expect(card.height, moreOrLessEquals(116, epsilon: 0.5));
    expect(keyTop - card.bottom, moreOrLessEquals(AppSpacing.groupGap, epsilon: 0.5));

    // The codes entry lives inside the input card as a 48 dp text button.
    expectCodesButtonInsideCard(tester, card);

    // The phase label and the button share one vertically centred row.
    final Rect label = tester.getRect(find.text('Выберите книгу (66)'));
    final Rect button = tester.getRect(find.byKey(_codesKey));
    expect(label.center.dy, moreOrLessEquals(button.center.dy, epsilon: 0.5));
    expect(label.right, lessThanOrEqualTo(button.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('G6: codes button opens the abbreviations sheet and picks a book', (
    tester,
  ) async {
    await pumpHome(tester);

    await tester.tap(find.byKey(_codesKey));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('book_codes_list')), findsOneWidget);
    expect(find.text('Список всех сокращений'), findsOneWidget);
    expect(find.byKey(const Key('book_code_row_1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('codes_filter_nt')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('book_code_row_1')), findsNothing);
    expect(find.byKey(const Key('book_code_row_40')), findsOneWidget);

    await tester.tap(find.byKey(const Key('book_code_row_40')));
    await tester.pumpAndSettle();

    // Sheet closes, the book is confirmed and the button yields to the clear
    // action in the chapter-entry phase.
    expect(find.byKey(const Key('book_codes_list')), findsNothing);
    expect(find.byKey(const Key('num_open_key')), findsOneWidget);
    expect(find.byKey(_codesKey), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
      'Матфея',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('G6: typing swaps the button for live continuations; clearing restores it', (
    tester,
  ) async {
    await pumpHome(tester);

    await tester.tap(find.byKey(const Key('code_key_П')));
    await tester.pump();

    // Live continuation card appears 8 dp under the input card, auto-expanded;
    // the idle entry button is hidden while typing and no idle scheme row
    // ever shows up.
    expect(find.byKey(_schemeKey), findsNothing);
    expect(find.byKey(_codesKey), findsNothing);
    expect(find.byKey(_continuationKey), findsOneWidget);
    final Rect card = tester.getRect(inputCard());
    final Rect continuation = rectOf(tester, 'book_continuation_scheme_card');
    expect(continuation.top - card.bottom, moreOrLessEquals(AppSpacing.controlGap, epsilon: 0.5));
    expect(
      find.descendant(
        of: find.byKey(_continuationKey),
        matching: find.text('Псалмы'),
      ),
      findsOneWidget,
    );
    expect(keypadTop(tester) - continuation.bottom, moreOrLessEquals(AppSpacing.groupGap, epsilon: 0.5));

    // Collapsing the continuation puts the keypad back on the 12 dp gap.
    await tester.tap(find.byKey(const Key('continuation_scheme_toggle')));
    await tester.pumpAndSettle();
    final Rect collapsed = rectOf(tester, 'book_continuation_scheme_card');
    expect(keypadTop(tester) - collapsed.bottom, moreOrLessEquals(AppSpacing.groupGap, epsilon: 0.5));

    // Back to empty: the continuation card disappears, the codes button comes
    // back inside the input card and the input card again sits 12 dp above
    // the keypad with no scheme row.
    await tester.tap(find.byKey(const Key('code_backspace_key')));
    await tester.pump();

    expect(find.byKey(_continuationKey), findsNothing);
    expect(find.byKey(_schemeKey), findsNothing);
    final Rect idleCard = tester.getRect(inputCard());
    expect(idleCard.height, moreOrLessEquals(116, epsilon: 0.5));
    expect(keypadTop(tester) - idleCard.bottom, moreOrLessEquals(AppSpacing.groupGap, epsilon: 0.5));
    expectCodesButtonInsideCard(tester, idleCard);
    expect(tester.takeException(), isNull);
  });

  testWidgets('G6: tile grid mode has no scheme row and no codes button', (
    tester,
  ) async {
    await pumpHome(tester, bookGridInput: true);

    expect(find.byKey(_schemeKey), findsNothing);
    expect(find.byKey(_codesKey), findsNothing);
    expect(find.text('Схема ввода сокращений'), findsNothing);
    final Rect card = tester.getRect(inputCard());
    // Compact card without the 48 dp button row: label + hero rows only.
    expect(card.height, moreOrLessEquals(84, epsilon: 0.5));
    expect(rectOf(tester, 'book_grid_keypad').top, greaterThanOrEqualTo(card.bottom + AppSpacing.groupGap - 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('G6: desktop idle home hides the scheme card but keeps the button', (
    tester,
  ) async {
    await pumpHome(tester, size: const Size(1280, 900));

    expect(find.byKey(const Key('desktop_navigation_rail')), findsOneWidget);
    expect(find.byKey(_schemeKey), findsNothing);
    expect(find.text('Схема ввода сокращений'), findsNothing);
    final Rect card = tester.getRect(inputCard());
    expectCodesButtonInsideCard(tester, card);

    // The desktop button opens the same abbreviations sheet.
    await tester.tap(find.byKey(_codesKey));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('book_codes_list')), findsOneWidget);
    await tester.tap(find.byKey(const Key('close_codes_sheet_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('book_codes_list')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('G6: compact 360x640 keeps the button inside the card, rhythm exact', (
    tester,
  ) async {
    await pumpHome(tester, size: const Size(360, 640));

    expect(tester.takeException(), isNull);
    expect(find.byKey(_schemeKey), findsNothing);
    expect(find.byKey(const Key('home_last_read_card')), findsNothing);
    final Rect card = tester.getRect(inputCard());
    final Rect chips = rectOf(tester, 'recent_chips_fade');
    expect(chips.height, 48);
    expect(card.top - chips.bottom, moreOrLessEquals(AppSpacing.controlGap, epsilon: 0.5));
    expect(keypadTop(tester) - card.bottom, moreOrLessEquals(AppSpacing.groupGap, epsilon: 0.5));
    expectCodesButtonInsideCard(tester, card);
    expect(tester.takeException(), isNull);
  });

  testWidgets('G6: 360 dp at 2x scale keeps the 48 dp button row and exact rhythm', (
    tester,
  ) async {
    await pumpHome(tester, textScale: 2.0);

    expect(tester.takeException(), isNull);
    expect(find.byKey(_schemeKey), findsNothing);
    final Rect card = tester.getRect(inputCard());
    final Rect chips = rectOf(tester, 'recent_chips_fade');
    final double keyTop = keypadTop(tester);

    // Only the hero text line grows at 2x: 116 → 164 dp (+48), the button row
    // stays 48 dp high, and the card still ends 12 dp above the keypad.
    expect(card.height, moreOrLessEquals(164, epsilon: 0.5));
    expect(card.top - chips.bottom, moreOrLessEquals(AppSpacing.controlGap, epsilon: 0.5));
    expect(keyTop - card.bottom, moreOrLessEquals(AppSpacing.groupGap, epsilon: 0.5));
    expectCodesButtonInsideCard(tester, card);

    // The phase label truncates with an ellipsis instead of overflowing when
    // the large 2x codes button takes most of the row.
    final Text phaseLabel = tester.widget<Text>(find.text('Выберите книгу (66)'));
    expect(phaseLabel.maxLines, 1);
    expect(phaseLabel.overflow, TextOverflow.ellipsis);
    expect(tester.takeException(), isNull);
  });
}
