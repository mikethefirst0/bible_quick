import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  late List<Book> allBooks;
  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  void setClipboard(WidgetTester tester, String? text) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' && text != null
          ? <String, dynamic>{'text': text}
          : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
  }

  testWidgets('paste button opens the reference found in the clipboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    setClipboard(tester, 'Посмотри 1 Коринфянам 13:4-7, очень к месту');
    final opened = <ScriptureReference>[];
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(books: allBooks, onOpenReference: opened.add),
      ),
    );
    await tester.tap(find.byKey(const Key('paste_reference_button')));
    await tester.pumpAndSettle();
    expect(opened.single.book.id, 46);
    expect(opened.single.chapter, 13);
    expect(opened.single.verse, 4);
    expect(opened.single.endVerse, 7);
  });

  testWidgets('clipboard without a reference only shows a message', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    setClipboard(tester, 'Купить хлеб в 18:30');
    final opened = <ScriptureReference>[];
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(books: allBooks, onOpenReference: opened.add),
      ),
    );
    await tester.tap(find.byKey(const Key('paste_reference_button')));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    expect(find.text('В буфере обмена нет ссылки на стих'), findsOneWidget);
  });

  testWidgets('the paste button gives way to «очистить» while typing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(books: allBooks, onOpenReference: (_) {}),
      ),
    );
    expect(find.byKey(const Key('paste_reference_button')), findsOneWidget);
    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    expect(find.byKey(const Key('paste_reference_button')), findsNothing);
    expect(find.byKey(const Key('clear_input_button')), findsOneWidget);
  });
}
