import 'dart:async';
import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/typography.dart';
import 'package:bib_go/ui/widgets/last_read_preview.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const List<RecentPassage> _recent = <RecentPassage>[
  RecentPassage(bookId: 40, chapter: 6, verse: 33, openedAt: 2000),
  RecentPassage(bookId: 19, chapter: 19, verse: 1, openedAt: 1000),
];

const String _verseText =
    'Кто ищет мудрости, тот находит её в тишине и внимательном чтении.';

void main() {
  late List<Book> books;

  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  Future<void> pumpHome(
    WidgetTester tester, {
    Size size = const Size(386, 835),
    List<RecentPassage> recentPassages = _recent,
    Future<String?> Function(RecentPassage passage)? loadRecentVerseText,
    ValueChanged<RecentPassage>? onOpenRecent,
    bool collectingVerseList = false,
    double textScale = 1.0,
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
        home: QuickInputScreen(
          books: books,
          recentPassages: recentPassages,
          loadRecentVerseText: loadRecentVerseText,
          onOpenRecent: onOpenRecent,
          collectingVerseList: collectingVerseList,
        ),
      ),
    );
    await tester.pump();
    // Let the staggered entrance settle, then flush the async verse lookup.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    await tester.pump();
  }

  testWidgets('E1: last-read card shows reference, serif text and opens', (
    tester,
  ) async {
    RecentPassage? opened;
    await pumpHome(
      tester,
      loadRecentVerseText: (RecentPassage passage) async => _verseText,
      onOpenRecent: (RecentPassage passage) => opened = passage,
    );

    final card = find.byKey(const Key('home_last_read_card'));
    expect(card, findsOneWidget);
    expect(find.byKey(const Key('home_preview_hint')), findsNothing);
    // Content-sized card: tall enough for the text, never stretched to the
    // free area above the keypad (at most chrome + 4 verse lines).
    final cardHeight = tester.getRect(card).height;
    expect(cardHeight, greaterThanOrEqualTo(132));
    expect(cardHeight, lessThanOrEqualTo(180));

    final reference = tester.widget<Text>(
      find.byKey(const Key('home_last_read_reference')),
    );
    expect(reference.data, 'Мф 6:33');
    await tester.pump();
    final primary = Theme.of(tester.element(card)).colorScheme.primary;
    expect(reference.style?.color, primary);
    expect(reference.style?.fontWeight, FontWeight.w600);
    expect(reference.style?.fontSize, AppTypography.labelMedium.fontSize);

    final text = tester.widget<Text>(
      find.byKey(const Key('home_last_read_text')),
    );
    expect(text.data, _verseText);
    expect(text.maxLines, kLastReadPreviewMaxLines);
    expect(text.maxLines, 4);
    expect(text.overflow, TextOverflow.ellipsis);
    expect(text.style?.fontFamily, AppTypography.serifFamily);
    expect(tester.takeException(), isNull);

    await tester.tap(card);
    await tester.pump();
    expect(opened?.bookId, 40);
    expect(opened?.verse, 33);
  });

  testWidgets('E1: empty home shows the calm hint instead of a blank top', (
    tester,
  ) async {
    await pumpHome(tester, recentPassages: const <RecentPassage>[]);

    final hint = find.byKey(const Key('home_preview_hint'));
    expect(hint, findsOneWidget);
    expect(find.byKey(const Key('home_last_read_card')), findsNothing);
    expect(
      tester.widget<Text>(hint).data,
      LastReadHint.defaultText,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('E1: missing verse text falls back to the hint', (
    tester,
  ) async {
    await pumpHome(
      tester,
      loadRecentVerseText: (RecentPassage passage) async => null,
    );

    expect(find.byKey(const Key('home_last_read_card')), findsNothing);
    expect(find.byKey(const Key('home_preview_hint')), findsOneWidget);
  });

  testWidgets('E1: no hint flash while the verse text is loading', (
    tester,
  ) async {
    final completer = Completer<String?>();
    await pumpHome(
      tester,
      loadRecentVerseText: (RecentPassage passage) => completer.future,
    );

    expect(find.byKey(const Key('home_last_read_card')), findsNothing);
    expect(find.byKey(const Key('home_preview_hint')), findsNothing);

    completer.complete(_verseText);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('home_last_read_card')), findsOneWidget);
  });

  testWidgets('E1: preview hides as soon as the user starts typing', (
    tester,
  ) async {
    await pumpHome(
      tester,
      loadRecentVerseText: (RecentPassage passage) async => _verseText,
    );
    expect(find.byKey(const Key('home_last_read_card')), findsOneWidget);

    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byKey(const Key('home_last_read_card')), findsNothing);
    expect(find.byKey(const Key('home_preview_hint')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('E1: preview hides while collecting a verse list', (
    tester,
  ) async {
    await pumpHome(
      tester,
      loadRecentVerseText: (RecentPassage passage) async => _verseText,
      collectingVerseList: true,
    );

    expect(find.byKey(const Key('home_last_read_card')), findsNothing);
    expect(find.byKey(const Key('home_preview_hint')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('E1: content-sized card and pinned header across 360-900 dp heights', (
    tester,
  ) async {
    final cardHeights = <double>[];
    for (final Size size in const <Size>[
      Size(360, 640),
      Size(360, 800),
      Size(360, 900),
      Size(393, 851),
      Size(412, 915),
    ]) {
      await pumpHome(
        tester,
        size: size,
        loadRecentVerseText: (RecentPassage passage) async => _verseText,
      );
      expect(tester.takeException(), isNull, reason: '$size');

      final appBar = tester.getRect(find.byType(AppBar));
      final inputCard = tester.getRect(
        find
            .ancestor(
              of: find.byKey(const Key('input_display_text')),
              matching: find.byType(Card),
            )
            .first,
      );
      final keypadTop = tester
          .getRect(find.byKey(const Key('code_key_А')))
          .top;
      final input = tester.getRect(
        find.byKey(const Key('input_display_text')),
      );

      // Header group stays pinned above the keypad at every height: the input
      // card ends 12 dp above the keypad, with no idle scheme row in between
      // since G6.
      expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
      expect(keypadTop - inputCard.bottom, inInclusiveRange(8, 12.5));
      expect(inputCard.bottom, lessThanOrEqualTo(keypadTop));

      final card = find.byKey(const Key('home_last_read_card'));
      if (size.height >= 800) {
        expect(card, findsOneWidget, reason: '$size');
        final cardRect = tester.getRect(card);
        // Card hugs the block below it and is never clipped.
        expect(cardRect.top, greaterThanOrEqualTo(appBar.bottom));
        expect(cardRect.bottom, lessThan(input.top));
        // Content-sized: at most card chrome plus four verse lines, so no
        // dead space inside the card and no gap above the header group.
        expect(cardRect.height, lessThanOrEqualTo(180), reason: '$size');
        final chipsTop = tester
            .getRect(find.byKey(const Key('recent_chips_fade')))
            .top;
        expect(chipsTop - cardRect.bottom, inInclusiveRange(12, 20),
            reason: '$size');
        if (size.width == 360) {
          cardHeights.add(cardRect.height);
        }
      } else {
        // 360x640 leaves only ~116 dp above the header budget — below the
        // 132 dp minimum card height — so the card is hidden and the input
        // keeps priority.
        expect(card, findsNothing, reason: '$size');
        expect(input.bottom, lessThanOrEqualTo(keypadTop));
      }
    }
    // The same width at 800 and 900 dp keeps the same content height.
    expect(cardHeights, hasLength(2));
    expect(cardHeights[0], cardHeights[1]);
  });

  testWidgets('E1: 360 dp at 2x text scale renders the card without overflow', (
    tester,
  ) async {
    await pumpHome(
      tester,
      size: const Size(360, 800),
      textScale: 2.0,
      loadRecentVerseText: (RecentPassage passage) async => _verseText,
    );
    expect(tester.takeException(), isNull);

    await pumpHome(
      tester,
      size: const Size(360, 640),
      textScale: 2.0,
      loadRecentVerseText: (RecentPassage passage) async => _verseText,
    );
    expect(tester.takeException(), isNull);
  });
}
