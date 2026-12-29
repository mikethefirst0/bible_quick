import 'dart:convert';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Database db;
  late BibleRepository repository;
  late List<Book> allBooks;

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
    await repository.loadBooksFromAssets();
    allBooks = await repository.getAllBooks();

    await db.transaction((txn) async {
      await txn.insert(
        BibleDatabase.versesTable,
        const Verse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Синтетический стих Матфея 6:33.',
        ).toMap(),
      );
    });
  });

  tearDown(() async {
    await db.close();
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<void> flushFfiAndSettle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  testWidgets('Study backup restores records and dedupes repeated imports', (
    WidgetTester tester,
  ) async {
    setPhoneViewport(tester);
    String? copiedText;
    final fileText = jsonEncode(<String, Object?>{
      'version': 1,
      'translation': 'nwt',
      'exportedAt': DateTime(2026, 12, 27).toIso8601String(),
      'notes': <Object?>[],
      'highlights': <Object?>[],
      'bookmarks': <Object?>[],
      'records': <Object?>[
        <String, Object?>{
          'title': 'Из файла',
          'text': 'Текст MF 6 33',
          'folder': 'Импорт',
          'tags': <String>['вера'],
          'pinned': true,
          'createdAt': 1000,
          'updatedAt': 2000,
        },
      ],
    });

    await tester.pumpWidget(
      MaterialApp(
        home: BookmarksScreen(
          repository: repository,
          books: allBooks,
          copyToClipboard: (text) async => copiedText = text,
          pickBackupText: () async => fileText,
        ),
      ),
    );
    await flushFfiAndSettle(tester);

    Future<void> restore() async {
      await tester.tap(find.byKey(const Key('export_study_data_button')));
      await tester.pumpAndSettle();
      final button = find.byKey(const Key('restore_study_button'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await flushFfiAndSettle(tester);
    }

    await restore();
    expect(
      find.text('Восстановлено: закладок и заметок 0, выделений 0, записей 1'),
      findsOneWidget,
    );

    final records = (await tester.runAsync(repository.listBibleRecords))!;
    expect(records, hasLength(1));
    expect(records.single.title, 'Из файла');
    expect(records.single.text, 'Текст MF 6 33');
    expect(records.single.folder, 'Импорт');
    expect(records.single.tags, <String>['вера']);
    expect(records.single.pinned, isTrue);
    expect(records.single.createdAt, 1000);
    expect(records.single.updatedAt, 2000);

    await tester.tap(find.byKey(const Key('tab_records')));
    await flushFfiAndSettle(tester);
    expect(find.byKey(const Key('record_card_1')), findsOneWidget);
    expect(find.text('Из файла'), findsOneWidget);
    expect(find.text('Папка: Импорт'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const Key('record_card_1')),
        matching: find.text('#вера'),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Матфея 6:33', findRichText: true),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const Key('tab_bookmarks')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('tab_bookmarks')));
    await tester.pumpAndSettle();
    await restore();
    expect(find.text('Всё из файла уже есть: 1'), findsOneWidget);
    expect((await tester.runAsync(repository.listBibleRecords))!, hasLength(1));

    await tester.tap(find.byKey(const Key('export_study_data_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export_format_json')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('export_copy_button')));
    await flushFfiAndSettle(tester);
    expect(copiedText, isNotNull);
    final exported = jsonDecode(copiedText!) as Map<String, Object?>;
    final exportedRecords = exported['records']! as List<Object?>;
    expect(exportedRecords, hasLength(1));
    expect(
      (exportedRecords.single! as Map<String, Object?>)['title'],
      'Из файла',
    );
  });
}
