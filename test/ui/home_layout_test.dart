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
    expect(placeholder.style?.fontSize, theme.textTheme.titleLarge?.fontSize);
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
    expect(value.style?.color, theme.colorScheme.onSurface);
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

    final schemeCard = tester.getRect(
      find.byKey(const Key('abbreviation_scheme_card')),
    );
    final keypadTop = tester
        .getRect(find.byKey(const Key('code_key_А')))
        .top;
    final appBar = tester.getRect(find.byType(AppBar));
    final heroText = tester.getRect(find.byKey(const Key('input_display_text')));

    // No dead middle space: the header group ends right where the keypad
    // starts (only AppSpacing.sm plus the header's 4 dp trailing gap remain).
    expect(keypadTop - schemeCard.bottom, lessThanOrEqualTo(12.5));
    expect(keypadTop - schemeCard.bottom, greaterThanOrEqualTo(8));
    // The free space lives above the hero, not between input and keyboard.
    expect(heroText.top - appBar.bottom, greaterThan(100));
    // The keypad stays anchored to the bottom edge.
    expect(
      tester.getRect(find.byKey(const Key('code_backspace_key'))).bottom,
      closeTo(835 - 8, 1.0),
    );
  });

  testWidgets('D3: scheme is collapsible and live continuations auto-expand', (
    tester,
  ) async {
    await pumpPhone(tester);

    final idle = find.byKey(const Key('abbreviation_scheme_card'));
    expect(idle, findsOneWidget);
    expect(
      find.descendant(of: idle, matching: find.text('Схема ввода сокращений')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: idle, matching: find.text('Матфея')),
      findsNothing,
      reason: 'The idle scheme must start collapsed',
    );
    expect(find.byKey(const Key('scheme_all_books_button')), findsOneWidget);

    // Manual expand shows the branches, collapse hides them again.
    await tester.tap(find.byKey(const Key('scheme_toggle_button')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: idle, matching: find.text('Матфея')),
      findsOneWidget,
    );
    final expandedIdleHeight = tester.getRect(idle).height;

    await tester.tap(find.byKey(const Key('scheme_toggle_button')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: idle, matching: find.text('Матфея')),
      findsNothing,
    );
    final collapsedIdleHeight = tester.getRect(idle).height;
    expect(collapsedIdleHeight, lessThan(expandedIdleHeight));
    expect(collapsedIdleHeight, greaterThanOrEqualTo(48));

    // Typing a prefix switches to the continuation scheme, auto-expanded.
    await tester.tap(find.byKey(const Key('code_key_П')));
    await tester.pump();
    final cont = find.byKey(const Key('book_continuation_scheme_card'));
    expect(cont, findsOneWidget);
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

    // ...and clearing the code returns to the collapsed idle scheme.
    await tester.tap(find.byKey(const Key('clear_input_button')));
    await tester.pump();
    expect(idle, findsOneWidget);
    expect(
      find.descendant(of: idle, matching: find.text('Матфея')),
      findsNothing,
    );
  });

  testWidgets('D3: collapsing the scheme on a small phone keeps it visible', (
    tester,
  ) async {
    // Compact phone: expanding the 10-book continuation list overflows the
    // header scroll area, while the collapsed header fits completely.
    await pumpPhone(tester, size: const Size(360, 640));

    final keypadTop = tester
        .getRect(find.byKey(const Key('code_key_А')))
        .top;
    final idle = tester.getRect(
      find.byKey(const Key('abbreviation_scheme_card')),
    );
    expect(idle.bottom, lessThanOrEqualTo(keypadTop));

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

    // The collapsed scheme header stays readable above the keypad.
    final scheme = tester.getRect(
      find.byKey(const Key('abbreviation_scheme_card')),
    );
    final keypadTop = tester
        .getRect(find.byKey(const Key('code_key_А')))
        .top;
    expect(scheme.bottom, lessThanOrEqualTo(keypadTop + 0.5));
    expect(scheme.height, greaterThanOrEqualTo(48));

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
