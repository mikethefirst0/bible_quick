import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/memorization/memorization_catalog.dart';
import 'package:bib_go/domain/memorization/memory_models.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Map<int, Book> booksById;

  setUpAll(() {
    final csv = File('assets/books.csv').readAsStringSync();
    final books = parseBooksCsv(csv);
    booksById = <int, Book>{for (final book in books) book.id: book};
  });

  group('memorization catalog', () {
    test('contains all 9 topics and all 34 numbered truths', () {
      expect(memoryTopics, hasLength(9));
      expect(memoryTopics.map((t) => t.id).toSet(), hasLength(9));

      expect(memoryTruths, hasLength(34));
      for (var n = 1; n <= 34; n++) {
        final matchingTruth = memoryTruths.where((t) => t.number == n).toList();
        expect(matchingTruth, hasLength(1), reason: 'Truth #$n must be unique');
        expect(matchingTruth.first.statement.trim(), isNotEmpty);

        final linkedCards = memoryCardsForTruth(n);
        expect(
          linkedCards.length,
          greaterThanOrEqualTo(2),
          reason: 'Truth #$n should link to at least 2 scripture cards',
        );
      }

      for (final topic in memoryTopics) {
        expect(
          memoryCardsForTopic(topic.id),
          isNotEmpty,
          reason: 'Topic ${topic.id} must have cards',
        );
      }
      expect(memoryCardsForTopic(null), hasLength(memorizationCards.length));
    });

    test('contains 73 unique valid cards matching assets/books.csv bounds', () {
      expect(memorizationCards, hasLength(73));

      final ids = <String>{};
      for (final card in memorizationCards) {
        expect(
          ids.add(card.id),
          isTrue,
          reason: 'Duplicate card ID ${card.id}',
        );

        final book = booksById[card.bookId];
        expect(book, isNotNull, reason: 'Unknown bookId ${card.bookId}');
        expect(
          card.chapter,
          inInclusiveRange(1, book!.chapters),
          reason: 'Chapter out of bounds for ${card.id}',
        );
        expect(card.verses, isNotEmpty);
        for (var i = 0; i < card.verses.length; i++) {
          expect(card.verses[i], greaterThanOrEqualTo(1));
          if (i > 0) {
            expect(
              card.verses[i],
              greaterThan(card.verses[i - 1]),
              reason: 'Verses must be strictly increasing for ${card.id}',
            );
          }
        }
        expect(card.topicIds, isNotEmpty);
        expect(card.truthNumbers, hasLength(card.truthSummaries.length));
        expect(
          card.id,
          '${card.bookId}_${card.chapter}_${card.verses.join('-')}',
        );
      }
    });

    test('formats compact and discontiguous verse references accurately', () {
      MemoryCard byId(String id) =>
          memorizationCards.firstWhere((c) => c.id == id);

      final tim2 = booksById[55]!;
      expect(byId('55_3_1-2-3-4-5').formatReference(tim2), '2 Тим 3:1-5');

      final matthew = booksById[40]!;
      expect(byId('40_24_3-7-8').formatReference(matthew), 'Мф 24:3, 7-8');
      expect(byId('40_19_4-5-6-9').formatReference(matthew), 'Мф 19:4-6, 9');

      final cor1 = booksById[46]!;
      expect(byId('46_11_3').formatReference(cor1), '1 Кор 11:3');

      final gen = booksById[1]!;
      expect(
        MemoryCard(
          id: '1_1_1',
          bookId: 1,
          chapter: 1,
          verses: const <int>[1],
          topicIds: const <MemoryTopicId>[MemoryTopicId.god],
          truthNumbers: const <int>[10],
          truthSummaries: const <String>['Тест'],
        ).formatReference(gen),
        'Бт 1:1',
      );
    });
  });
}
