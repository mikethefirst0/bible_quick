import 'package:bib_go/domain/text_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeSearchText', () {
    test('converts to lowercase and maps yo to ye', () {
      expect(normalizeSearchText('Ёж и ВСЁ царствё'), 'еж и все царстве');
    });

    test('strips ASCII and Russian punctuation and collapses whitespace', () {
      expect(
        normalizeSearchText('  «Слово», — сказал... (12)!?  '),
        'слово сказал 12',
      );
      expect(
        normalizeSearchText('строка\nновая\u00A0часть'),
        'строка новая часть',
      );
    });

    test('strips combining acute stress marks without breaking words and keeps Chuvash letters', () {
      expect(
        normalizeSearchText('Ие\u0301гова дал сло\u0301во Бо\u0301га'),
        'иегова дал слово бога',
      );
      expect(normalizeSearchText('Ҫӗнӗ ӳлӗмхине'), 'ҫӗнӗ ӳлӗмхине');
    });

    test('returns empty string for empty or punctuation-only inputs', () {
      expect(normalizeSearchText(''), '');
      expect(normalizeSearchText('   '), '');
      expect(normalizeSearchText('... «» — !?'), '');
    });
  });

  group('tokenizeSearchQuery', () {
    test('returns normalized tokens', () {
      expect(tokenizeSearchQuery('  Ёлка, — Царство! '), <String>[
        'елка',
        'царство',
      ]);
      expect(tokenizeSearchQuery('!!!'), isEmpty);
    });
  });
}
