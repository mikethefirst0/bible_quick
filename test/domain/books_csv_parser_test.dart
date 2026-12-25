import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseBooksCsv', () {
    test('parses assets/books.csv with 66 books, 1189 chapters, and abbr', () {
      final csv = File('assets/books.csv').readAsStringSync();
      final books = parseBooksCsv(csv);

      expect(books, hasLength(66));
      expect(
        books.map((b) => b.id).toList(),
        List<int>.generate(66, (i) => i + 1),
      );
      expect(books.map((b) => b.code).toSet(), hasLength(66));
      expect(books.map((b) => b.abbr).toSet(), hasLength(66));
      expect(books.fold<int>(0, (sum, b) => sum + b.chapters), equals(1189));

      for (final b in books) {
        expect(b.abbr, isNotEmpty);
        expect(b.abbr.endsWith('.'), isFalse, reason: '${b.abbr} has period');
      }

      final byCode = {for (final b in books) b.code: b};
      expect(byCode['БТ']?.id, 1);
      expect(byCode['БТ']?.name, 'Бытие');
      expect(byCode['БТ']?.chapters, 50);
      expect(byCode['БТ']?.abbr, 'Бт');

      expect(byCode['ИХ']?.abbr, 'Исх');

      expect(byCode['1СМ']?.id, 9);
      expect(byCode['1СМ']?.name, '1 Самуила');
      expect(byCode['1СМ']?.chapters, 31);
      expect(byCode['1СМ']?.abbr, '1 Сам');

      expect(byCode['ПС']?.id, 19);
      expect(byCode['ПС']?.name, 'Псалмы');
      expect(byCode['ПС']?.chapters, 150);
      expect(byCode['ПС']?.abbr, 'Пс');

      expect(byCode['АВ']?.id, 31);
      expect(byCode['АВ']?.name, 'Авдий');
      expect(byCode['АВ']?.chapters, 1);
      expect(byCode['АВ']?.abbr, 'Авд');

      expect(byCode['МФ']?.abbr, 'Мф');
      expect(byCode['МР']?.abbr, 'Мк');
      expect(byCode['1КР']?.abbr, '1 Кор');

      expect(byCode['3ИН']?.id, 64);
      expect(byCode['3ИН']?.name, '3 Иоанна');
      expect(byCode['3ИН']?.chapters, 1);
      expect(byCode['3ИН']?.abbr, '3 Ин');

      expect(byCode['ОТ']?.id, 66);
      expect(byCode['ОТ']?.name, 'Откровение');
      expect(byCode['ОТ']?.chapters, 22);
      expect(byCode['ОТ']?.abbr, 'Отк');
    });

    test('handles UTF-8 BOM and CRLF line endings', () {
      const csv =
          '\uFEFFid,code,name_ru,chapters,abbr\r\n1,бт,Бытие,50,Бт\r\n\r\n';
      final books = parseBooksCsv(csv);

      expect(books, hasLength(1));
      expect(books.first.code, 'БТ');
      expect(books.first.name, 'Бытие');
      expect(books.first.chapters, 50);
      expect(books.first.abbr, 'Бт');
    });

    test('throws FormatException on invalid CSV inputs', () {
      expect(() => parseBooksCsv('   \n  '), throwsFormatException);
      expect(
        () => parseBooksCsv('id,code,name_ru,chapters\n1,БТ,Бытие,50'),
        throwsFormatException,
      );
      expect(
        () => parseBooksCsv('id,code,name_ru,chapters,abbr\n1,БТ,Бытие,50'),
        throwsFormatException,
      );
      expect(
        () => parseBooksCsv('id,code,name_ru,chapters,abbr\n0,БТ,Бытие,50,Бт'),
        throwsFormatException,
      );
      expect(
        () => parseBooksCsv('id,code,name_ru,chapters,abbr\n1,БТ,Бытие,0,Бт'),
        throwsFormatException,
      );
      expect(
        () => parseBooksCsv('id,code,name_ru,chapters,abbr\n1,БТ,Бытие,50,   '),
        throwsFormatException,
      );
      expect(
        () => parseBooksCsv(
          'id,code,name_ru,chapters,abbr\n1,БТ,Бытие,50,Бт\n1,ИХ,Исход,40,Исх',
        ),
        throwsFormatException,
      );
      expect(
        () => parseBooksCsv(
          'id,code,name_ru,chapters,abbr\n1,БТ,Бытие,50,Бт\n2,бт,Исход,40,Исх',
        ),
        throwsFormatException,
      );
      expect(
        () => parseBooksCsv(
          'id,code,name_ru,chapters,abbr\n1,БТ,Бытие,50,Бт\n2,ИХ,Исход,40,Бт',
        ),
        throwsFormatException,
      );
    });
  });
}
