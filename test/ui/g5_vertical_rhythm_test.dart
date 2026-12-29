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

  void expectOnScale(double gap, {required double expected}) {
    // Every gap on the home screen is one of the 8 / 12 / 16 dp tokens.
    expect(
      gap,
      moreOrLessEquals(expected, epsilon: 0.5),
      reason: 'gap $gap should be $expected on the 8/12/16 rhythm',
    );
    expect(gap % AppSpacing.xs, moreOrLessEquals(0, epsilon: 0.01));
  }

  test('G5: vertical rhythm tokens are the 16/12/8 scale', () {
    expect(AppSpacing.sectionGap, 16);
    expect(AppSpacing.groupGap, 12);
    expect(AppSpacing.controlGap, 8);
    expect(AppSpacing.sectionGap, AppSpacing.lg);
    expect(AppSpacing.groupGap, AppSpacing.md);
    expect(AppSpacing.controlGap, AppSpacing.sm);
    for (final double token in <double>[
      AppSpacing.sectionGap,
      AppSpacing.groupGap,
      AppSpacing.controlGap,
    ]) {
      expect(token % AppSpacing.xs, 0);
    }
    expect(AppSpacing.sectionGap, greaterThan(AppSpacing.groupGap));
    expect(AppSpacing.groupGap, greaterThan(AppSpacing.controlGap));
  });

  testWidgets('G5: idle home stacks every block on the 12/8 rhythm at 360 dp', (
    tester,
  ) async {
    await pumpHome(tester);

    final Rect appBar = tester.getRect(find.byType(AppBar));
    final Rect card = rectOf(tester, 'home_last_read_card');
    final Rect chips = rectOf(tester, 'recent_chips_fade');
    final Rect input = tester.getRect(inputCard());
    final double keyTop = keypadTop(tester);
    final Rect backspace = rectOf(tester, 'code_backspace_key');

    // G6: the permanent scheme row is gone; the input card is the last header
    // block and sits directly on the 12 dp group gap above the keyboard.
    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);

    // Page gutter on top and sides is the section gap (16 dp), bottom is the
    // control gap (8 dp).
    expect(appBar.bottom, 56);
    expect(card.top - appBar.bottom, greaterThanOrEqualTo(16 - 0.5));
    expect(chips.top - appBar.bottom, greaterThanOrEqualTo(16 - 0.5));
    expect(backspace.bottom, moreOrLessEquals(800 - AppSpacing.controlGap, epsilon: 0.5));

    // Fixed gaps follow the tokens: group (12) card → chips, control (8)
    // chips → input card, group (12) input card → keyboard.
    expectOnScale(chips.top - card.bottom, expected: AppSpacing.groupGap);
    expectOnScale(input.top - chips.bottom, expected: AppSpacing.controlGap);
    expectOnScale(keyTop - input.bottom, expected: AppSpacing.groupGap);

    // Heights the rhythm is built on stay on the 4 dp grid: the input card
    // holds the 48 dp phase/action row (label + «Сокращения» button).
    expect(chips.height, 48);
    expect(input.height, 116);
    expect(input.left, AppSpacing.lg);
    expect(input.right, 360 - AppSpacing.lg);
    expect(tester.takeException(), isNull);
  });

  testWidgets('G5: fixed gaps do not grow on taller phones, only the slack', (
    tester,
  ) async {
    await pumpHome(tester, size: const Size(360, 900));

    final Rect appBar = tester.getRect(find.byType(AppBar));
    final Rect card = rectOf(tester, 'home_last_read_card');
    final Rect chips = rectOf(tester, 'recent_chips_fade');
    final Rect input = tester.getRect(inputCard());
    final double keyTop = keypadTop(tester);
    final Rect backspace = rectOf(tester, 'code_backspace_key');

    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
    expectOnScale(chips.top - card.bottom, expected: AppSpacing.groupGap);
    expectOnScale(input.top - chips.bottom, expected: AppSpacing.controlGap);
    expectOnScale(keyTop - input.bottom, expected: AppSpacing.groupGap);
    expect(backspace.bottom, moreOrLessEquals(900 - AppSpacing.controlGap, epsilon: 0.5));
    expect(card.top - appBar.bottom, greaterThanOrEqualTo(16 - 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('G5: compact 360x640 home keeps the same tokens without the card', (
    tester,
  ) async {
    await pumpHome(tester, size: const Size(360, 640));

    final Rect appBar = tester.getRect(find.byType(AppBar));
    expect(find.byKey(const Key('home_last_read_card')), findsNothing);
    final Rect chips = rectOf(tester, 'recent_chips_fade');
    final Rect input = tester.getRect(inputCard());
    final double keyTop = keypadTop(tester);
    final Rect backspace = rectOf(tester, 'code_backspace_key');

    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
    expect(chips.top - appBar.bottom, greaterThanOrEqualTo(16 - 0.5));
    expectOnScale(input.top - chips.bottom, expected: AppSpacing.controlGap);
    expectOnScale(keyTop - input.bottom, expected: AppSpacing.groupGap);
    expect(backspace.bottom, moreOrLessEquals(640 - AppSpacing.controlGap, epsilon: 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('G5: 360 dp at 2x text scale keeps the rhythm and never clips', (
    tester,
  ) async {
    await pumpHome(tester, textScale: 2.0);

    expect(tester.takeException(), isNull);
    final Rect appBar = tester.getRect(find.byType(AppBar));
    final Rect card = rectOf(tester, 'home_last_read_card');
    final Rect chips = rectOf(tester, 'recent_chips_fade');
    final Rect input = tester.getRect(inputCard());
    final double keyTop = keypadTop(tester);
    final Rect backspace = rectOf(tester, 'code_backspace_key');

    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
    expect(card.top, greaterThanOrEqualTo(appBar.bottom));
    expectOnScale(chips.top - card.bottom, expected: AppSpacing.groupGap);
    expectOnScale(input.top - chips.bottom, expected: AppSpacing.controlGap);
    // The whole header fits its scroll area: nothing is hidden under the
    // keypad and the group gap stays exactly 12 dp. At 2x the input card
    // grows only by its hero text line (164 dp), so the codes button row
    // stays 48 dp high.
    expectOnScale(keyTop - input.bottom, expected: AppSpacing.groupGap);
    expect(backspace.bottom, moreOrLessEquals(800 - AppSpacing.controlGap, epsilon: 0.5));
    expect(chips.height, 48);
    expect(input.height, 164);
  });

  testWidgets('G5: calm hint sits on the group gap above the input card', (
    tester,
  ) async {
    await pumpHome(tester, recentPassages: const <RecentPassage>[]);

    final Rect appBar = tester.getRect(find.byType(AppBar));
    final Rect hint = rectOf(tester, 'home_preview_hint');
    final Rect input = tester.getRect(inputCard());
    final double keyTop = keypadTop(tester);

    expect(find.byKey(const Key('home_last_read_card')), findsNothing);
    expect(find.byKey(const Key('recent_chips_fade')), findsNothing);
    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
    expect(hint.top - appBar.bottom, greaterThanOrEqualTo(16 - 0.5));
    expectOnScale(input.top - hint.bottom, expected: AppSpacing.groupGap);
    expectOnScale(keyTop - input.bottom, expected: AppSpacing.groupGap);
    expect(tester.takeException(), isNull);
  });

  testWidgets('G5: continuation scheme card and selected-book bar keep 8/12', (
    tester,
  ) async {
    await pumpHome(tester);

    // Typing a book prefix swaps the scheme for the continuation card: it
    // still sits 8 dp under the input card.
    await tester.tap(find.byKey(const Key('code_key_П')));
    await tester.pump();
    final Rect input = tester.getRect(inputCard());
    final Rect continuation = rectOf(
      tester,
      'book_continuation_scheme_card',
    );
    expectOnScale(continuation.top - input.bottom, expected: AppSpacing.controlGap);

    // Collapsing it back restores the group gap above the keypad.
    await tester.tap(find.byKey(const Key('continuation_scheme_toggle')));
    await tester.pumpAndSettle();
    final Rect collapsed = rectOf(tester, 'book_continuation_scheme_card');
    final double keyTop = keypadTop(tester);
    expectOnScale(keyTop - collapsed.bottom, expected: AppSpacing.groupGap);

    // Confirming the unique book brings the 44 dp chip bar; its rhythm
    // matches the scheme card it replaced.
    await tester.tap(find.byKey(const Key('clear_input_button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('code_key_Ф')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final Rect bar = rectOf(tester, 'selected_book_chip_bar');
    final Rect chapterInput = tester.getRect(inputCard());
    expect(bar.height, 44);
    expectOnScale(bar.top - chapterInput.bottom, expected: AppSpacing.controlGap);
    expectOnScale(keypadTop(tester) - bar.bottom, expected: AppSpacing.groupGap);
    expect(tester.takeException(), isNull);
  });

  testWidgets('G5: tile grid mode keeps the 16/8/12 rhythm to the grid', (
    tester,
  ) async {
    await pumpHome(tester, bookGridInput: true);

    final Rect appBar = tester.getRect(find.byType(AppBar));
    final Rect chips = rectOf(tester, 'recent_chips_fade');
    final Rect input = tester.getRect(inputCard());
    final Rect grid = rectOf(tester, 'book_grid_keypad');

    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
    // Tile grids have no letter-code entry either, so the «Сокращения» button
    // is not shown and the input card keeps its compact 84 dp height.
    expect(find.byKey(const Key('input_codes_button')), findsNothing);
    expect(input.height, 84);
    expect(chips.top - appBar.bottom, greaterThanOrEqualTo(16 - 0.5));
    expect(chips.top, moreOrLessEquals(appBar.bottom + AppSpacing.sectionGap, epsilon: 0.5));
    expectOnScale(input.top - chips.bottom, expected: AppSpacing.controlGap);
    expect(grid.top - input.bottom, greaterThanOrEqualTo(AppSpacing.groupGap - 0.5));
    expect(grid.bottom, moreOrLessEquals(800 - AppSpacing.controlGap, epsilon: 0.5));
    expect(tester.takeException(), isNull);

    // Without recents the input card opens the page on the 16 dp top gutter.
    await pumpHome(
      tester,
      bookGridInput: true,
      recentPassages: const <RecentPassage>[],
    );
    expect(tester.getRect(inputCard()).top, moreOrLessEquals(72, epsilon: 0.5));
    expect(tester.takeException(), isNull);
  });
}
