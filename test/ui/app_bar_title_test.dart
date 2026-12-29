import 'dart:io';

import 'package:bib_go/domain/book_catalog_translation.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// E5: the home app bar names the active translation in plain words, with a
/// chevron that opens the translation picker, and keeps every icon at 24 dp
/// in one rounded family.
void main() {
  late List<Book> books;

  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  Future<void> pumpAt(
    WidgetTester tester, {
    required Widget home,
    Size size = const Size(412, 915),
    double textScale = 1.0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    if (textScale != 1.0) {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
    }
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: home));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  QuickInputScreen screenFor(
    BibleTranslation translation, {
    VoidCallback? onToggleTranslation,
    Future<void> Function(BibleTranslation)? onSelectTranslation,
    Set<BibleTranslation>? importedTranslations,
    VoidCallback? onOpenSearch,
    VoidCallback? onOpenNotebook,
    VoidCallback? onOpenSettings,
    VoidCallback? onOpenBookmarks,
    VoidCallback? onOpenVerseList,
    VoidCallback? onOpenMemorization,
    VoidCallback? onImportEpub,
    VoidCallback? onCheckUpdates,
    VoidCallback? onOpenAbout,
    Future<void> Function(ScriptureReference)? onAddBookmark,
  }) {
    return QuickInputScreen(
      onAddBookmark: onAddBookmark,
      books: localizeBooksForTranslation(books, translation),
      activeTranslation: translation,
      onToggleTranslation: onToggleTranslation,
      onSelectTranslation: onSelectTranslation,
      importedTranslations: importedTranslations,
      onOpenSearch: onOpenSearch,
      onOpenNotebook: onOpenNotebook,
      onOpenSettings: onOpenSettings,
      onOpenBookmarks: onOpenBookmarks,
      onOpenVerseList: onOpenVerseList,
      onOpenMemorization: onOpenMemorization,
      onImportEpub: onImportEpub,
      onCheckUpdates: onCheckUpdates,
      onOpenAbout: onOpenAbout,
    );
  }

  Finder inTitle(Finder matching) => find.descendant(
    of: find.byKey(const Key('app_title_translation')),
    matching: matching,
  );

  test('E5: every translation has a readable short name, never a code', () {
    for (final translation in BibleTranslation.values) {
      final name = translation.shortName;
      expect(name.trim(), isNotEmpty, reason: translation.id);
      expect(name, isNot(translation.shortLabel), reason: translation.id);
      expect(name, isNot(translation.id), reason: translation.id);
      // Human words, not dotted abbreviations such as "Син." or "Чув.".
      expect(name.contains('.'), isFalse, reason: translation.id);
      expect(name.length, greaterThanOrEqualTo(5), reason: translation.id);
      // The full name stays available for the tooltip.
      expect(translation.displayName.trim(), isNotEmpty);
    }
  });

  testWidgets('E5: the title shows the readable name for all translations', (
    tester,
  ) async {
    for (final translation in BibleTranslation.values) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey<String>('title_${translation.id}'),
          home: screenFor(translation, onToggleTranslation: () {}),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      final title = find.byKey(const Key('app_title_translation'));
      expect(title, findsOneWidget, reason: translation.id);
      expect(
        inTitle(find.text(translation.shortName)),
        findsOneWidget,
        reason: translation.id,
      );
      expect(
        inTitle(find.text(translation.shortLabel)),
        findsNothing,
        reason: '${translation.id} must not show the code badge',
      );
      // Full name remains reachable as the tooltip.
      expect(
        tester
            .widget<Tooltip>(
              find.ancestor(of: title, matching: find.byType(Tooltip)).first,
            )
            .message,
        translation.displayName,
        reason: translation.id,
      );
      expect(tester.takeException(), isNull, reason: translation.id);
    }
  });

  testWidgets('E5: the chevron sits after the name and opens the picker', (
    tester,
  ) async {
    var toggles = 0;
    var picks = 0;
    await pumpAt(
      tester,
      home: screenFor(
        BibleTranslation.nwt,
        onToggleTranslation: () => toggles++,
        onSelectTranslation: (translation) async => picks++,
        importedTranslations: const <BibleTranslation>{
          BibleTranslation.nwt,
          BibleTranslation.synodal,
        },
      ),
    );

    final chevron = find.byKey(const Key('app_title_chevron'));
    expect(chevron, findsOneWidget);
    final icon = tester.widget<Icon>(chevron);
    expect(icon.icon, Icons.expand_more_rounded);
    expect(icon.size, 24);

    final context = tester.element(find.byType(AppBar));
    expect(icon.color, Theme.of(context).colorScheme.onSurfaceVariant);

    // The chevron follows the readable name, never precedes it.
    final nameRect = tester.getRect(inTitle(find.text('Новый мир')));
    final chevronRect = tester.getRect(chevron);
    expect(chevronRect.left, greaterThanOrEqualTo(nameRect.right));
    expect(chevronRect.center.dy, closeTo(nameRect.center.dy, 1.0));

    // Tapping the chevron opens the translation picker.
    await tester.tap(chevron);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('translation_picker_sheet')), findsOneWidget);
    expect(picks, 0);
    expect(toggles, 0);

    // Dismiss the sheet, then tap the name itself.
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('translation_picker_sheet')), findsNothing);

    await tester.tap(find.byKey(const Key('app_title_translation')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('translation_picker_sheet')), findsOneWidget);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('E5: toggle-only callback fires from the title and chevron', (
    tester,
  ) async {
    var toggles = 0;
    await pumpAt(
      tester,
      home: screenFor(
        BibleTranslation.nwt,
        onToggleTranslation: () => toggles++,
      ),
    );
    expect(find.byKey(const Key('app_title_chevron')), findsOneWidget);

    await tester.tap(find.byKey(const Key('app_title_chevron')));
    await tester.pump();
    expect(toggles, 1);

    await tester.tap(find.byKey(const Key('app_title_translation')));
    await tester.pump();
    expect(toggles, 2);
    expect(find.byKey(const Key('translation_picker_sheet')), findsNothing);
  });

  testWidgets('E5: no chevron and no tap action when switching is unavailable', (
    tester,
  ) async {
    await pumpAt(
      tester,
      home: QuickInputScreen(books: books, onOpenSearch: () {}),
    );

    expect(find.byKey(const Key('app_title_chevron')), findsNothing);
    expect(inTitle(find.text(BibleTranslation.nwt.shortName)), findsOneWidget);
    final inkWell = tester.widget<InkWell>(
      find.byKey(const Key('app_title_translation')),
    );
    expect(inkWell.onTap, isNull);
  });

  testWidgets('E5: all home app bar icons render at 24 dp, rounded', (
    tester,
  ) async {
    await pumpAt(
      tester,
      home: screenFor(
        BibleTranslation.nwt,
        onToggleTranslation: () {},
        onSelectTranslation: (_) async {},
        onOpenSearch: () {},
        onOpenNotebook: () {},
        onOpenBookmarks: () {},
        onOpenVerseList: () {},
        onOpenMemorization: () {},
        onOpenSettings: () {},
        onImportEpub: () {},
        onCheckUpdates: () {},
        onOpenAbout: () {},
      ),
    );

    final appBar = find.byType(AppBar);
    for (final data in const <IconData>[
      Icons.auto_stories_rounded,
      Icons.expand_more_rounded,
      Icons.search_rounded,
      Icons.edit_rounded,
      Icons.more_vert_rounded,
    ]) {
      final icon = find.descendant(of: appBar, matching: find.byIcon(data));
      expect(icon, findsOneWidget, reason: '$data');
      expect(tester.getSize(icon), const Size(24, 24), reason: '$data');
    }

    for (final key in const <Key>[
      Key('open_search_button'),
      Key('open_notebook_button'),
    ]) {
      expect(
        tester.widget<IconButton>(find.byKey(key)).iconSize,
        24,
        reason: '$key',
      );
    }
    expect(
      tester
          .widget<PopupMenuButton<Object?>>(
            find.byKey(const Key('app_more_menu')),
          )
          .iconSize,
      24,
    );

    // The leading emblem and the chevron declare their size explicitly.
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: appBar,
              matching: find.byIcon(Icons.auto_stories_rounded),
            ),
          )
          .size,
      24,
    );
    expect(
      tester
          .widget<Icon>(
            find.descendant(
              of: appBar,
              matching: find.byIcon(Icons.expand_more_rounded),
            ),
          )
          .size,
      24,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('E5: desktop bookmark action also uses a 24 dp icon', (
    tester,
  ) async {
    await pumpAt(
      tester,
      size: const Size(1280, 900),
      home: screenFor(
        BibleTranslation.nwt,
        onToggleTranslation: () {},
        onSelectTranslation: (_) async {},
        onAddBookmark: (_) async {},
      ),
    );

    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('code_key_Ф')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('num_key_6')));
    await tester.pump();

    final add = find.byKey(const Key('quick_add_bookmark_button'));
    expect(add, findsOneWidget);
    expect(tester.widget<IconButton>(add).iconSize, 24);
    final bookmarkIcon = find.descendant(
      of: add,
      matching: find.byIcon(Icons.bookmark_add_rounded),
    );
    expect(tester.getSize(bookmarkIcon), const Size(24, 24));
    expect(tester.takeException(), isNull);
  });

  testWidgets('E5: desktop rail names the translation in plain words', (
    tester,
  ) async {
    await pumpAt(
      tester,
      size: const Size(1280, 900),
      home: screenFor(
        BibleTranslation.nwt,
        onToggleTranslation: () {},
        onSelectTranslation: (_) async {},
      ),
    );

    final rail = find.byKey(const Key('desktop_navigation_rail'));
    expect(rail, findsOneWidget);
    expect(
      find.descendant(
        of: rail,
        matching: find.text(BibleTranslation.nwt.shortName),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: rail,
        matching: find.text(BibleTranslation.nwt.shortLabel),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'E5: 360 dp at 2x text scale keeps long names inside the bar with chevron',
    (tester) async {
      const names = <BibleTranslation>[
        BibleTranslation.synodal,
        BibleTranslation.srp,
        BibleTranslation.vostochniy,
        BibleTranslation.nwtCv,
      ];
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      for (final translation in names) {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey<String>('compact_${translation.id}'),
            home: screenFor(
              translation,
              onToggleTranslation: () {},
              onSelectTranslation: (_) async {},
              onOpenSearch: () {},
              onOpenNotebook: () {},
              onOpenSettings: () {},
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        expect(tester.takeException(), isNull, reason: translation.id);
        final appBarRect = tester.getRect(find.byType(AppBar));
        final titleRect = tester.getRect(
          find.byKey(const Key('app_title_translation')),
        );
        expect(titleRect.left, greaterThanOrEqualTo(appBarRect.left));
        expect(titleRect.right, lessThanOrEqualTo(appBarRect.right));

        final chevron = find.byKey(const Key('app_title_chevron'));
        expect(chevron, findsOneWidget, reason: translation.id);
        final chevronRect = tester.getRect(chevron);
        expect(chevronRect.left, greaterThanOrEqualTo(appBarRect.left));
        expect(chevronRect.right, lessThanOrEqualTo(appBarRect.right));
        expect(chevronRect.width, 24, reason: translation.id);
        expect(chevronRect.height, 24, reason: translation.id);

        // The name is single-line and ellipsizes instead of wrapping.
        final text = tester.widget<Text>(
          inTitle(find.text(translation.shortName)),
        );
        expect(text.maxLines, 1, reason: translation.id);
        expect(text.overflow, TextOverflow.ellipsis, reason: translation.id);

        // Everyday destinations stay present and tappable at 2x scale.
        for (final key in const <Key>[
          Key('open_search_button'),
          Key('open_notebook_button'),
          Key('app_more_menu'),
        ]) {
          expect(
            find.byKey(key),
            findsOneWidget,
            reason: '${translation.id} $key',
          );
        }
      }
    },
  );
}
