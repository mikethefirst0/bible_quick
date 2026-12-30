import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/ui/widgets/record_formatted_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());

  TextStyle? styleOfSpan(WidgetTester tester, String text) {
    TextStyle? found;
    void visit(InlineSpan span, TextStyle? inherited) {
      if (span is TextSpan) {
        final style = inherited?.merge(span.style) ?? span.style;
        if (span.text == text) {
          found ??= style;
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          visit(child, style);
        }
      }
    }

    for (final widget in tester.widgetList<Text>(find.byType(Text))) {
      final span = widget.textSpan;
      if (span != null) {
        visit(span, widget.style);
      }
    }
    return found;
  }

  testWidgets(
    'RecordFormattedText renders headings, inline styles, lists and links',
    (WidgetTester tester) async {
      ScriptureReference? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: RecordFormattedText(
                text:
                    '# Заголовок\n**Жирный** и *курсив*\n'
                    '- пункт MF 6 33\n1. первый',
                books: books,
                onOpenReference: (reference) => opened = reference,
                referenceKeyPrefix: 'record_ref_1',
              ),
            ),
          ),
        ),
      );

      expect(find.textContaining('Заголовок', findRichText: true), findsOne);
      expect(styleOfSpan(tester, 'Жирный')?.fontWeight, FontWeight.w700);
      expect(styleOfSpan(tester, 'курсив')?.fontStyle, FontStyle.italic);
      expect(find.text('•'), findsOneWidget);
      expect(find.text('1.'), findsOneWidget);

      final link = find.byKey(const Key('record_ref_1_40_6_33_0'));
      expect(link, findsOneWidget);
      expect(find.text('Матфея 6:33'), findsOneWidget);
      final size = tester.getSize(link);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));

      await tester.tap(link);
      await tester.pump();
      expect(opened, isNotNull);
      expect(opened!.book.id, 40);
      expect(opened!.chapter, 6);
      expect(opened!.verse, 33);
    },
  );

  testWidgets(
    'RecordFormattedText highlights matches across markup and live links',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: RecordFormattedText(
                text:
                    '**Утреннее яблоко** и *яблочный* план\n'
                    '- яблоко\n'
                    '1. Матфея 6:33',
                books: books,
                highlightQuery: 'ябл матфе',
                referenceKeyPrefix: 'record_ref_1',
                onOpenReference: (_) {},
              ),
            ),
          ),
        ),
      );

      final scheme = Theme.of(
        tester.element(find.byType(RecordFormattedText)),
      ).colorScheme;
      final apple = styleOfSpan(tester, 'яблоко');
      expect(apple?.backgroundColor, scheme.primaryContainer);
      expect(apple?.color, scheme.onPrimaryContainer);
      expect(apple?.fontWeight, FontWeight.w700);

      final adjective = styleOfSpan(tester, 'яблочный');
      expect(adjective?.backgroundColor, scheme.primaryContainer);
      expect(adjective?.fontStyle, FontStyle.italic);

      final plain = styleOfSpan(tester, 'Утреннее ');
      expect(plain?.backgroundColor, isNull);
      expect(plain?.fontWeight, FontWeight.w700);

      expect(
        find.byKey(const Key('record_ref_1_40_6_33_0')),
        findsOneWidget,
      );
      final linkText = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const Key('record_ref_1_40_6_33_0')),
          matching: find.text('Матфея 6:33'),
        ),
      );
      expect(linkText.style?.backgroundColor, scheme.primaryContainer);
      expect(linkText.style?.color, scheme.onPrimaryContainer);
      expect(linkText.style?.decoration, TextDecoration.underline);
    },
  );

  testWidgets('RecordFormattedText preview renders references as plain text', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: RecordFormattedText(
            text: '**Жирный** MF 6 33',
            books: books,
            interactiveLinks: false,
            onOpenReference: (_) {},
          ),
        ),
      ),
    );

    expect(find.byKey(const Key('scripture_reference_40_6_33_0')), findsNothing);
    expect(find.text('Жирный Матфея 6:33'), findsOneWidget);
  });
}
