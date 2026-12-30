import 'package:bib_go/domain/book_sections.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/book_section_tone.dart';
import 'package:bib_go/ui/widgets/book_codes_sheet.dart';
import 'package:bib_go/ui/widgets/book_grid_keypad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

List<Book> _dummyBooksReversed() => <Book>[
  for (var id = 66; id >= 1; id--)
    Book(
      id: id,
      code: 'К$id',
      name: 'Условное имя $id',
      chapters: 1,
      abbr: 'Кн$id',
    ),
];

List<Book> _oneBookPerSectionReversed() => <Book>[
  for (final id in _firstBookInSection.reversed)
    Book(
      id: id,
      code: 'К$id',
      name: 'Условное имя $id',
      chapters: 1,
      abbr: 'Кн$id',
    ),
];

Map<String, ThemeData> _themes() => <String, ThemeData>{
  'light': AppTheme.lightTheme(),
  'dark': AppTheme.darkTheme(),
  'amoled': AppTheme.amoledTheme(),
  'goldLight': AppTheme.goldLightTheme(),
  'goldDark': AppTheme.goldDarkTheme(),
  'sepia': AppTheme.sepiaTheme(),
  'silverLight': AppTheme.silverLightTheme(),
  'silverDark': AppTheme.silverDarkTheme(),
  'dynamic': AppTheme.fromDynamicScheme(
    ColorScheme.fromSeed(seedColor: const Color(0xFF3F51B5)),
  ),
};

