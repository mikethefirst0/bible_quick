import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/widgets/key_style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<Book> books;
  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  test('Russian quick-input codes requested for 1.3.3 are in the catalog', () {
    final codes = <int, String>{for (final b in books) b.id: b.code};
    expect(codes[3], 'ЛЕ'); // Левит
    expect(codes[7], 'СУ'); // Судьи
    expect(codes[8], 'РУ'); // Руфь
    expect(codes[27], 'ДА'); // Даниил
    expect(codes[33], 'МИ'); // Михей
    expect(codes[36], 'СО'); // Софония
    expect(codes[42], 'ЛУ'); // Луки
    expect(codes[45], 'РИ'); // Римлянам
    expect(codes.values.toSet().length, 66, reason: 'codes stay unique');
  });

  // 1280x2772 px at 531 dpi with the system font scale 1.25.
  Future<void> pumpOnPhone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(386, 835);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = const FakeViewPadding(top: 34, bottom: 20);
    tester.platformDispatcher.textScaleFactorTestValue = 1.25;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(MaterialApp(home: QuickInputScreen(books: books)));
    await tester.pump();
  }

  testWidgets(
    'letter keypad is four full rows with digits then backspace last',
    (tester) async {
      await pumpOnPhone(tester);
      final keyA = tester.getRect(find.byKey(const Key('code_key_А')));
      final backspace = tester.getRect(
        find.byKey(const Key('code_backspace_key')),
      );
      final one = tester.getRect(find.byKey(const Key('code_key_1')));
      final three = tester.getRect(find.byKey(const Key('code_key_3')));

      // Digits and backspace share the last (fourth) row; backspace is the
      // rightmost key.
      expect(one.top, backspace.top);
      expect(three.top, backspace.top);
      expect(three.right, greaterThan(one.right));
      expect(backspace.left, greaterThan(three.left));
      // Exactly four rows of larger keys (56 dp tall).
      expect(keyA.height, 56);
      expect(
        backspace.top - keyA.top,
        closeTo(3 * keyA.height + 3 * AppKeyStyle.gap, 0.01),
      );
      expect(AppKeyStyle.gap, 8);
    },
  );

  for (final first in const <String>['И', '1', '2']) {
    testWidgets('continuations for «$first» are fully visible above the keys', (
      tester,
    ) async {
      await pumpOnPhone(tester);
      final keyA = find.byKey(const Key('code_key_А'));
      final before = tester.getRect(keyA);

      await tester.tap(find.byKey(Key('code_key_$first')));
      await tester.pump();

      final card = tester.getRect(
        find.byKey(const Key('book_continuation_scheme_card')),
      );
      final after = tester.getRect(keyA);
      expect(card.bottom, lessThanOrEqualTo(after.top));
      // First letters keep their places: the keypad does not jump or grow.
      expect(after, before);
      expect(
        tester.getRect(find.byKey(const Key('code_backspace_key'))).bottom,
        lessThanOrEqualTo(835 - 20),
      );
    });
  }
}
