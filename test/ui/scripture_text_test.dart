import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/ui/widgets/scripture_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());

  Future<void> pumpScriptureText(
    WidgetTester tester, {
    required String text,
    required ValueChanged<ScriptureReference> onOpenReference,
    String referenceKeyPrefix = 'scripture_reference',
  }) {
    return tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ScriptureText(
              text: text,
              books: books,
              onOpenReference: onOpenReference,
              referenceKeyPrefix: referenceKeyPrefix,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'ScriptureText renders a 48dp link, exposes link semantics and opens it',
    (WidgetTester tester) async {
      final opened = <ScriptureReference>[];

      await pumpScriptureText(
        tester,
        text: 'Утром прочитай MF 6 33.',
        onOpenReference: opened.add,
      );

      expect(
        find.textContaining('Утром прочитай', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Матфея 6:33'), findsOneWidget);
      expect(find.textContaining('MF 6 33', findRichText: true), findsNothing);

      final linkFinder = find.byKey(const Key('scripture_reference_40_6_33_0'));
      expect(linkFinder, findsOneWidget);
      final linkSize = tester.getSize(linkFinder);
      expect(linkSize.width, greaterThanOrEqualTo(48));
      expect(linkSize.height, greaterThanOrEqualTo(48));

      final semantics = tester
          .widgetList<Semantics>(find.byType(Semantics))
          .where(
            (widget) => widget.properties.label == 'Матфея 6:33. Открыть стих',
          )
          .toList();
      expect(semantics, hasLength(1));
      expect(semantics.single.properties.link, isTrue);
      expect(semantics.single.properties.onTap, isNotNull);
      expect(semantics.single.excludeSemantics, isTrue);

      await tester.tap(linkFinder);
      await tester.pump();

      expect(opened, hasLength(1));
      final reference = opened.single;
      expect(reference.book.id, 40);
      expect(reference.chapter, 6);
      expect(reference.verse, 33);
    },
  );

  testWidgets('ScriptureText gives every reference a distinct key', (
    WidgetTester tester,
  ) async {
    final opened = <ScriptureReference>[];

    await pumpScriptureText(
      tester,
      text: 'См. Мф 6:33 и Ин 3:16',
      onOpenReference: opened.add,
      referenceKeyPrefix: 'record_ref_7',
    );

    expect(find.byKey(const Key('record_ref_7_40_6_33_0')), findsOneWidget);
    expect(find.byKey(const Key('record_ref_7_43_3_16_1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('record_ref_7_43_3_16_1')));
    await tester.pump();
    expect(opened.single.book.id, 43);
    expect(opened.single.chapter, 3);
    expect(opened.single.verse, 16);

    await tester.tap(find.byKey(const Key('record_ref_7_40_6_33_0')));
    await tester.pump();
    expect(opened, hasLength(2));
    expect(opened.last.book.id, 40);
  });

  testWidgets('ScriptureText renders plain text without links', (
    WidgetTester tester,
  ) async {
    await pumpScriptureText(
      tester,
      text: 'Обычная запись без ссылок',
      onOpenReference: (_) {},
    );

    expect(
      find.textContaining('Обычная запись без ссылок', findRichText: true),
      findsOneWidget,
    );
    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('ScriptureText renders chapter-only references as links', (
    WidgetTester tester,
  ) async {
    final opened = <ScriptureReference>[];

    await pumpScriptureText(
      tester,
      text: 'Псалом 23',
      onOpenReference: opened.add,
    );

    final linkFinder = find.byKey(const Key('scripture_reference_19_23_0_0'));
    expect(linkFinder, findsOneWidget);
    expect(find.text('Псалмы 23'), findsOneWidget);

    await tester.tap(linkFinder);
    await tester.pump();
    expect(opened.single.book.id, 19);
    expect(opened.single.chapter, 23);
    expect(opened.single.verse, isNull);
  });
}
