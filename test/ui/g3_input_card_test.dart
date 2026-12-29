import 'dart:io';
import 'dart:ui' show BoxHeightStyle;

import 'package:bib_go/domain/book_sections.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const Key _displayKey = Key('input_display_text');
const Key _clearKey = Key('clear_input_button');
const Key _pasteKey = Key('paste_reference_button');
const Key _gridKey = Key('input_mode_toggle_button');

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
    bool bookGridInput = false,
    bool withRecents = true,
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
          recentPassages: withRecents ? _recents : const <RecentPassage>[],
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

  Finder card() => find
      .ancestor(of: find.byKey(_displayKey), matching: find.byType(Card))
      .first;

  /// Line boxes of the input title, one per laid-out line (global-free local
  /// coordinates of the paragraph).
  List<TextBox> titleLineBoxes(WidgetTester tester) {
    final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
      find.byKey(_displayKey),
    );
    final int length = paragraph.text.toPlainText().length;
    return paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: length),
      boxHeightStyle: BoxHeightStyle.max,
    );
  }

  /// Global y of the alphabetic baseline of the first title line.
  double titleBaselineY(WidgetTester tester) {
    final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
      find.byKey(_displayKey),
    );
    final double baseline = paragraph.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    return paragraph.localToGlobal(Offset(0, baseline)).dy;
  }

  /// Global y of the vertical centre of the first title line.
  double titleFirstLineCenterY(WidgetTester tester) {
    final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
      find.byKey(_displayKey),
    );
    final TextBox first = titleLineBoxes(tester).first;
    return paragraph
        .localToGlobal(Offset(0, (first.top + first.bottom) / 2))
        .dy;
  }

  double iconCenterY(WidgetTester tester, Key buttonKey, IconData icon) {
    final Finder iconFinder = find.descendant(
      of: find.byKey(buttonKey),
      matching: find.byIcon(icon),
    );
    expect(iconFinder, findsOneWidget);
    return tester.getCenter(iconFinder).dy;
  }

  Future<void> typeMatthew(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('code_key_Ф')));
    await tester.pump();
  }

  testWidgets('G3: paste and grid actions centre on the «Код книги» line', (
    tester,
  ) async {
    await pumpHome(tester);

    expect(tester.widget<Text>(find.byKey(_displayKey)).data, 'Код книги');

    final double baseline = titleBaselineY(tester);
    final double lineCenter = titleFirstLineCenterY(tester);
    final double pasteCenter = iconCenterY(
      tester,
      _pasteKey,
      Icons.content_paste_go_rounded,
    );
    final double gridCenter = iconCenterY(tester, _gridKey, Icons.apps_rounded);

    // Centred on the title line, not sitting on its baseline.
    expect(pasteCenter, moreOrLessEquals(lineCenter, epsilon: 0.5));
    expect(gridCenter, moreOrLessEquals(lineCenter, epsilon: 0.5));
    expect((lineCenter - baseline).abs(), greaterThan(0.5));

    // The actions stay to the right of the title and keep 48 dp targets.
    final Rect titleRect = tester.getRect(find.byKey(_displayKey));
    final Rect pasteRect = tester.getRect(find.byKey(_pasteKey));
    final Rect gridRect = tester.getRect(find.byKey(_gridKey));
    expect(pasteRect.left, greaterThanOrEqualTo(titleRect.right));
    expect(gridRect.left, greaterThanOrEqualTo(pasteRect.right));
    expect(pasteRect.width, greaterThanOrEqualTo(48));
    expect(pasteRect.height, greaterThanOrEqualTo(48));
    expect(gridRect.width, greaterThanOrEqualTo(48));
    expect(gridRect.height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'G3: clear action replaces idle actions and centres on the line',
    (tester) async {
      await pumpHome(tester);

      await typeMatthew(tester);
      expect(find.byKey(_clearKey), findsOneWidget);
      expect(find.byKey(_pasteKey), findsNothing);
      expect(find.byKey(_gridKey), findsNothing);

      final double baseline = titleBaselineY(tester);
      final double lineCenter = titleFirstLineCenterY(tester);
      final double clearCenter = iconCenterY(
        tester,
        _clearKey,
        Icons.close_rounded,
      );

      expect(clearCenter, moreOrLessEquals(lineCenter, epsilon: 0.5));
      expect((lineCenter - baseline).abs(), greaterThan(0.5));
      final Rect clearRect = tester.getRect(find.byKey(_clearKey));
      expect(clearRect.width, greaterThanOrEqualTo(48));
      expect(clearRect.height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'G3: 360 dp phone at 2x scale wraps the value, clear stays on line 1',
    (tester) async {
      await pumpHome(tester, size: const Size(360, 640), textScale: 2.0);
      expect(tester.takeException(), isNull);

      await typeMatthew(tester);
      expect(tester.takeException(), isNull);

      final Rect titleRect = tester.getRect(find.byKey(_displayKey));
      final Rect cardRect = tester.getRect(card());
      expect(cardRect.left, 16);
      expect(cardRect.right, 344);
      expect(titleRect.height, greaterThan(0));

      // The value wraps to at least two lines, yet the clear action stays
      // centred on the first line instead of floating between the lines.
      expect(titleLineBoxes(tester).length, greaterThanOrEqualTo(2));
      final double lineCenter = titleFirstLineCenterY(tester);
      final double clearCenter = iconCenterY(
        tester,
        _clearKey,
        Icons.close_rounded,
      );
      expect(clearCenter, moreOrLessEquals(lineCenter, epsilon: 0.5));

      final Rect clearRect = tester.getRect(find.byKey(_clearKey));
      expect(clearRect.width, greaterThanOrEqualTo(48));
      expect(clearRect.height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('G3: input card drops its margin and extra vertical padding', (
    tester,
  ) async {
    await pumpHome(tester);

    final Card inputCard = tester.widget<Card>(card());
    expect(inputCard.margin, EdgeInsets.zero);
    final Padding inner = inputCard.child! as Padding;
    expect(
      inner.padding,
      const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.xs,
        AppSpacing.sm,
      ),
    );

    final Rect cardRect = tester.getRect(card());
    final Finder texts = find.descendant(
      of: card(),
      matching: find.byType(Text),
    );
    final List<Element> textElements = texts.evaluate().toList();
    expect(textElements.length, greaterThanOrEqualTo(2));
    final Rect labelRect = tester.getRect(texts.first);
    // G6: the top row hosts the phase label and the 48 dp «Сокращения» text
    // button, so the row is 48 dp tall and the label is centred in it.
    const double topRowHeight = 48;
    expect(
      labelRect.top,
      moreOrLessEquals(
        cardRect.top + AppSpacing.sm + (topRowHeight - labelRect.height) / 2,
        epsilon: 0.5,
      ),
    );

    // Top padding + 48 dp phase/action row + gap + one 48 dp hero line +
    // bottom padding. The 48 dp slots define both row heights, so nothing
    // hangs below them.
    final double expectedHeight =
        AppSpacing.sm + topRowHeight + AppSpacing.xs + 48 + AppSpacing.sm;
    expect(expectedHeight, 116);
    expect(cardRect.height, closeTo(expectedHeight, 0.5));

    final Rect pasteRect = tester.getRect(find.byKey(_pasteKey));
    expect(
      pasteRect.top,
      moreOrLessEquals(
        cardRect.top + AppSpacing.sm + topRowHeight + AppSpacing.xs,
        epsilon: 0.5,
      ),
    );
    expect(
      cardRect.bottom - pasteRect.bottom,
      moreOrLessEquals(AppSpacing.sm, epsilon: 0.5),
    );

    // Regression guard: the card chrome stays 8/4/8 with no Card default
    // margin (the old 4 dp margin + 12/16 dp padding added 20 dp).
    expect(
      cardRect.height,
      closeTo(
        AppSpacing.sm + topRowHeight + AppSpacing.xs + 48 + AppSpacing.sm,
        0.5,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('G3: every home block shares one 16 dp gutter at 360 dp', (
    tester,
  ) async {
    await pumpHome(tester);

    Rect rectOf(String key) => tester.getRect(find.byKey(Key(key)));

    void expectGutter(Rect rect, String name) {
      expect(
        rect.left,
        moreOrLessEquals(AppSpacing.lg, epsilon: 0.5),
        reason: '$name left',
      );
      expect(
        rect.right,
        moreOrLessEquals(360 - AppSpacing.lg, epsilon: 0.5),
        reason: '$name right',
      );
    }

    expectGutter(rectOf('home_last_read_card'), 'last read card');

    final Rect chip = tester.getRect(find.byKey(const Key('recent_chip_0')));
    expect(chip.left, moreOrLessEquals(AppSpacing.lg, epsilon: 0.5));

    expectGutter(tester.getRect(card()), 'input card');
    // G6: no separate scheme card; its entry is the «Сокращения» button inside
    // the input card, inside the same gutter and card padding.
    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
    final Rect codes = tester.getRect(
      find.byKey(const Key('input_codes_button')),
    );
    expect(codes.left, greaterThanOrEqualTo(AppSpacing.lg));
    expect(codes.right, lessThanOrEqualTo(360 - AppSpacing.lg));

    // Keypad: the leftmost key starts on the gutter and the rightmost one
    // ends on it, with every key at least 48 dp wide.
    final List<String> keypadKeys = find
        .byWidgetPredicate(
          (Widget widget) =>
              widget.key is ValueKey<String> &&
              ((widget.key! as ValueKey<String>).value.startsWith(
                    'code_key_',
                  ) ||
                  widget.key == const Key('code_backspace_key')),
        )
        .evaluate()
        .map((Element e) => (e.widget.key! as ValueKey<String>).value)
        .toSet()
        .toList();
    expect(keypadKeys, isNotEmpty);
    double? minLeft;
    double? maxRight;
    for (final String name in keypadKeys) {
      final Rect rect = tester.getRect(find.byKey(Key(name)));
      expect(rect.width, greaterThanOrEqualTo(47.9), reason: name);
      expect(rect.height, greaterThanOrEqualTo(47.9), reason: name);
      minLeft = minLeft == null
          ? rect.left
          : (rect.left < minLeft ? rect.left : minLeft);
      maxRight = maxRight == null
          ? rect.right
          : (rect.right > maxRight ? rect.right : maxRight);
    }
    expect(minLeft!, moreOrLessEquals(AppSpacing.lg, epsilon: 0.5));
    expect(maxRight!, moreOrLessEquals(360 - AppSpacing.lg, epsilon: 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('G3: grid mode shares the same 16 dp gutter at 360 dp', (
    tester,
  ) async {
    await pumpHome(tester, bookGridInput: true);

    final Rect grid = tester.getRect(find.byKey(const Key('book_grid_keypad')));
    expect(grid.left, moreOrLessEquals(AppSpacing.lg, epsilon: 0.5));
    expect(grid.right, moreOrLessEquals(360 - AppSpacing.lg, epsilon: 0.5));

    final Rect inputCard = tester.getRect(card());
    expect(inputCard.left, moreOrLessEquals(AppSpacing.lg, epsilon: 0.5));
    expect(
      inputCard.right,
      moreOrLessEquals(360 - AppSpacing.lg, epsilon: 0.5),
    );

    // The first colour section starts on the same gutter (it has no text
    // label any more) and book tiles never cross the right gutter.
    final Finder firstSection = find.byKey(
      const Key('book_grid_section_pentateuch'),
    );
    expect(firstSection, findsOneWidget);
    final Rect sectionRect = tester.getRect(firstSection);
    expect(sectionRect.left, moreOrLessEquals(AppSpacing.lg, epsilon: 0.5));
    expect(
      find.descendant(
        of: firstSection,
        matching: find.text(BookSection.pentateuch.title),
      ),
      findsNothing,
    );

    final Finder tiles = find.byWidgetPredicate(
      (Widget widget) =>
          widget.key is ValueKey<String> &&
          (widget.key! as ValueKey<String>).value.startsWith('book_grid_tile_'),
    );
    expect(tiles, findsWidgets);
    for (final Element tile in tiles.evaluate()) {
      final Rect rect = tester.getRect(find.byKey(tile.widget.key!));
      expect(rect.left, greaterThanOrEqualTo(AppSpacing.lg - 0.5));
      expect(rect.right, lessThanOrEqualTo(360 - AppSpacing.lg + 0.5));
      expect(rect.width, greaterThanOrEqualTo(48));
      expect(rect.height, greaterThanOrEqualTo(48));
    }

    final Rect firstTile = tester.getRect(
      find.byKey(const Key('book_grid_tile_1')),
    );
    expect(firstTile.left, moreOrLessEquals(AppSpacing.lg, epsilon: 0.5));
    expect(tester.takeException(), isNull);
  });
}
