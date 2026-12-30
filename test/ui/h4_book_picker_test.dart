import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/book_sections.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/book_section_tone.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/widgets/book_codes_sheet.dart';
import 'package:bib_go/ui/widgets/book_grid_keypad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const List<int> _firstBookInSection = <int>[
  1,
  6,
  18,
  23,
  28,
  40,
  44,
  45,
  59,
  66,
];

List<Book> _oneBookPerSection() => <Book>[
  for (final id in _firstBookInSection)
    Book(
      id: id,
      code: 'К$id',
      name: 'Условное имя $id',
      chapters: 1,
      abbr: 'Кн$id',
    ),
];

void main() {
  late List<Book> allBooks;
  setUpAll(() {
    sqfliteFfiInit();
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  group('H4 frequent panel state', () {
    test('defaults to closed and round-trips through SQLite keys', () {
      const defaults = AppSettings();
      expect(defaults.frequentBooksExpanded, isFalse);

      final opened = defaults.copyWith(frequentBooksExpanded: true);
      expect(opened.frequentBooksExpanded, isTrue);
      final decoded = AppSettings.fromKeyValueMap(opened.toKeyValueMap());
      expect(decoded.frequentBooksExpanded, isTrue);
      expect(decoded, opened);
      expect(decoded.hashCode, opened.hashCode);

      // Missing or false values restore the closed panel.
      expect(
        AppSettings.fromKeyValueMap(const <String, String>{})
            .frequentBooksExpanded,
        isFalse,
      );
      expect(
        AppSettings.fromKeyValueMap(const <String, String>{
          'frequent_books_expanded': 'false',
        }).frequentBooksExpanded,
        isFalse,
      );
    });

    test('AppSettingsNotifier toggles and persists the panel state', () async {
      final db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      addTearDown(db.close);
      final notifier = AppSettingsNotifier(BibleRepository(db));
      addTearDown(notifier.dispose);
      await notifier.load();
      expect(notifier.value.frequentBooksExpanded, isFalse);

      await notifier.toggleFrequentBooksExpanded();
      expect(notifier.value.frequentBooksExpanded, isTrue);

      // A fresh notifier restores the open panel from SQLite.
      final reloaded = AppSettingsNotifier(BibleRepository(db));
      addTearDown(reloaded.dispose);
      await reloaded.load();
      expect(reloaded.value.frequentBooksExpanded, isTrue);

      await reloaded.setFrequentBooksExpanded(false);
      final closed = AppSettingsNotifier(BibleRepository(db));
      addTearDown(closed.dispose);
      await closed.load();
      expect(closed.value.frequentBooksExpanded, isFalse);
    });
  });

  group('H4 book picker reads from colour and spacing', () {
    testWidgets('grid renders no group labels, keeps tones and 4.5 contrast', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final theme = AppTheme.goldLightTheme();
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: QuickInputScreen(books: allBooks, bookGridInput: true),
        ),
      );
      await tester.pumpAndSettle();

      for (final section in BookSection.values) {
        expect(
          find.descendant(
            of: find.byKey(const Key('book_grid_keypad')),
            matching: find.text(section.title),
          ),
          findsNothing,
          reason: '${section.name} has no text label',
        );
      }
      // The testament headings stay, only the group labels are gone.
      expect(find.byKey(const Key('book_grid_heading_hebrew')), findsOneWidget);
      expect(find.byKey(const Key('book_grid_heading_greek')), findsOneWidget);

      final scheme = theme.colorScheme;
      final tones = <BookSection, BookSectionTone>{
        for (final section in BookSection.values)
          section: BookSectionTone.fromScheme(scheme, section),
      };
      final containers = <Color>{};
      for (var id = 1; id <= 66; id++) {
        final tileFinder = find.byKey(Key('book_grid_tile_$id'));
        expect(tileFinder, findsOneWidget, reason: 'book $id');
        final tile = tester.widget<Material>(tileFinder);
        final tone = tones[BookSection.of(id)]!;
        expect(tile.color, tone.container, reason: 'tile $id tone');
        containers.add(tile.color!);
        final text = tester.widget<Text>(
          find.descendant(of: tileFinder, matching: find.byType(Text)),
        );
        expect(text.style?.color, tone.onContainer, reason: 'book $id text');
        expect(
          BookSectionTone.contrastRatio(text.style!.color!, tile.color!),
          greaterThanOrEqualTo(4.5),
          reason: 'book $id contrast',
        );
      }
      expect(containers.length, BookSection.values.length);

      // Independent colour blocks remain separated by an extra vertical gap;
      // one-book sections (Acts, Revelation) join the preceding block.
      const flowAnchors = <BookSection>[
        BookSection.pentateuch,
        BookSection.history,
        BookSection.poetry,
        BookSection.majorProphets,
        BookSection.minorProphets,
        BookSection.gospels,
        BookSection.paul,
        BookSection.general,
      ];
      for (final section in BookSection.values) {
        expect(
          find.byKey(Key('book_grid_section_${section.name}')),
          findsOneWidget,
          reason: '${section.name} key is preserved',
        );
      }
      final blocks = <Rect>[
        for (final section in flowAnchors)
          tester.getRect(find.byKey(Key('book_grid_section_${section.name}'))),
      ];
      for (var i = 1; i < blocks.length; i++) {
        expect(
          blocks[i].top - blocks[i - 1].bottom,
          greaterThanOrEqualTo(8),
          reason: 'gap before ${flowAnchors[i].name}',
        );
      }
      expect(
        find.descendant(
          of: find.byKey(const Key('book_grid_section_gospels')),
          matching: find.byKey(const Key('book_grid_section_acts')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('book_grid_section_general')),
          matching: find.byKey(const Key('book_grid_section_revelation')),
        ),
        findsOneWidget,
      );
      // Rows inside a section stay packed tighter than the section gap.
      final rowOne = tester.getRect(find.byKey(const Key('book_grid_tile_6')));
      final rowTwo = tester.getRect(find.byKey(const Key('book_grid_tile_13')));
      final innerRowGap = rowTwo.top - rowOne.bottom;
      expect(innerRowGap, greaterThan(0));
      expect(innerRowGap, lessThan(8));
    });

    testWidgets('codes sheet has no group headers and separates sections', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(412, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final theme = AppTheme.goldLightTheme();
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  key: const Key('open_codes_h4'),
                  onPressed: () =>
                      showBookCodesSheet(context, books: _oneBookPerSection()),
                  child: const Text('Открыть'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_codes_h4')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('book_codes_list')), findsOneWidget);

      final scheme = theme.colorScheme;
      for (final section in BookSection.values) {
        expect(
          find.byKey(Key('book_section_${section.name}')),
          findsNothing,
          reason: '${section.name} header removed',
        );
        expect(find.text(section.title), findsNothing);
      }
      for (var i = 0; i < BookSection.values.length; i++) {
        final section = BookSection.values[i];
        final id = _firstBookInSection[i];
        final tone = BookSectionTone.fromScheme(scheme, section);
        final badgeFinder = find.byKey(Key('book_code_badge_$id'));
        final badge = tester.widget<Container>(badgeFinder);
        final badgeColor = (badge.decoration! as BoxDecoration).color;
        expect(badgeColor, tone.container, reason: '${section.name} badge');
        final code = tester.widget<Text>(
          find.descendant(of: badgeFinder, matching: find.byType(Text)),
        );
        expect(code.style?.color, tone.onContainer);
        expect(
          BookSectionTone.contrastRatio(code.style!.color!, badgeColor!),
          greaterThanOrEqualTo(4.5),
          reason: '${section.name} badge contrast',
        );
        if (i > 0) {
          expect(
            find.byKey(Key('book_codes_section_gap_${section.name}')),
            findsOneWidget,
            reason: 'gap before ${section.name}',
          );
        }
      }
      // The gap before the second section is wider than a plain divider.
      final rowOne = tester.getRect(find.byKey(const Key('book_code_row_1')));
      final rowSix = tester.getRect(find.byKey(const Key('book_code_row_6')));
      expect(rowSix.top - rowOne.bottom, greaterThanOrEqualTo(16));
      expect(tester.takeException(), isNull);
    });

    testWidgets('360 dp at 200% text with the frequent panel open fits', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(2.0),
            ),
            child: Scaffold(
              body: BookGridKeypad(
                books: allBooks,
                frequentBookIds: const <int>[40, 19, 1],
                frequentExpanded: true,
                onToggleFrequent: () {},
                onBookSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final toggle = find.byKey(const Key('book_grid_frequent_toggle'));
      expect(toggle, findsOneWidget);
      expect(tester.getSize(toggle).height, greaterThanOrEqualTo(48));
      expect(find.byKey(const Key('book_grid_frequent_40')), findsOneWidget);
      expect(find.text('Частые'), findsOneWidget);
      expect(find.text(BookSection.pentateuch.title), findsNothing);

      final toggleRect = tester.getRect(toggle);
      expect(toggleRect.right, lessThanOrEqualTo(360));
      final scrollable = find.descendant(
        of: find.byKey(const Key('book_grid_keypad')),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('book_grid_tile_66')),
        300,
        scrollable: scrollable,
      );
      expect(find.byKey(const Key('book_grid_tile_66')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
