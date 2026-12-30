import 'package:bib_go/domain/search_snippet.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('findHighlightRanges', () {
    test('returns original ranges for prefix tokens, yo/ye and stress marks', () {
      const text = 'Всё царствие, и ещё сло\u0301во.';
      final ranges = findHighlightRanges(text, const <String>[
        'все',
        'царств',
        'слово',
      ]);

      expect(
        ranges.map((range) => text.substring(range.start, range.end)),
        <String>['Всё', 'царствие', 'сло\u0301во'],
      );
    });

    test('returns no ranges for empty or punctuation-only queries', () {
      expect(findHighlightRanges('Текст записи', const <String>[]), isEmpty);
      expect(
        findHighlightRanges('Текст записи', const <String>['...', ' — ']),
        isEmpty,
      );
    });
  });

  group('buildHighlightedSnippet', () {
    test('highlights matching word prefixes across case and yo/ye', () {
      const text = '«Царство» и ещё Всё царствие здесь.';
      final snippet = buildHighlightedSnippet(text, const <String>[
        'царств',
        'все',
      ]);

      expect(snippet.text, text);
      final highlighted = snippet.highlights
          .map((r) => snippet.text.substring(r.start, r.end))
          .toList();
      expect(highlighted, <String>['Царство', 'Всё', 'царствие']);
    });

    test('highlights whole word even when it contains combining acute accent U+0301', () {
      const text = 'В начале было сло\u0301во Бо\u0301га.';
      final snippet = buildHighlightedSnippet(text, const <String>[
        'слово',
        'бога',
      ]);
      final highlighted = snippet.highlights
          .map((r) => snippet.text.substring(r.start, r.end))
          .toList();
      expect(highlighted, <String>['сло\u0301во', 'Бо\u0301га']);
    });

    test('centers long verse snippet around first match with ellipses', () {
      final prefix = List<String>.filled(20, 'слово').join(' ');
      final suffix = List<String>.filled(20, 'далее').join(' ');
      final longText = '$prefix искомый $suffix';

      final snippet = buildHighlightedSnippet(longText, const <String>[
        'иском',
      ], maxLength: 50);

      expect(snippet.text.startsWith('…'), isTrue);
      expect(snippet.text.endsWith('…'), isTrue);
      expect(snippet.highlights, hasLength(1));
      final matchText = snippet.text.substring(
        snippet.highlights.first.start,
        snippet.highlights.first.end,
      );
      expect(matchText, 'искомый');
    });
  });
}