Future<void> _pumpGrid(
  WidgetTester tester, {
  required ThemeData theme,
  Size size = const Size(412, 915),
  TextScaler textScaler = TextScaler.noScaling,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: textScaler),
        child: Scaffold(
          body: BookGridKeypad(
            books: _dummyBooksReversed(),
            onBookSelected: (_) {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openCodesSheet(
  WidgetTester tester, {
  required ThemeData theme,
  Size size = const Size(412, 2400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              key: const Key('open_codes_for_test'),
              onPressed: () => showBookCodesSheet(
                context,
                books: _oneBookPerSectionReversed(),
              ),
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open_codes_for_test')));
  await tester.pumpAndSettle();
}

void main() {
  group('H2 canonical book sections', () {
    test('maps all 66 books to the ten canonical sections', () {
      for (var id = 1; id <= 66; id++) {
        final expected = switch (id) {
          <= 5 => BookSection.pentateuch,
          <= 17 => BookSection.history,
          <= 22 => BookSection.poetry,
          <= 27 => BookSection.majorProphets,
          <= 39 => BookSection.minorProphets,
          <= 43 => BookSection.gospels,
          44 => BookSection.acts,
          <= 58 => BookSection.paul,
          <= 65 => BookSection.general,
          _ => BookSection.revelation,
        };
        expect(BookSection.of(id), expected, reason: 'book $id');
      }
      final firsts = <int>[
        for (final section in BookSection.values)
          List<int>.generate(
            66,
            (i) => i + 1,
          ).firstWhere((id) => BookSection.of(id) == section),
      ];
      expect(firsts, _firstBookInSection);
    });
  });

  group('H2 tonal tokens', () {
    test('meet AA contrast and stay distinct in every theme', () {
      for (final entry in _themes().entries) {
        final scheme = entry.value.colorScheme;
        final containers = <Color>{};
        for (final section in BookSection.values) {
          final tone = BookSectionTone.fromScheme(scheme, section);
          expect(
            BookSectionTone.contrastRatio(tone.onContainer, tone.container),
            greaterThanOrEqualTo(BookSectionTone.minContrast),
            reason: '${entry.key} ${section.name} label on tile',
          );
          for (final background in <Color>[
            scheme.surface,
            scheme.surfaceContainerLow,
            scheme.surfaceContainerHigh,
          ]) {
            expect(
              BookSectionTone.contrastRatio(tone.accent, background),
              greaterThanOrEqualTo(BookSectionTone.minContrast),
              reason: '${entry.key} ${section.name} header accent',
            );
          }
          containers.add(tone.container);
        }
        expect(
          containers.length,
          BookSection.values.length,
          reason: '${entry.key} containers should identify every section',
        );
      }
    });
  });

  group('H2 book grid colour groups', () {
    testWidgets('groups by canonical id with labelled tonal tiles', (
      tester,
    ) async {
      final theme = AppTheme.goldLightTheme();
      await _pumpGrid(tester, theme: theme);
      final scheme = theme.colorScheme;
      final tones = <BookSection, BookSectionTone>{
        for (final section in BookSection.values)
          section: BookSectionTone.fromScheme(scheme, section),
      };

      for (var id = 1; id <= 66; id++) {
        final tileFinder = find.byKey(Key('book_grid_tile_$id'));
        final tile = tester.widget<Material>(tileFinder);
        expect(
          tile.color,
          tones[BookSection.of(id)]!.container,
          reason: 'tile $id',
        );
        final size = tester.getSize(tileFinder);
        expect(size.width, greaterThanOrEqualTo(48), reason: 'tile $id');
        expect(size.height, greaterThanOrEqualTo(48), reason: 'tile $id');
      }

      // H4 + I8: no group text labels are rendered; independent colour blocks
      // stay separated by an extra vertical gap, while one-book sections join
      // the preceding block with a small extra gap instead of a lone row.
      for (final section in BookSection.values) {
        expect(
          find.descendant(
            of: find.byKey(const Key('book_grid_keypad')),
            matching: find.text(section.title),
          ),
          findsNothing,
          reason: '${section.name} has no text label',
        );
        expect(
          find.byKey(Key('book_grid_section_${section.name}')),
          findsOneWidget,
          reason: '${section.name} key is preserved',
        );
      }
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
      for (var i = 0; i < flowAnchors.length; i++) {
        final section = flowAnchors[i];
        final blockFinder = find.byKey(
          Key('book_grid_section_${section.name}'),
        );
        expect(tester.widget(blockFinder), isA<Column>());
        final firstTile = find.byKey(
          Key('book_grid_tile_${_firstBookInSection[section.index]}'),
        );
        expect(tester.getRect(firstTile).left, greaterThanOrEqualTo(0));

        if (i > 0) {
          final previousBlock = tester.getRect(
            find.byKey(Key('book_grid_section_${flowAnchors[i - 1].name}')),
          );
          final block = tester.getRect(blockFinder);
          expect(
            block.top - previousBlock.bottom,
            greaterThanOrEqualTo(8),
            reason: '${section.name} should start after a section gap',
          );
        }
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
      final johnRect = tester.getRect(
        find.byKey(const Key('book_grid_tile_43')),
      );
      final actsRect = tester.getRect(
        find.byKey(const Key('book_grid_tile_44')),
      );
      expect((actsRect.top - johnRect.top).abs(), lessThan(0.01));
      expect(actsRect.left - johnRect.right, greaterThan(5));
      // Inside a section the rows are packed tighter than between sections.
      final pentateuchEnd = tester.getRect(
        find.byKey(const Key('book_grid_tile_5')),
      );
      final pentateuchFirstRow = tester.getRect(
        find.byKey(const Key('book_grid_tile_1')),
      );
      final historyStart = tester.getRect(
        find.byKey(const Key('book_grid_tile_6')),
      );
      expect(pentateuchFirstRow.top, pentateuchEnd.top);
      expect(
        historyStart.top - pentateuchEnd.bottom,
        greaterThan(4),
        reason: 'gap between colour sections beats the in-row gap',
      );

      for (var id = 2; id <= 66; id++) {
        final previous = tester.getRect(
          find.byKey(Key('book_grid_tile_${id - 1}')),
        );
        final current = tester.getRect(find.byKey(Key('book_grid_tile_$id')));
        final sameRow = (current.top - previous.top).abs() < 0.01;
        expect(
          current.top > previous.top ||
              (sameRow && current.left > previous.left),
          isTrue,
          reason: 'book $id should follow book ${id - 1} in reading order',
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('dark theme gets its own dark tonal tokens', (tester) async {
      final lightTones = <BookSection, BookSectionTone>{
        for (final section in BookSection.values)
          section: BookSectionTone.fromScheme(
            AppTheme.goldLightTheme().colorScheme,
            section,
          ),
      };
      final theme = AppTheme.goldDarkTheme();
      await _pumpGrid(tester, theme: theme);
      final scheme = theme.colorScheme;
      for (var id = 1; id <= 66; id++) {
        final section = BookSection.of(id);
        final tone = BookSectionTone.fromScheme(scheme, section);
        expect(tone.container, isNot(lightTones[section]!.container));
        final tile = tester.widget<Material>(
          find.byKey(Key('book_grid_tile_$id')),
        );
        expect(tile.color, tone.container, reason: 'dark tile $id');
      }
      for (final section in BookSection.values) {
        expect(
          find.byKey(Key('book_grid_section_${section.name}')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const Key('book_grid_keypad')),
            matching: find.text(section.title),
          ),
          findsNothing,
        );
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('fits 360 dp at text scale 2.0 without overflow', (
      tester,
    ) async {
      await _pumpGrid(
        tester,
        theme: AppTheme.goldLightTheme(),
        size: const Size(360, 800),
        textScaler: const TextScaler.linear(2.0),
      );
      expect(tester.takeException(), isNull);
      final sectionRect = tester.getRect(
        find.byKey(const Key('book_grid_section_pentateuch')),
      );
      final firstRect = tester.getRect(
        find.byKey(const Key('book_grid_tile_1')),
      );
      expect(sectionRect.left, greaterThanOrEqualTo(0));
      expect(sectionRect.right, lessThanOrEqualTo(360));
      expect(firstRect.right, lessThanOrEqualTo(360));

      // At 200% text the grid may scroll; the last section must stay reachable.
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
      expect(
        find.byKey(const Key('book_grid_section_revelation')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('H2 abbreviations sheet colour groups', () {
    for (final entry in <String, ThemeData>{
      'light': AppTheme.goldLightTheme(),
      'dark': AppTheme.goldDarkTheme(),
    }.entries) {
      testWidgets('${entry.key} sorts canon and colours badges and gaps', (
        tester,
      ) async {
        final theme = entry.value;
        await _openCodesSheet(tester, theme: theme);
        expect(find.byKey(const Key('book_codes_list')), findsOneWidget);
        final scheme = theme.colorScheme;
        final tones = <BookSection, BookSectionTone>{
          for (final section in BookSection.values)
            section: BookSectionTone.fromScheme(scheme, section),
        };

        // H4: no group text headers in the list, only colour and gaps.
        for (final section in BookSection.values) {
          expect(
            find.byKey(Key('book_section_${section.name}')),
            findsNothing,
            reason: '${section.name} header is gone',
          );
          expect(find.text(section.title), findsNothing);
        }

        final badgeColors = <Color>{};
        for (var i = 0; i < _firstBookInSection.length; i++) {
          final id = _firstBookInSection[i];
          final section = BookSection.values[i];
          final tone = tones[section]!;
          final rowFinder = find.byKey(Key('book_code_row_$id'));
          expect(rowFinder, findsOneWidget);

          final badgeFinder = find.byKey(Key('book_code_badge_$id'));
          final badge = tester.widget<Container>(badgeFinder);
          final badgeColor = (badge.decoration! as BoxDecoration).color;
          expect(badgeColor, tone.container);
          badgeColors.add(badgeColor!);
          final code = tester.widget<Text>(
            find.descendant(of: badgeFinder, matching: find.byType(Text)),
          );
          expect(code.style?.color, tone.onContainer);
        }
        expect(badgeColors.length, BookSection.values.length);

        for (var i = 1; i < _firstBookInSection.length; i++) {
          final previous = tester.getRect(
            find.byKey(Key('book_code_row_${_firstBookInSection[i - 1]}')),
          );
          final current = tester.getRect(
            find.byKey(Key('book_code_row_${_firstBookInSection[i]}')),
          );
          expect(
            current.top,
            greaterThan(previous.top),
            reason: 'row ${_firstBookInSection[i]} should follow canon order',
          );
          // Rows 1 and 6 are neighbours in this one-book-per-section list:
          // the gap between sections is wider than a plain divider.
          if (i == 1) {
            expect(previous.bottom, lessThanOrEqualTo(current.top));
            expect(
              current.top - previous.bottom,
              greaterThanOrEqualTo(16),
              reason: 'a gap separates colour sections',
            );
            expect(
              find.byKey(const Key('book_codes_section_gap_history')),
              findsOneWidget,
            );
          }
        }
        for (final section in BookSection.values.skip(1)) {
          expect(
            find.byKey(Key('book_codes_section_gap_${section.name}')),
            findsOneWidget,
            reason: 'gap before ${section.name}',
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  });
}
