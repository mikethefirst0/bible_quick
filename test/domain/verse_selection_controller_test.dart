import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/verse_selection_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const sampleChapter = <Verse>[
    Verse(bookId: 40, chapter: 6, verse: 31, text: 'Стих 31.'),
    Verse(bookId: 40, chapter: 6, verse: 32, text: 'Стих 32.'),
    Verse(bookId: 40, chapter: 6, verse: 33, text: 'Стих 33.'),
    Verse(bookId: 40, chapter: 6, verse: 34, text: 'Стих 34.'),
    Verse(bookId: 40, chapter: 6, verse: 35, text: 'Стих 35.'),
  ];

  test('toggle adds and removes verses', () {
    final controller = VerseSelectionController();
    expect(controller.hasSelection, isFalse);
    expect(controller.count, 0);

    controller.toggle(33);
    expect(controller.hasSelection, isTrue);
    expect(controller.isSelected(33), isTrue);
    expect(controller.count, 1);

    controller.toggle(34);
    expect(controller.selectedVerseNumbers, <int>{33, 34});

    controller.toggle(33);
    expect(controller.selectedVerseNumbers, <int>{34});
  });

  test('selectOnly replaces existing selection', () {
    final controller = VerseSelectionController(<int>[31, 32]);

    controller.selectOnly(34);

    expect(controller.selectedVerseNumbers, <int>{34});
  });

  test('replaceWith swaps the whole selection', () {
    final controller = VerseSelectionController(<int>[31, 32]);

    final replaced = controller.replaceWith(<int>[33, 34, 35]);

    expect(replaced, <int>{33, 34, 35});
    expect(controller.selectedVerseNumbers, <int>{33, 34, 35});
    expect(controller.isSelected(31), isFalse);

    controller.replaceWith(const <int>[]);
    expect(controller.hasSelection, isFalse);
  });

  test('selectRange handles forward and reverse bounds', () {
    final forward = VerseSelectionController()
      ..selectRange(32, 34, sampleChapter);
    expect(forward.selectedVerseNumbers, <int>{32, 33, 34});

    final reverse = VerseSelectionController()
      ..selectRange(34, 32, sampleChapter);
    expect(reverse.selectedVerseNumbers, <int>{32, 33, 34});
  });

  test(
    'selectedVersesFrom returns sorted matching verses and clear resets',
    () {
      final controller = VerseSelectionController(<int>[35, 32]);
      final selected = controller.selectedVersesFrom(
        sampleChapter.reversed.toList(),
      );

      expect(selected.map((v) => v.verse).toList(), <int>[32, 35]);

      controller.clear();
      expect(controller.hasSelection, isFalse);
      expect(controller.selectedVersesFrom(sampleChapter), isEmpty);
    },
  );
}
