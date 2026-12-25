import 'package:bib_go/domain/search_query.dart';
import 'package:bib_go/domain/text_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('stemRussianWord', () {
    test('strips common endings and keeps stems of 3+ letters', () {
      expect(stemRussianWord('сотворил'), 'сотвор');
      expect(stemRussianWord('любовь'), 'любов');
      expect(stemRussianWord('грехи'), 'грех');
      expect(stemRussianWord('бог'), 'бог');
      expect(stemRussianWord('спасаться'), 'спас');
    });

    test('fleeting vowel variant links любовь and любви', () {
      expect(
        russianStemVariants('любовь'),
        containsAll(<String>['любов', 'любв']),
      );
      expect(russianStemVariants('любви'), contains('любов'));
      expect(russianStemVariants('отцы'), contains('отец'));
      expect(russianStemVariants('отец'), containsAll(<String>['отец', 'отц']));
    });
  });

  group('CompiledSearchQuery', () {
    test('returns null for input without words', () {
      expect(CompiledSearchQuery.compile('  ,.!  '), isNull);
    });

    test('matches different word forms', () {
      final q = CompiledSearchQuery.compile('любовь')!;
      expect(
        q.matchesNormalized(normalizeSearchText('Бог есть любовь')),
        isTrue,
      );
      expect(
        q.matchesNormalized(normalizeSearchText('нет больше любви')),
        isTrue,
      );
      expect(
        q.matchesNormalized(normalizeSearchText('живите в любови')),
        isTrue,
      );
      expect(
        q.matchesNormalized(normalizeSearchText('Бог есть свет')),
        isFalse,
      );
    });

    test('plain prefix mode does not expand word forms', () {
      final q = CompiledSearchQuery.compile('любовь', allWordForms: false)!;
      expect(q.matchesNormalized('нет больше любви'), isFalse);
      expect(q.matchesNormalized('бог есть любовь'), isTrue);
    });

    test('short words match exactly, not as prefix', () {
      final q = CompiledSearchQuery.compile('в начале')!;
      expect(q.matchesNormalized('в начале сотворил бог'), isTrue);
      expect(q.matchesNormalized('вначале было слово'), isFalse);
    });

    test('quoted phrase requires exact adjacent words', () {
      final q = CompiledSearchQuery.compile('"бог есть любовь"')!;
      expect(q.matchesNormalized('ибо бог есть любовь'), isTrue);
      expect(q.matchesNormalized('бог есть и любовь'), isFalse);
      expect(q.toFts4Match(), contains('"бог есть любовь"'));
    });

    test('FTS4 expression groups word-form variants with OR', () {
      final q = CompiledSearchQuery.compile('любовь бога')!;
      expect(q.toFts4Match(), 'любов* OR любв* бог*');
    });

    test(
      'ranking prefers exact phrase, then proximity, then shorter verse',
      () {
        final q = CompiledSearchQuery.compile('бог любовь')!;
        final phrase = q.score('ибо бог любовь');
        final near = q.score('бог есть любовь');
        final far = q.score(
          'бог сказал многое и потом через долгое время пришла любовь',
        );
        expect(phrase, greaterThan(near));
        expect(near, greaterThan(far));
      },
    );

    test('findMatches highlights inflected forms in display text', () {
      final q = CompiledSearchQuery.compile('любовь')!;
      const text = 'Нет больше той любви, как если кто положит душу.';
      final ranges = q.findMatches(text);
      expect(ranges, hasLength(1));
      expect(text.substring(ranges.single.start, ranges.single.end), 'любви');
    });

    test('findMatches handles ё and stress marks', () {
      final q = CompiledSearchQuery.compile('еще')!;
      const text = 'И ещё сло\u0301во.';
      final ranges = q.findMatches(text);
      expect(text.substring(ranges.single.start, ranges.single.end), 'ещё');
    });
  });
}
