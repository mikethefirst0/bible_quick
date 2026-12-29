import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<Book> books;

  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  Future<void> pumpPhone(
    WidgetTester tester, {
    Size size = const Size(386, 835),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: QuickInputScreen(books: books)));
    await tester.pump();
    // Let the staggered entrance settle so geometry is measured at rest.
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('D3: real input value is the hero, placeholder stays muted', (
    tester,
  ) async {
    await pumpPhone(tester);

    final displayFinder = find.byKey(const Key('input_display_text'));
    final theme = Theme.of(tester.element(displayFinder));
    final placeholder = tester.widget<Text>(displayFinder);

    expect(placeholder.data, 'Код книги');
    expect(placeholder.style?.fontSize, theme.textTheme.titleMedium?.fontSize);
    expect(placeholder.style?.fontWeight, FontWeight.w500);
    expect(placeholder.style?.color, theme.colorScheme.onSurfaceVariant);

    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('code_key_Ф')));
    await tester.pump();

    final value = tester.widget<Text>(displayFinder);
    expect(value.data!.toLowerCase(), 'матфея');
    expect(value.style?.fontSize, theme.textTheme.displaySmall?.fontSize);
    expect(value.style?.fontWeight, FontWeight.w700);
    expect(value.style?.color, theme.colorScheme.primary);
    expect(
      value.style!.fontSize!,
      greaterThan(placeholder.style!.fontSize!),
      reason: 'A typed reference must outrank the placeholder',
    );
    expect(
      value.style!.fontWeight!.value,
      greaterThan(placeholder.style!.fontWeight!.value),
    );
    expect(
      value.style!.fontFeatures,
      contains(const FontFeature.tabularFigures()),
    );
  });

  testWidgets('D3: header sits directly above the keypad on tall phones', (
    tester,
  ) async {
    await pumpPhone(tester, size: const Size(386, 835));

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
    final appBar = tester.getRect(find.byType(AppBar));
    final heroText = tester.getRect(find.byKey(const Key('input_display_text')));

    // No dead middle space and no permanent scheme row (G6): the input card
    // ends right above the keypad, separated only by the 12 dp group gap.
    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
    expect(keypadTop - inputCard.bottom, lessThanOrEqualTo(12.5));
    expect(keypadTop - inputCard.bottom, greaterThanOrEqualTo(8));
    // The free space lives above the hero, not between input and keyboard.
    expect(heroText.top - appBar.bottom, greaterThan(100));
    // The keypad stays anchored to the bottom edge.
    expect(
      tester.getRect(find.byKey(const Key('code_backspace_key'))).bottom,
      closeTo(835 - 8, 1.0),
    );
  });

  testWidgets('G6: idle scheme row is gone; codes button and live continuations', (
    tester,
  ) async {
    await pumpPhone(tester);

    // The permanent idle «Схема ввода сокращений» row is gone. Its entry is
    // the small «Сокращения» text button inside the input card.
    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
    expect(find.text('Схема ввода сокращений'), findsNothing);
    expect(find.byKey(const Key('scheme_toggle_button')), findsNothing);
    expect(find.byKey(const Key('scheme_all_books_button')), findsNothing);
    final codesButton = find.byKey(const Key('input_codes_button'));
    expect(codesButton, findsOneWidget);
    expect(
      find.descendant(of: codesButton, matching: find.text('Сокращения')),
      findsOneWidget,
    );
    expect(tester.getRect(codesButton).height, greaterThanOrEqualTo(48));

    // The button opens the full abbreviations sheet.
    await tester.tap(codesButton);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('book_codes_list')), findsOneWidget);
    await tester.tap(find.byKey(const Key('close_codes_sheet_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('book_codes_list')), findsNothing);

    // Typing a prefix brings the live continuation scheme, auto-expanded, and
    // takes the codes entry button away.
    await tester.tap(find.byKey(const Key('code_key_П')));
    await tester.pump();
    final cont = find.byKey(const Key('book_continuation_scheme_card'));
    expect(cont, findsOneWidget);
    expect(find.byKey(const Key('input_codes_button')), findsNothing);
    expect(
      find.descendant(of: cont, matching: find.text('Псалмы')),
      findsOneWidget,
    );
    final expandedContHeight = tester.getRect(cont).height;

    // Manual collapse keeps the header and lets the user bring the body back.
    await tester.tap(find.byKey(const Key('continuation_scheme_toggle')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: cont, matching: find.text('Псалмы')),
      findsNothing,
    );
    expect(tester.getRect(cont).height, lessThan(expandedContHeight));
    expect(
      find.descendant(of: cont, matching: find.textContaining('Продолжения')),
      findsOneWidget,
    );

    // The manual collapse survives further letters within the same code...
    await tester.tap(find.byKey(const Key('code_key_С')));
    await tester.pump();
    expect(
      find.descendant(of: cont, matching: find.text('Псалмы')),
      findsNothing,
    );

    // ...and clearing the code returns to idle: no scheme row, the button is
    // back inside the input card.
    await tester.tap(find.byKey(const Key('clear_input_button')));
    await tester.pump();
    expect(find.byKey(const Key('book_continuation_scheme_card')), findsNothing);
    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
    expect(codesButton, findsOneWidget);
  });

  testWidgets('G6: collapsing the continuation on a small phone keeps it visible', (
    tester,
  ) async {
    // Compact phone: expanding the 10-book continuation list overflows the
    // header scroll area, while the collapsed header fits completely. The idle
    // input card (with the «Сокращения» button inside it) always fits above
    // the keypad — there is no scheme row in between (G6).
    await pumpPhone(tester, size: const Size(360, 640));

    final keypadTop = tester
        .getRect(find.byKey(const Key('code_key_А')))
        .top;
    final inputCard = tester.getRect(
      find
          .ancestor(
            of: find.byKey(const Key('input_display_text')),
            matching: find.byType(Card),
          )
          .first,
    );
    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
    expect(inputCard.bottom, lessThanOrEqualTo(keypadTop));

    await tester.tap(find.byKey(const Key('code_key_И')));
    await tester.pump();
    final expanded = tester.getRect(
      find.byKey(const Key('book_continuation_scheme_card')),
    );

    await tester.tap(find.byKey(const Key('continuation_scheme_toggle')));
    await tester.pumpAndSettle();
    final collapsed = tester.getRect(
      find.byKey(const Key('book_continuation_scheme_card')),
    );
    expect(collapsed.height, lessThan(expanded.height));
    expect(collapsed.bottom, lessThanOrEqualTo(keypadTop));
    expect(collapsed.height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('D3: 360 dp phone at 2x text scale renders without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await tester.pumpWidget(MaterialApp(home: QuickInputScreen(books: books)));
    await tester.pump();
    expect(tester.takeException(), isNull);

    // The input card stays readable above the keypad; the «Сокращения» button
    // lives inside the card and there is no separate scheme row (G6).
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
    expect(find.byKey(const Key('abbreviation_scheme_card')), findsNothing);
    expect(inputCard.bottom, lessThanOrEqualTo(keypadTop + 0.5));
    expect(inputCard.height, greaterThanOrEqualTo(48));
    final codes = tester.getRect(find.byKey(const Key('input_codes_button')));
    expect(codes.height, greaterThanOrEqualTo(48));
    expect(codes.bottom, lessThanOrEqualTo(inputCard.bottom + 0.5));

    // Typing a real reference keeps the hero text on screen without overflow.
    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    expect(tester.takeException(), isNull);
    final display = tester.getRect(find.byKey(const Key('input_display_text')));
    expect(display.width, greaterThan(0));
    expect(display.height, greaterThan(0));
    expect(display.bottom, lessThanOrEqualTo(keypadTop + 0.5));

    await tester.tap(find.byKey(const Key('continuation_scheme_toggle')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
