import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/launch_passage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const matthew = Book(
    id: 40,
    code: 'МФ',
    name: 'Матфея',
    chapters: 28,
    abbr: 'Мф',
  );
  const cor1 = Book(
    id: 46,
    code: '1КР',
    name: '1 Коринфянам',
    chapters: 16,
    abbr: '1 Кор',
  );

  group('LaunchPassage', () {
    test('tryFromMap parses valid integer and string maps', () {
      final exact = LaunchPassage.tryFromMap(const <String, Object>{
        'bookId': 40,
        'chapter': 6,
        'verse': 33,
      });
      expect(exact, const LaunchPassage(bookId: 40, chapter: 6, verse: 33));
      expect(exact!.toMap(), const <String, Object>{
        'bookId': 40,
        'chapter': 6,
        'verse': 33,
      });

      final defaultedVerse = LaunchPassage.tryFromMap(const <String, Object?>{
        'bookId': '46',
        'chapter': '13',
        'verse': null,
      });
      expect(
        defaultedVerse,
        const LaunchPassage(bookId: 46, chapter: 13, verse: 1),
      );
    });

    test('tryFromMap rejects null or out-of-range values', () {
      expect(LaunchPassage.tryFromMap(null), isNull);
      expect(
        LaunchPassage.tryFromMap(const <String, Object>{
          'bookId': 0,
          'chapter': 1,
          'verse': 1,
        }),
        isNull,
      );
      expect(
        LaunchPassage.tryFromMap(const <String, Object>{
          'bookId': 67,
          'chapter': 1,
          'verse': 1,
        }),
        isNull,
      );
      expect(
        LaunchPassage.tryFromMap(const <String, Object>{
          'bookId': -5,
          'chapter': 1,
          'verse': 1,
        }),
        isNull,
      );
      expect(
        LaunchPassage.tryFromMap(const <String, Object>{
          'bookId': 'abc',
          'chapter': 1,
          'verse': 1,
        }),
        isNull,
      );
      expect(
        LaunchPassage.tryFromMap(const <String, Object>{
          'bookId': 40,
          'chapter': 0,
          'verse': 1,
        }),
        isNull,
      );
      expect(
        LaunchPassage.tryFromMap(const <String, Object>{
          'bookId': 40,
          'chapter': 1,
          'verse': 0,
        }),
        isNull,
      );
    });

    test('equality and hashCode compare coordinates', () {
      const a = LaunchPassage(bookId: 40, chapter: 5, verse: 3);
      const b = LaunchPassage(bookId: 40, chapter: 5, verse: 3);
      const c = LaunchPassage(bookId: 40, chapter: 5, verse: 4);

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });

    test('static formatters produce widget and shortcut labels cleanly', () {
      expect(LaunchPassage.formatWidgetReference(matthew, 5, 3), 'Мф 5:3');
      expect(LaunchPassage.formatWidgetReference(cor1, 13, 4), '1 Кор 13:4');
      expect(LaunchPassage.formatChapterShortcutShortLabel(matthew, 5), 'Мф 5');
      expect(
        LaunchPassage.formatChapterShortcutShortLabel(cor1, 13),
        '1 Кор 13',
      );
      expect(
        LaunchPassage.formatChapterShortcutLongLabel(matthew, 5),
        'Матфея 5',
      );
      expect(
        LaunchPassage.formatChapterShortcutLongLabel(cor1, 13),
        '1 Коринфянам 13',
      );
      expect(LaunchPassage.chapterShortcutId(46, 13), 'chapter_46_13');
    });
  });
}
