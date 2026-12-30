import 'dart:async';
import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/bible_record.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/widgets/bible_record_dialog.dart';
import 'package:bib_go/ui/widgets/bible_record_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Book> allBooks;

  final longText = 'а' * 5200;
  final input = find.byKey(const Key('bible_record_input'));
  final back = find.byKey(const Key('bible_record_close_button'));

  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  BibleRecord saved(BibleRecordDraft draft, int? id) => BibleRecord(
    id: id ?? 1,
    title: draft.title,
    text: draft.text,
    folder: draft.folder,
    tags: draft.tags,
    updatedAt: 1000,
  );

  String inputText(WidgetTester tester) =>
      tester.widget<TextField>(input).controller!.text;

  Future<void> pumpEditor(
    WidgetTester tester, {
    required Future<BibleRecord> Function(BibleRecordDraft, int?) onSave,
    required VoidCallback onClose,
    BibleRecord? record,
  }) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BibleRecordEditor(
            books: allBooks,
            record: record,
            onSave: onSave,
            onClose: onClose,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('editing a long record keeps every character', (tester) async {
    final drafts = <BibleRecordDraft>[];
    await pumpEditor(
      tester,
      record: BibleRecord(id: 7, text: longText, updatedAt: 1000),
      onSave: (draft, id) async {
        drafts.add(draft);
        return saved(draft, id);
      },
      onClose: () {},
    );

    await tester.enterText(input, '$longTextб');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(inputText(tester).length, 5201);
    expect(drafts.last.text.length, 5201);
  });

  testWidgets('dialog keeps a long initial text', (tester) async {
    setPhoneViewport(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showBibleRecordDialog(
              context,
              books: allBooks,
              initialText: longText,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(input, '$longTextб');
    await tester.pumpAndSettle();

    expect(inputText(tester).length, 5201);
  });

  testWidgets('failed save keeps the editor open and warns', (tester) async {
    var closed = 0;
    await pumpEditor(
      tester,
      onSave: (draft, id) async => throw StateError('disk full'),
      onClose: () => closed++,
    );
    await tester.enterText(input, 'Заметка');
    await tester.tap(back);
    await tester.pumpAndSettle();

    expect(closed, 0);
    expect(find.text('Запись не сохранена'), findsOneWidget);
  });

  testWidgets('staying keeps the text', (tester) async {
    var closed = 0;
    await pumpEditor(
      tester,
      onSave: (draft, id) async => throw StateError('disk full'),
      onClose: () => closed++,
    );
    await tester.enterText(input, 'Заметка');
    await tester.tap(back);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Остаться'));
    await tester.pumpAndSettle();

    expect(closed, 0);
    expect(find.text('Запись не сохранена'), findsNothing);
    expect(inputText(tester), 'Заметка');
  });

  testWidgets('closing without saving closes exactly once', (tester) async {
    var closed = 0;
    await pumpEditor(
      tester,
      onSave: (draft, id) async => throw StateError('disk full'),
      onClose: () => closed++,
    );
    await tester.enterText(input, 'Заметка');
    await tester.tap(back);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Закрыть без сохранения'));
    await tester.pumpAndSettle();

    expect(closed, 1);
  });

  testWidgets('retry saves and closes', (tester) async {
    var closed = 0;
    var fail = true;
    final drafts = <BibleRecordDraft>[];
    await pumpEditor(
      tester,
      onSave: (draft, id) async {
        if (fail) throw StateError('disk full');
        drafts.add(draft);
        return saved(draft, id);
      },
      onClose: () => closed++,
    );
    await tester.enterText(input, 'Заметка');
    await tester.tap(back);
    await tester.pumpAndSettle();
    fail = false;
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(closed, 1);
    expect(drafts.single.text, 'Заметка');
  });

  testWidgets('emptied new record closes without a warning', (tester) async {
    var closed = 0;
    await pumpEditor(
      tester,
      onSave: (draft, id) async => throw StateError('disk full'),
      onClose: () => closed++,
    );
    await tester.enterText(input, 'x');
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.enterText(input, '');
    await tester.tap(back);
    await tester.pumpAndSettle();

    expect(closed, 1);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('warning fits 360 dp at text scale 2.0', (tester) async {
    await pumpEditor(
      tester,
      onSave: (draft, id) async => throw StateError('disk full'),
      onClose: () {},
    );
    tester.view.physicalSize = const Size(360, 800);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Заметка');
    await tester.tap(back);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('back during overlapping saves waits for the latest one', (
    tester,
  ) async {
    var closed = 0;
    final saves = <Completer<BibleRecord>>[];
    await pumpEditor(
      tester,
      onSave: (draft, id) {
        saves.add(Completer<BibleRecord>());
        return saves.last.future;
      },
      onClose: () => closed++,
    );
    await tester.enterText(input, 'a');
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(input, 'ab');
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(back);
    await tester.pump();

    saves.first.complete(const BibleRecord(id: 1, text: 'a', updatedAt: 1000));
    await tester.pump();
    expect(saves.length, 2);
    expect(closed, 0);

    saves.last.completeError(StateError('disk full'));
    await tester.pump();
    // Closing retries the failed save once before it warns.
    expect(saves.length, 3);
    saves.last.completeError(StateError('disk full'));
    await tester.pumpAndSettle();
    expect(closed, 0);
    expect(find.text('Запись не сохранена'), findsOneWidget);
  });

  testWidgets('text typed while closing is saved before the editor closes', (
    tester,
  ) async {
    var closed = 0;
    final texts = <String>[];
    final saves = <Completer<BibleRecord>>[];
    await pumpEditor(
      tester,
      onSave: (draft, id) {
        texts.add(draft.text);
        saves.add(Completer<BibleRecord>());
        return saves.last.future;
      },
      onClose: () => closed++,
    );
    await tester.enterText(input, 'a');
    await tester.tap(back);
    await tester.pump();
    await tester.enterText(input, 'ab');

    saves.first.complete(const BibleRecord(id: 1, text: 'a', updatedAt: 1000));
    await tester.pump();
    expect(closed, 0);
    expect(texts, ['a', 'ab']);

    saves.last.complete(const BibleRecord(id: 1, text: 'ab', updatedAt: 1001));
    await tester.pumpAndSettle();
    expect(closed, 1);
  });

  testWidgets('removal during a save still stores the latest edits', (
    tester,
  ) async {
    final texts = <String>[];
    final saves = <Completer<BibleRecord>>[];
    await pumpEditor(
      tester,
      onSave: (draft, id) {
        texts.add(draft.text);
        saves.add(Completer<BibleRecord>());
        return saves.last.future;
      },
      onClose: () {},
    );
    await tester.enterText(input, 'a');
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(input, 'ab');
    await tester.pumpWidget(const SizedBox());

    saves.first.complete(const BibleRecord(id: 1, text: 'a', updatedAt: 1000));
    await tester.pump();
    expect(texts, ['a', 'ab']);
    saves.last.complete(const BibleRecord(id: 1, text: 'ab', updatedAt: 1001));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('L1: external navigation with failed save keeps editor and text', (
    tester,
  ) async {
    var closed = 0;
    await pumpEditor(
      tester,
      onSave: (draft, id) async => throw StateError('disk full'),
      onClose: () => closed++,
    );
    await tester.enterText(input, 'Несохранённый текст');

    final future = BibleRecordEditor.confirmCloseActiveEditors();
    await tester.pumpAndSettle();

    expect(find.text('Запись не сохранена'), findsOneWidget);
    await tester.tap(find.text('Остаться'));
    await tester.pumpAndSettle();

    expect(await future, isFalse);
    expect(closed, 0);
    expect(inputText(tester), 'Несохранённый текст');
  });

  testWidgets('L1: external navigation waits for save and allows leaving', (
    tester,
  ) async {
    final texts = <String>[];
    final save = Completer<BibleRecord>();
    await pumpEditor(
      tester,
      onSave: (draft, id) {
        texts.add(draft.text);
        return save.future;
      },
      onClose: () {},
    );
    await tester.enterText(input, 'Важная заметка');

    final future = BibleRecordEditor.confirmCloseActiveEditors();
    await tester.pump();
    expect(texts, <String>['Важная заметка']);

    save.complete(
      const BibleRecord(id: 42, text: 'Важная заметка', updatedAt: 1000),
    );
    await tester.pumpAndSettle();

    expect(await future, isTrue);
    expect(find.text('Запись не сохранена'), findsNothing);
  });
}
