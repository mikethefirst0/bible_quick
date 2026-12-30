import 'dart:io';

import 'package:bib_go/domain/book_sections.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/book_section_tone.dart';
import 'package:bib_go/ui/widgets/book_grid_keypad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<Book> allBooks;

  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  Future<void> pumpGrid(
    WidgetTester tester, {
    required Size size,
    List<Book>? books,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.goldLightTheme(),
        home: MediaQuery(
          data: MediaQueryData(size: size),
          child: Scaffold(
            body: BookGridKeypad(
              books: books ?? allBooks,
              onBookSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Rect tileRect(WidgetTester tester, int bookId) =>
      tester.getRect(find.byKey(Key('book_grid_tile_$bookId')));

  void expectSameRow(Rect a, Rect b, String reason) {
    expect((a.top - b.top).abs(), lessThan(0.01), reason: reason);
  }

  void expectExtraGap(Rect before, Rect after, String reason) {
    expect(
      after.left - before.right,
      greaterThan(5),
      reason: '$reason keeps a small extra gap before the merged tile',
    );
  }

  void expectNoLoneGeneralRow(WidgetTester tester, String widthLabel) {
    final rows = <int, List<int>>{};
    for (var id = 59; id <= 66; id++) {
      final top = tileRect(tester, id).top.round();
      rows.putIfAbsent(top, () => <int>[]).add(id);
    }
    for (final entry in rows.entries) {
      expect(
        entry.value.length,
        greaterThanOrEqualTo(2),
        reason: '$widthLabel: row ${entry.value} must not be alone',
      );
    }
  }

  testWidgets('360 dp: Acts follows John and Revelation shares the last row', (
    tester,
  ) async {
    await pumpGrid(tester, size: const Size(360, 800));
    expect(tester.takeException(), isNull);

    final john = tileRect(tester, 43);
    final acts = tileRect(tester, 44);
    final matthew = tileRect(tester, 40);
    expectSameRow(acts, john, 'Acts stays on the Gospels row');
    expectSameRow(acts, matthew, 'Acts shares the whole Gospels row');
    expectExtraGap(john, acts, 'Acts after John');

    final jude = tileRect(tester, 65);
    final revelation = tileRect(tester, 66);
    expectSameRow(revelation, jude, 'Revelation is not alone on a row');
    expectExtraGap(jude, revelation, 'Revelation after Jude');
    expectNoLoneGeneralRow(tester, '360 dp');

    final scheme = AppTheme.goldLightTheme().colorScheme;
    final tile44 = tester.widget<Material>(
      find.byKey(const Key('book_grid_tile_44')),
    );
    expect(
      tile44.color,
      BookSectionTone.fromScheme(scheme, BookSection.acts).container,
      reason: 'Acts keeps its History colour',
    );
    final tile66 = tester.widget<Material>(
      find.byKey(const Key('book_grid_tile_66')),
    );
    expect(
      tile66.color,
      BookSectionTone.fromScheme(scheme, BookSection.revelation).container,
      reason: 'Revelation keeps its own colour',
    );
  });

  testWidgets('tablet width: merged books stay at the end of their blocks', (
    tester,
  ) async {
    await pumpGrid(tester, size: const Size(800, 1200));
    expect(tester.takeException(), isNull);

    final john = tileRect(tester, 43);
    final acts = tileRect(tester, 44);
    expectSameRow(acts, john, 'tablet: Acts stays on the Gospels row');
    expectExtraGap(john, acts, 'tablet: Acts after John');
    for (var id = 40; id <= 44; id++) {
      expectSameRow(
        tileRect(tester, id),
        john,
        'tablet: book $id shares the Gospels row',
      );
    }

    final jude = tileRect(tester, 65);
    final revelation = tileRect(tester, 66);
    expectSameRow(
      revelation,
      jude,
      'tablet: Revelation shares the last General letters row',
    );
    expectExtraGap(jude, revelation, 'tablet: Revelation after Jude');
    expectNoLoneGeneralRow(tester, 'tablet');
  });

  testWidgets('412 dp: a full row reflows so Revelation is not left alone', (
    tester,
  ) async {
    await pumpGrid(tester, size: const Size(412, 915));
    expect(tester.takeException(), isNull);

    expect(tileRect(tester, 1).bottom, lessThanOrEqualTo(915));
    expect(tileRect(tester, 66).bottom, lessThanOrEqualTo(915));
    expectSameRow(
      tileRect(tester, 66),
      tileRect(tester, 65),
      '412 dp: Revelation is pulled together with Jude',
    );
    expectNoLoneGeneralRow(tester, '412 dp');
  });

  testWidgets('any one-book section joins the previous flow, not a lone row', (
    tester,
  ) async {
    final sparse = allBooks
        .where(
          (book) =>
              BookSection.of(book.id) != BookSection.poetry || book.id == 18,
        )
        .toList(growable: false);
    await pumpGrid(tester, size: const Size(360, 800), books: sparse);
    expect(tester.takeException(), isNull);

    expect(find.byKey(const Key('book_grid_section_poetry')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('book_grid_section_history')),
        matching: find.byKey(const Key('book_grid_section_poetry')),
      ),
      findsOneWidget,
      reason: 'single-book Poetry joins the History flow',
    );
    final previous = tileRect(tester, 17);
    final poetry = tileRect(tester, 18);
    expectSameRow(poetry, previous, 'Poetry is not alone on a row');
    expectExtraGap(previous, poetry, 'Poetry after History');

    final scheme = AppTheme.goldLightTheme().colorScheme;
    final tile18 = tester.widget<Material>(
      find.byKey(const Key('book_grid_tile_18')),
    );
    expect(
      tile18.color,
      BookSectionTone.fromScheme(scheme, BookSection.poetry).container,
      reason: 'Poetry keeps its own colour',
    );
  });
}
