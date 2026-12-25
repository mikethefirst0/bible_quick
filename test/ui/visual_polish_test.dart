import 'package:bib_go/domain/book_sections.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/verse_of_day.dart';
import 'package:bib_go/ui/widgets/verse_action_menu.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('verse of the day is stable within a day and valid', () {
    final a = verseOfDayFor(DateTime(2026, 12, 25, 8));
    final b = verseOfDayFor(DateTime(2026, 12, 25, 23));
    expect(a, b);
    expect(a.bookId, inInclusiveRange(1, 66));
    final distinct = <Object>{
      for (var d = 0; d < 60; d++) verseOfDayFor(DateTime(2027, 1, 1 + d)),
    };
    expect(distinct.length, greaterThan(20));
    expect(verseOfDayCount, greaterThan(50));
  });

  test('book sections cover the canon', () {
    expect(BookSection.of(1), BookSection.pentateuch);
    expect(BookSection.of(19), BookSection.poetry);
    expect(BookSection.of(39), BookSection.minorProphets);
    expect(BookSection.of(44), BookSection.acts);
    expect(BookSection.of(58), BookSection.paul);
    expect(BookSection.of(65), BookSection.general);
    expect(BookSection.of(66), BookSection.revelation);
  });

  test('reading width and warm filter persist and reset', () {
    final s = const AppSettings().copyWith(
      readingWidth: 5000,
      warmFilter: true,
    );
    expect(s.readingWidth, AppSettings.maxReadingWidth);
    final restored = AppSettings.fromKeyValueMap(s.toKeyValueMap());
    expect(restored.readingWidth, AppSettings.maxReadingWidth);
    expect(restored.warmFilter, isTrue);
    final reset = restored.withDefaultReadingAppearance();
    expect(reset.readingWidth, AppSettings.defaultReadingWidth);
    expect(reset.warmFilter, isFalse);
  });

  testWidgets('verse menu order: translations next to cross-references', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showVerseActionMenu(
              context,
              referenceTitle: 'Ин 3:16',
              showParallelAction: true,
              showCrossReferencesAction: true,
              crossReferenceCount: 3,
              showNoteAction: true,
              showHighlightAction: true,
              showBookmarkAction: true,
              showPinShortcutAction: true,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final keys = <String>[
      'verse_menu_copy',
      'verse_menu_select_multiple',
      'verse_menu_parallel',
      'verse_menu_cross_refs',
      'verse_menu_note',
      'verse_menu_highlight',
      'verse_menu_bookmark',
      'verse_menu_pin_shortcut',
    ];
    final ys = [for (final k in keys) tester.getTopLeft(find.byKey(Key(k))).dy];
    for (var i = 1; i < ys.length; i++) {
      expect(ys[i], greaterThan(ys[i - 1]), reason: keys[i]);
    }
    expect(find.text('Другие переводы'), findsOneWidget);
    expect(find.text('Перекрёстные ссылки (3)'), findsOneWidget);
    expect(find.byType(Divider), findsNWidgets(4));
  });
}
