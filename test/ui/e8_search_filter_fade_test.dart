import 'dart:math' as math;

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/search_screen.dart';
import 'package:bib_go/ui/widgets/recent_passages_bar.dart';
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
  });

  tearDown(() async {
    await db.close();
  });

  void setViewport(WidgetTester tester, double width, double height) {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<void> pumpSearch(
    WidgetTester tester, {
    double textScale = 1.0,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.goldLightTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: SearchScreen(
          repository: repository,
          books: allBooks,
          debounceDuration: Duration.zero,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('filter chips fade the clipped edge and reserve 12 dp', (
    tester,
  ) async {
    setViewport(tester, 360, 800);
    await pumpSearch(tester);

    final scrollFinder = find.byKey(const Key('search_filter_scroll'));
    final scroll = tester.widget<SingleChildScrollView>(scrollFinder);
    final resolvedPadding = scroll.padding!.resolve(TextDirection.ltr);
    expect(resolvedPadding.left, AppSpacing.md);
    expect(resolvedPadding.right, AppSpacing.md);

    final fadeFinder = find.byKey(const Key('search_filter_fade'));
    var fade = tester.widget<RecentChipsFade>(fadeFinder);
    expect(fade.fadeWidth, RecentPassagesBar.fadeWidth);
    expect(fade.leading, isFalse);
    expect(fade.trailing, isTrue);

    final autoChip = find.byKey(const Key('search_mode_auto'));
    expect(tester.getRect(autoChip).left, closeTo(AppSpacing.md, 0.6));

    final controller = scroll.controller!;
    expect(controller.position.maxScrollExtent, greaterThan(0));
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();

    fade = tester.widget<RecentChipsFade>(fadeFinder);
    expect(fade.leading, isTrue);
    expect(fade.trailing, isFalse);

    final viewport = tester.getRect(scrollFinder);
    final chips = find.descendant(
      of: scrollFinder,
      matching: find.byType(ChoiceChip),
    );
    var lastRight = 0.0;
    for (var i = 0; i < chips.evaluate().length; i++) {
      final rect = tester.getRect(chips.at(i));
      lastRight = math.max(lastRight, rect.right);
    }
    expect(viewport.right - lastRight, closeTo(AppSpacing.md, 0.6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('filter chips row stays overflow-free at text scale 2.0', (
    tester,
  ) async {
    setViewport(tester, 360, 800);
    await pumpSearch(tester, textScale: 2.0);

    expect(find.byKey(const Key('search_filter_scroll')), findsOneWidget);
    final fade = tester.widget<RecentChipsFade>(
      find.byKey(const Key('search_filter_fade')),
    );
    expect(fade.trailing, isTrue);

    await tester.drag(
      find.byKey(const Key('search_filter_scroll')),
      const Offset(-300, 0),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
