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

  Future<void> pumpSearch(WidgetTester tester, {double textScale = 1.0}) async {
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

  testWidgets('mode chips keep the 16 dp gutter with a pinned filter button', (
    tester,
  ) async {
    setViewport(tester, 360, 800);
    await pumpSearch(tester);

    final scrollFinder = find.byKey(const Key('search_filter_scroll'));
    final scroll = tester.widget<SingleChildScrollView>(scrollFinder);
    expect(scroll.padding, EdgeInsets.zero);

    final fadeFinder = find.byKey(const Key('search_filter_fade'));
    final fade = tester.widget<RecentChipsFade>(fadeFinder);
    expect(fade.fadeWidth, RecentPassagesBar.fadeWidth);
    expect(fade.leading, isFalse);

    final autoChip = find.byKey(const Key('search_mode_auto'));
    expect(tester.getRect(autoChip).left, closeTo(AppSpacing.lg, 0.6));

    final viewport = tester.getRect(scrollFinder);
    final chips = find.descendant(
      of: scrollFinder,
      matching: find.byType(ChoiceChip),
    );
    expect(chips, findsNWidgets(3));
    for (var i = 0; i < chips.evaluate().length; i++) {
      expect(tester.widget<ChoiceChip>(chips.at(i)).showCheckmark, isFalse);
    }
    expect(find.byKey(const Key('search_word_forms_chip')), findsNothing);
    expect(find.byKey(const Key('search_scope_all')), findsNothing);

    final controller = scroll.controller!;
    final hasOverflow = controller.position.maxScrollExtent > 0;
    expect(fade.trailing, hasOverflow);
    if (!hasOverflow) {
      var lastRight = 0.0;
      for (var i = 0; i < chips.evaluate().length; i++) {
        final rect = tester.getRect(chips.at(i));
        expect(rect.left, greaterThanOrEqualTo(viewport.left - 0.6));
        expect(rect.right, lessThanOrEqualTo(viewport.right + 0.6));
        lastRight = math.max(lastRight, rect.right);
      }
      expect(viewport.right - lastRight, greaterThanOrEqualTo(0));
    }

    final filterButton = find.byKey(const Key('search_filters_button'));
    final buttonRect = tester.getRect(filterButton);
    expect(buttonRect.width, greaterThanOrEqualTo(48));
    expect(buttonRect.height, greaterThanOrEqualTo(48));
    expect(buttonRect.right, closeTo(360 - AppSpacing.lg, 0.6));
    expect(viewport.right, lessThan(buttonRect.left));

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'mode chips row fades and scrolls only when scaled beyond width',
    (tester) async {
      setViewport(tester, 360, 800);
      await pumpSearch(tester, textScale: 2.0);

      expect(find.byKey(const Key('search_filter_scroll')), findsOneWidget);
      var fade = tester.widget<RecentChipsFade>(
        find.byKey(const Key('search_filter_fade')),
      );
      expect(fade.trailing, isTrue);

      final scroll = tester.widget<SingleChildScrollView>(
        find.byKey(const Key('search_filter_scroll')),
      );
      expect(scroll.controller!.position.maxScrollExtent, greaterThan(0));

      await tester.drag(
        find.byKey(const Key('search_filter_scroll')),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      fade = tester.widget<RecentChipsFade>(
        find.byKey(const Key('search_filter_fade')),
      );
      expect(fade.leading, isTrue);

      final filterButton = find.byKey(const Key('search_filters_button'));
      expect(
        tester.getRect(filterButton).right,
        closeTo(360 - AppSpacing.lg, 0.6),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
