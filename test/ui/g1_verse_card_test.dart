import 'dart:io';
import 'dart:math' as math;

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/typography.dart';
import 'package:bib_go/ui/widgets/last_read_preview.dart';
import 'package:bib_go/ui/widgets/recent_passages_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const List<RecentPassage> _threeRecents = <RecentPassage>[
  RecentPassage(bookId: 40, chapter: 6, verse: 33, openedAt: 3000),
  RecentPassage(bookId: 19, chapter: 19, verse: 1, openedAt: 2000),
  RecentPassage(bookId: 40, chapter: 5, verse: 3, openedAt: 1000),
];

const String _tinyVerse = 'Молитесь.';
const String _longVerse =
    'Блажен человек, который не ходит на совет нечестивых и не стоит на '
    'пути грешников и не сидит в собрании развратителей, но в законе '
    'Господа воля его, и о законе Его размышляет он день и ночь. '
    'И будет он как дерево, посаженное при потоках вод, которое приносит '
    'плод свой во время свое и лист которого не вянет.';

void main() {
  late List<Book> books;

  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  Future<void> pumpHome(
    WidgetTester tester, {
    Size size = const Size(386, 835),
    List<RecentPassage> recentPassages = _threeRecents,
    String verseText = _longVerse,
    ValueChanged<RecentPassage>? onOpenRecent,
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
        key: UniqueKey(),
        theme: AppTheme.goldLightTheme(),
        home: QuickInputScreen(
          books: books,
          recentPassages: recentPassages,
          loadRecentVerseText: (RecentPassage passage) async => verseText,
          onOpenRecent: onOpenRecent ?? (_) {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  Rect rectOf(WidgetTester tester, String key) =>
      tester.getRect(find.byKey(Key(key)));

  testWidgets('G1: the card is sized to its content with no dead space', (
    tester,
  ) async {
    await pumpHome(tester, verseText: _tinyVerse);
    expect(tester.takeException(), isNull);

    final card = rectOf(tester, 'home_last_read_card');
    final reference = rectOf(tester, 'home_last_read_reference');
    final text = rectOf(tester, 'home_last_read_text');

    // Padding, one reference row (18 dp chevron), gap and the verse itself:
    // the card has exactly the height of its content.
    final rowHeight = math.max(18.0, reference.height);
    final expectedHeight =
        AppSpacing.card.vertical +
        rowHeight +
        AppSpacing.sm +
        text.height;
    expect(card.height, closeTo(expectedHeight, 1.0));
    // The verse ends right above the bottom padding — nothing is centred in
    // a stretched card.
    expect(card.bottom - text.bottom, closeTo(AppSpacing.card.bottom, 1.0));
    expect(text.top - reference.bottom, closeTo(AppSpacing.sm, 1.0));
    expect(card.top, greaterThanOrEqualTo(
      tester.getRect(find.byType(AppBar)).bottom,
    ));
  });

  testWidgets('G1: a long verse is capped at 4 lines with an ellipsis', (
    tester,
  ) async {
    await pumpHome(tester, verseText: _longVerse);
    expect(tester.takeException(), isNull);

    final card = rectOf(tester, 'home_last_read_card');
    final textFinder = find.byKey(const Key('home_last_read_text'));
    final textRect = tester.getRect(textFinder);
    final text = tester.widget<Text>(textFinder);

    expect(text.maxLines, kLastReadPreviewMaxLines);
    expect(text.maxLines, 4);
    expect(text.overflow, TextOverflow.ellipsis);
    // Four lines at 20 px with a 1.5 line height.
    expect(
      textRect.height,
      closeTo(4 * kLastReadPreviewFontSize * kLastReadPreviewLineHeight, 1.5),
    );
    // Card chrome (16 + 18 + 8 + 16) + four lines: never taller.
    expect(card.height, closeTo(AppSpacing.card.vertical + 18 + AppSpacing.sm + 120, 1.5));
    expect(card.height, lessThanOrEqualTo(180));
  });

  testWidgets('G1: a short verse makes a shorter card than a long one', (
    tester,
  ) async {
    await pumpHome(tester, verseText: _tinyVerse);
    final shortHeight = rectOf(tester, 'home_last_read_card').height;

    await pumpHome(tester, verseText: _longVerse);
    final longHeight = rectOf(tester, 'home_last_read_card').height;

    expect(shortHeight, lessThan(longHeight));
    expect(shortHeight, closeTo(AppSpacing.card.vertical + 18 + AppSpacing.sm + 30, 1.5));
  });

  testWidgets('G1: reference is smaller, accent-coloured and has a chevron', (
    tester,
  ) async {
    await pumpHome(tester, verseText: _longVerse);
    final card = find.byKey(const Key('home_last_read_card'));
    final primary = Theme.of(tester.element(card)).colorScheme.primary;

    final reference = tester.widget<Text>(
      find.byKey(const Key('home_last_read_reference')),
    );
    final verse = tester.widget<Text>(
      find.byKey(const Key('home_last_read_text')),
    );
    expect(reference.data, 'Мф 6:33');
    expect(reference.style?.color, primary);
    expect(reference.style?.fontWeight, FontWeight.w600);
    expect(reference.style?.fontSize, AppTypography.labelMedium.fontSize);
    expect(reference.style!.fontSize, lessThan(verse.style!.fontSize!));

    final chevronFinder = find.descendant(
      of: card,
      matching: find.byIcon(Icons.chevron_right_rounded),
    );
    expect(chevronFinder, findsOneWidget);
    final chevron = tester.widget<Icon>(chevronFinder);
    expect(chevron.color, primary);
    expect(chevron.size, 18);
  });

  testWidgets('G1: mobile home has no «Последнее» duplicate, only older chips', (
    tester,
  ) async {
    RecentPassage? opened;
    await pumpHome(
      tester,
      recentPassages: _threeRecents,
      onOpenRecent: (RecentPassage passage) => opened = passage,
    );
    expect(tester.takeException(), isNull);

    // The last-read card carries the newest passage; the old accent
    // «Последнее» button is gone from the mobile home.
    expect(find.byKey(const Key('last_opened_button')), findsNothing);
    expect(find.textContaining('Последнее'), findsNothing);
    expect(find.byKey(const Key('recent_chips_fade')), findsOneWidget);

    // Only the two older places remain as chips (newest one is skipped).
    expect(find.byKey(const Key('recent_chip_0')), findsOneWidget);
    expect(find.byKey(const Key('recent_chip_1')), findsOneWidget);
    expect(find.byKey(const Key('recent_chip_2')), findsNothing);
    expect(find.text('Пс 19:1'), findsOneWidget);
    expect(find.text('Мф 5:3'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home_last_read_card')));
    await tester.pump();
    expect(opened, _threeRecents[0]);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('home_last_read_reference')))
          .data,
      'Мф 6:33',
    );

    await tester.tap(find.byKey(const Key('recent_chip_0')));
    await tester.pump();
    expect(opened, _threeRecents[1]);

    await tester.tap(find.byKey(const Key('recent_chip_1')));
    await tester.pump();
    expect(opened, _threeRecents[2]);
  });

  testWidgets('G1: a single recent passage renders no recent row on mobile', (
    tester,
  ) async {
    await pumpHome(
      tester,
      recentPassages: const <RecentPassage>[
        RecentPassage(bookId: 40, chapter: 6, verse: 33, openedAt: 1),
      ],
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('home_last_read_card')), findsOneWidget);
    expect(find.byType(RecentPassagesBar), findsNothing);
    expect(find.byKey(const Key('last_opened_button')), findsNothing);
    expect(find.byKey(const Key('recent_chips_fade')), findsNothing);
  });

  testWidgets('G1: standalone bar with showLatest false skips the newest', (
    tester,
  ) async {
    Future<void> pumpBar(List<RecentPassage> passages) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 360,
              child: RecentPassagesBar(
                recentPassages: passages,
                formatLabel: (RecentPassage passage) =>
                    'Мф ${passage.chapter}:${passage.verse}',
                onOpenRecent: (_) {},
                showLatest: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    await pumpBar(_threeRecents);
    expect(find.byKey(const Key('last_opened_button')), findsNothing);
    expect(find.byKey(const Key('recent_chip_0')), findsOneWidget);
    expect(find.byKey(const Key('recent_chip_1')), findsOneWidget);
    expect(find.byKey(const Key('recent_chip_2')), findsNothing);
    // Chip numbering starts at the second-newest passage.
    expect(
      tester.widget<OutlinedButton>(find.byKey(const Key('recent_chip_0'))).child,
      isA<Text>().having((Text t) => t.data, 'data', 'Мф 19:1'),
    );

    // With no older passage the bar collapses to nothing.
    await pumpBar(_threeRecents.take(1).toList());
    expect(find.byKey(const Key('last_opened_button')), findsNothing);
    expect(find.byKey(const Key('recent_chips_fade')), findsNothing);
    expect(find.byKey(const Key('recent_chips_list')), findsNothing);
  });

  testWidgets('G1: 360 dp at text scale 2.0 keeps the card content-sized', (
    tester,
  ) async {
    await pumpHome(
      tester,
      size: const Size(360, 800),
      textScale: 2.0,
      verseText: _longVerse,
    );
    expect(tester.takeException(), isNull);

    final appBar = tester.getRect(find.byType(AppBar));
    final card = rectOf(tester, 'home_last_read_card');
    final chipsTop = rectOf(tester, 'recent_chips_fade').top;
    final textFinder = find.byKey(const Key('home_last_read_text'));
    final text = tester.widget<Text>(textFinder);

    expect(text.maxLines, inInclusiveRange(1, kLastReadPreviewMaxLines));
    expect(text.overflow, TextOverflow.ellipsis);
    expect(card.top, greaterThanOrEqualTo(appBar.bottom));
    expect(card.bottom, lessThanOrEqualTo(chipsTop - 12));
    // Still no dead space at 2x: content height, not the free area.
    final textHeight = tester.getSize(textFinder).height;
    final referenceHeight = math.max(
      18.0,
      tester.getSize(find.byKey(const Key('home_last_read_reference'))).height,
    );
    expect(textHeight, lessThanOrEqualTo(4 * 30 * 2 + 1.5));
    expect(
      card.height,
      closeTo(
        AppSpacing.card.vertical + referenceHeight + AppSpacing.sm + textHeight,
        1.5,
      ),
    );
    expect(find.byKey(const Key('last_opened_button')), findsNothing);
  });

  testWidgets('G1: 360 dp at text scale 2.0 on a short phone never overflows', (
    tester,
  ) async {
    await pumpHome(
      tester,
      size: const Size(360, 640),
      textScale: 2.0,
      verseText: _longVerse,
    );
    expect(tester.takeException(), isNull);
    final input = rectOf(tester, 'input_display_text');
    final keypadTop = rectOf(tester, 'code_key_А').top;
    expect(input.bottom, lessThanOrEqualTo(keypadTop));
  });
}
