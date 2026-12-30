import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const matthew = Book(
    id: 40,
    code: 'МФ',
    name: 'Матфея',
    chapters: 28,
    abbr: 'Мф',
  );
  const matthewVerses = <Verse>[
    Verse(bookId: 40, chapter: 6, verse: 32, text: 'Синтетический стих 32.'),
    Verse(bookId: 40, chapter: 6, verse: 33, text: 'Синтетический стих 33.'),
    Verse(bookId: 40, chapter: 6, verse: 34, text: 'Синтетический стих 34.'),
    Verse(bookId: 40, chapter: 6, verse: 35, text: 'Синтетический стих 35.'),
  ];

  const cor1 = Book(
    id: 46,
    code: '1КР',
    name: '1 Коринфянам',
    chapters: 16,
    abbr: '1 Кор',
  );
  const cor1Verses = <Verse>[
    Verse(bookId: 46, chapter: 13, verse: 4, text: 'Синтетический стих 4.'),
    Verse(bookId: 46, chapter: 13, verse: 5, text: 'Синтетический стих 5.'),
  ];

  List<String> installClipboardSpy() {
    final copiedTexts = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map<dynamic, dynamic>;
        copiedTexts.add(args['text'] as String);
      }
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    return copiedTexts;
  }

  Widget buildSubject({
    required Book book,
    required int chapter,
    required List<Verse> verses,
  }) {
    return MaterialApp(
      home: ReaderScreen(book: book, chapter: chapter, verses: verses),
    );
  }

  testWidgets('long-press copy copies single verse and shows SnackBar', (
    WidgetTester tester,
  ) async {
    final copiedTexts = installClipboardSpy();

    await tester.pumpWidget(
      buildSubject(book: matthew, chapter: 6, verses: matthewVerses),
    );

    await tester.longPress(find.byKey(const Key('verse_tile_33')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('verse_menu_copy')), findsOneWidget);
    expect(find.text('Мф 6:33'), findsOneWidget);

    await tester.tap(find.byKey(const Key('verse_menu_copy')));
    await tester.pumpAndSettle();

    expect(copiedTexts, <String>['Мф 6:33 «Синтетический стих 33.»']);
    expect(find.text('Скопировано'), findsOneWidget);
  });

  testWidgets(
    'selecting multiple verses and copying via long-press copies range',
    (WidgetTester tester) async {
      final copiedTexts = installClipboardSpy();

      await tester.pumpWidget(
        buildSubject(book: matthew, chapter: 6, verses: matthewVerses),
      );

      await tester.tap(find.byKey(const Key('verse_tile_33')));
      await tester.tap(find.byKey(const Key('verse_tile_34')));
      await tester.pumpAndSettle();

      expect(find.text('Выбрано: 2'), findsOneWidget);

      await tester.longPress(find.byKey(const Key('verse_tile_34')));
      await tester.pumpAndSettle();

      expect(find.text('Мф 6:33-34'), findsOneWidget);

      await tester.tap(find.byKey(const Key('verse_menu_copy')));
      await tester.pumpAndSettle();

      expect(copiedTexts, <String>[
        'Мф 6:33-34 «Синтетический стих 33. Синтетический стих 34.»',
      ]);
      expect(find.text('Скопировано'), findsOneWidget);
      expect(find.text('Выбрано: 2'), findsNothing);
      expect(find.text('Матфея 6'), findsOneWidget);
    },
  );

  Future<void> twoFingerTap(WidgetTester tester, Finder finder) async {
    final center = tester.getCenter(finder);
    final first = await tester.startGesture(
      center + const Offset(-16, 0),
      pointer: 1,
    );
    final second = await tester.startGesture(
      center + const Offset(16, 0),
      pointer: 2,
    );
    await tester.pump(const Duration(milliseconds: 40));
    await first.up();
    await second.up();
    await tester.pumpAndSettle();
  }

  testWidgets('two-finger drag down selects a range and copies it on release', (
    WidgetTester tester,
  ) async {
    final copiedTexts = installClipboardSpy();

    await tester.pumpWidget(
      buildSubject(book: matthew, chapter: 6, verses: matthewVerses),
    );

    await tester.tap(find.byKey(const Key('verse_tile_33')));
    await tester.pumpAndSettle();
    expect(find.text('Выбрано: 1'), findsOneWidget);

    final start = tester.getCenter(find.byKey(const Key('verse_tile_33')));
    final target = tester.getCenter(find.byKey(const Key('verse_tile_35')));
    final first = await tester.startGesture(
      start + const Offset(-16, 0),
      pointer: 11,
    );
    final second = await tester.startGesture(
      start + const Offset(16, 0),
      pointer: 12,
    );
    await tester.pump();
    await first.moveTo(target + const Offset(-16, 0));
    await second.moveTo(target + const Offset(16, 0));
    await tester.pump();

    expect(find.text('Выбрано: 3'), findsOneWidget);
    expect(copiedTexts, isEmpty);

    await first.up();
    await second.up();
    await tester.pumpAndSettle();

    expect(copiedTexts, <String>[
      'Мф 6:33-35 «Синтетический стих 33. Синтетический стих 34. Синтетический стих 35.»',
    ]);
    expect(find.text('Скопировано'), findsOneWidget);
    expect(find.text('Выбрано: 3'), findsNothing);
  });

  testWidgets('two-finger drag up selects a range and copies it on release', (
    WidgetTester tester,
  ) async {
    final copiedTexts = installClipboardSpy();

    await tester.pumpWidget(
      buildSubject(book: matthew, chapter: 6, verses: matthewVerses),
    );

    final start = tester.getCenter(find.byKey(const Key('verse_tile_35')));
    final target = tester.getCenter(find.byKey(const Key('verse_tile_33')));
    final first = await tester.startGesture(
      start + const Offset(-16, 0),
      pointer: 21,
    );
    final second = await tester.startGesture(
      start + const Offset(16, 0),
      pointer: 22,
    );
    await tester.pump();
    await first.moveTo(target + const Offset(-16, 0));
    await second.moveTo(target + const Offset(16, 0));
    await tester.pump();

    expect(find.text('Выбрано: 3'), findsOneWidget);

    await first.up();
    await second.up();
    await tester.pumpAndSettle();

    expect(copiedTexts, <String>[
      'Мф 6:33-35 «Синтетический стих 33. Синтетический стих 34. Синтетический стих 35.»',
    ]);
    expect(find.text('Выбрано: 3'), findsNothing);
  });

  testWidgets(
    'two-finger press on an already selected verse copies it on release',
    (WidgetTester tester) async {
      final copiedTexts = installClipboardSpy();

      await tester.pumpWidget(
        buildSubject(book: matthew, chapter: 6, verses: matthewVerses),
      );

      await tester.tap(find.byKey(const Key('verse_tile_33')));
      await tester.pumpAndSettle();
      expect(find.text('Выбрано: 1'), findsOneWidget);

      await twoFingerTap(tester, find.byKey(const Key('verse_tile_33')));

      expect(copiedTexts, <String>['Мф 6:33 «Синтетический стих 33.»']);
      expect(find.text('Скопировано'), findsOneWidget);
      expect(find.text('Выбрано: 1'), findsNothing);
    },
  );

  testWidgets('two-finger drag keeps the chapter from scrolling', (
    WidgetTester tester,
  ) async {
    final copiedTexts = installClipboardSpy();
    final longChapter = <Verse>[
      for (var number = 1; number <= 60; number++)
        Verse(
          bookId: 40,
          chapter: 6,
          verse: number,
          text: 'Синтетический стих $number.',
        ),
    ];

    await tester.pumpWidget(
      buildSubject(book: matthew, chapter: 6, verses: longChapter),
    );

    // F22: the chapter pager adds a horizontal Scrollable; target the
    // vertical chapter scroll view.
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byKey(const Key('reader_scroll_view')),
        matching: find.byType(Scrollable),
      ).first,
    );
    expect(scrollable.position.pixels, 0);

    final start = tester.getCenter(find.byKey(const Key('verse_tile_2')));
    final target = tester.getCenter(find.byKey(const Key('verse_tile_5')));
    final first = await tester.startGesture(
      start + const Offset(-16, 0),
      pointer: 31,
    );
    final second = await tester.startGesture(
      start + const Offset(16, 0),
      pointer: 32,
    );
    await tester.pump();
    await first.moveTo(target + const Offset(-16, 0));
    await second.moveTo(target + const Offset(16, 0));
    await tester.pump();
    await first.up();
    await second.up();
    await tester.pumpAndSettle();

    expect(scrollable.position.pixels, 0);
    expect(find.text('Выбрано: 4'), findsNothing);
    expect(copiedTexts.single, startsWith('Мф 6:2-5 «'));
  });

  testWidgets('long-press selects verse and menu has no select-multiple item', (
    WidgetTester tester,
  ) async {
    final copiedTexts = installClipboardSpy();

    await tester.pumpWidget(
      buildSubject(book: matthew, chapter: 6, verses: matthewVerses),
    );

    await tester.longPress(find.byKey(const Key('verse_tile_33')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('verse_menu_copy')), findsOneWidget);
    expect(find.byKey(const Key('verse_menu_select_multiple')), findsNothing);
    expect(find.text('Выбрать несколько'), findsNothing);

    // Dismissing the sheet keeps the verse selected.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(find.text('Выбрано: 1'), findsOneWidget);

    await tester.tap(find.byKey(const Key('verse_tile_34')));
    await tester.pumpAndSettle();

    expect(find.text('Выбрано: 2'), findsOneWidget);

    await tester.tap(find.byKey(const Key('selection_copy_button')));
    await tester.pumpAndSettle();

    expect(copiedTexts, <String>[
      'Мф 6:33-34 «Синтетический стих 33. Синтетический стих 34.»',
    ]);
    expect(find.text('Скопировано'), findsOneWidget);
    expect(find.text('Выбрано: 2'), findsNothing);
  });

  testWidgets('long-press on another verse extends the selection', (
    WidgetTester tester,
  ) async {
    final copiedTexts = installClipboardSpy();

    await tester.pumpWidget(
      buildSubject(book: matthew, chapter: 6, verses: matthewVerses),
    );

    await tester.longPress(find.byKey(const Key('verse_tile_33')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.longPress(find.byKey(const Key('verse_tile_34')));
    await tester.pumpAndSettle();

    expect(find.text('Мф 6:33-34'), findsOneWidget);

    await tester.tap(find.byKey(const Key('verse_menu_copy')));
    await tester.pumpAndSettle();

    expect(copiedTexts, <String>[
      'Мф 6:33-34 «Синтетический стих 33. Синтетический стих 34.»',
    ]);
    expect(find.text('Скопировано'), findsOneWidget);
  });

  testWidgets('two-finger tap copies the verse to clipboard automatically', (
    WidgetTester tester,
  ) async {
    final copiedTexts = installClipboardSpy();

    await tester.pumpWidget(
      buildSubject(book: matthew, chapter: 6, verses: matthewVerses),
    );

    await twoFingerTap(tester, find.byKey(const Key('verse_tile_33')));

    expect(copiedTexts, <String>['Мф 6:33 «Синтетический стих 33.»']);
    expect(find.text('Скопировано'), findsOneWidget);
    expect(find.text('Выбрано: 1'), findsNothing);
    expect(find.text('Матфея 6'), findsOneWidget);
  });

  testWidgets('two-finger tap adds the verse to selection before copying', (
    WidgetTester tester,
  ) async {
    final copiedTexts = installClipboardSpy();

    await tester.pumpWidget(
      buildSubject(book: matthew, chapter: 6, verses: matthewVerses),
    );

    await tester.tap(find.byKey(const Key('verse_tile_33')));
    await tester.pumpAndSettle();
    expect(find.text('Выбрано: 1'), findsOneWidget);

    await twoFingerTap(tester, find.byKey(const Key('verse_tile_34')));

    expect(copiedTexts, <String>[
      'Мф 6:33-34 «Синтетический стих 33. Синтетический стих 34.»',
    ]);
    expect(find.text('Скопировано'), findsOneWidget);
    expect(find.text('Выбрано: 2'), findsNothing);
  });

  testWidgets('long-press copy formats numbered book abbreviation', (
    WidgetTester tester,
  ) async {
    final copiedTexts = installClipboardSpy();

    await tester.pumpWidget(
      buildSubject(book: cor1, chapter: 13, verses: cor1Verses),
    );

    await tester.longPress(find.byKey(const Key('verse_tile_4')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('verse_menu_copy')));
    await tester.pumpAndSettle();

    expect(copiedTexts, <String>['1 Кор 13:4 «Синтетический стих 4.»']);
    expect(find.text('Скопировано'), findsOneWidget);
  });

  testWidgets('swiping left and right invokes chapter navigation callbacks', (
    WidgetTester tester,
  ) async {
    var prevCount = 0;
    var nextCount = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: ReaderScreen(
          book: matthew,
          chapter: 6,
          verses: matthewVerses,
          onPreviousChapter: () => prevCount++,
          onNextChapter: () => nextCount++,
        ),
      ),
    );

    // Swipe left -> next chapter
    await tester.fling(find.byType(ReaderScreen), const Offset(-300, 0), 800);
    await tester.pumpAndSettle();
    expect(nextCount, 1);

    // Swipe right -> previous chapter
    await tester.fling(find.byType(ReaderScreen), const Offset(300, 0), 800);
    await tester.pumpAndSettle();
    expect(prevCount, 1);
  });

  testWidgets('auto-scrolls to highlightedVerse inside long chapters', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final longVerses = List<Verse>.generate(
      60,
      (i) => Verse(
        bookId: 40,
        chapter: 6,
        verse: i + 1,
        text: 'Синтетический длинный стих номер ${i + 1}.',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ReaderScreen(
          book: matthew,
          chapter: 6,
          verses: longVerses,
          highlightedVerse: 50,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final tile50 = find.byKey(const Key('verse_tile_50'));
    expect(tile50, findsOneWidget);
    final rect50 = tester.getRect(tile50);
    expect(rect50.top, greaterThanOrEqualTo(0));
    expect(rect50.bottom, lessThanOrEqualTo(915));
  });
}
