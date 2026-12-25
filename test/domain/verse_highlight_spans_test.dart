import 'package:bib_go/domain/models/verse_highlight.dart';
import 'package:bib_go/domain/verse_highlight_spans.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VerseHighlight', () {
    test('round-trips SQLite map and resolves HighlightColor safely', () {
      const original = VerseHighlight(
        id: 12,
        bookId: 40,
        chapter: 6,
        verse: 33,
        startOffset: 3,
        endOffset: 10,
        color: HighlightColor.green,
        createdAt: 1700000000000,
      );

      final roundTripped = VerseHighlight.fromMap(original.toMap());
      expect(roundTripped, equals(original));

      expect(HighlightColor.fromStorageKey(null), HighlightColor.yellow);
      expect(HighlightColor.fromStorageKey('BLUE'), HighlightColor.blue);
      expect(HighlightColor.fromStorageKey('unknown'), HighlightColor.yellow);
    });

    test(
      'extractExcerpt clamps bounds cleanly without throwing RangeError',
      () {
        const text = 'Синтетический текст стиха';
        const valid = VerseHighlight(
          bookId: 40,
          chapter: 6,
          verse: 33,
          startOffset: 0,
          endOffset: 13,
          color: HighlightColor.yellow,
          createdAt: 1,
        );
        expect(valid.extractExcerpt(text), 'Синтетический');

        const outOfBounds = VerseHighlight(
          bookId: 40,
          chapter: 6,
          verse: 33,
          startOffset: -5,
          endOffset: 999,
          color: HighlightColor.pink,
          createdAt: 1,
        );
        expect(outOfBounds.extractExcerpt(text), text);

        const inverted = VerseHighlight(
          bookId: 40,
          chapter: 6,
          verse: 33,
          startOffset: 15,
          endOffset: 5,
          color: HighlightColor.blue,
          createdAt: 1,
        );
        expect(inverted.extractExcerpt(text), isEmpty);
      },
    );
  });

  group('tokenizeVerseWords & buildVerseHighlightSegments', () {
    test(
      'tokenizes Cyrillic words and punctuation with exact UTF-16 offsets',
      () {
        const text = 'Слова,  свет   и мир!';
        final tokens = tokenizeVerseWords(text);

        expect(tokens.map((t) => t.text).toList(), <String>[
          'Слова,',
          'свет',
          'и',
          'мир!',
        ]);
        for (final token in tokens) {
          expect(text.substring(token.start, token.end), token.text);
        }
        expect(tokenizeVerseWords(''), isEmpty);
      },
    );

    test(
      'builds disjoint and overlapping highlight segments deterministically',
      () {
        const text = 'Первый второй третий четвёртый';
        expect(
          buildVerseHighlightSegments(text, const <VerseHighlight>[]),
          const <VerseTextSegment>[
            VerseTextSegment(text: text, start: 0, end: text.length),
          ],
        );

        // Older yellow [0..13] overlapped by newer green [7..20] -> yellow [0..7], green [7..20], plain [20..30]
        const olderYellow = VerseHighlight(
          id: 1,
          bookId: 40,
          chapter: 6,
          verse: 33,
          startOffset: 0,
          endOffset: 13,
          color: HighlightColor.yellow,
          createdAt: 1000,
        );
        const newerGreen = VerseHighlight(
          id: 2,
          bookId: 40,
          chapter: 6,
          verse: 33,
          startOffset: 7,
          endOffset: 20,
          color: HighlightColor.green,
          createdAt: 2000,
        );
        // Out-of-bounds highlight should clamp cleanly
        const purpleTail = VerseHighlight(
          id: 3,
          bookId: 40,
          chapter: 6,
          verse: 33,
          startOffset: 21,
          endOffset: 500,
          color: HighlightColor.purple,
          createdAt: 3000,
        );

        final segments = buildVerseHighlightSegments(
          text,
          const <VerseHighlight>[newerGreen, olderYellow, purpleTail],
        );

        expect(segments, const <VerseTextSegment>[
          VerseTextSegment(
            text: 'Первый ',
            start: 0,
            end: 7,
            color: HighlightColor.yellow,
          ),
          VerseTextSegment(
            text: 'второй третий',
            start: 7,
            end: 20,
            color: HighlightColor.green,
          ),
          VerseTextSegment(text: ' ', start: 20, end: 21, color: null),
          VerseTextSegment(
            text: 'четвёртый',
            start: 21,
            end: 30,
            color: HighlightColor.purple,
          ),
        ]);
      },
    );
  });
}
