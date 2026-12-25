import 'dart:convert';

import 'models/book.dart';

const String _expectedHeader = 'id,code,name_ru,chapters,abbr';

/// Parses `assets/books.csv` content into a validated list of [Book]s.
List<Book> parseBooksCsv(String csvContent) {
  final stripped = csvContent.startsWith('\uFEFF')
      ? csvContent.substring(1)
      : csvContent;
  final lines = const LineSplitter()
      .convert(stripped)
      .where((line) => line.trim().isNotEmpty)
      .toList();

  if (lines.isEmpty) {
    throw const FormatException('Books CSV is empty.');
  }

  final header = lines.first.trim();
  if (header != _expectedHeader) {
    throw FormatException(
      'Invalid books CSV header: "$header". Expected "$_expectedHeader".',
    );
  }

  final books = <Book>[];
  final seenIds = <int>{};
  final seenCodes = <String>{};
  final seenAbbrs = <String>{};

  for (var i = 1; i < lines.length; i++) {
    final rowNumber = i + 1;
    final parts = lines[i].split(',');
    if (parts.length != 5) {
      throw FormatException(
        'Invalid column count on row $rowNumber: expected 5, got ${parts.length}.',
      );
    }

    final id = int.tryParse(parts[0].trim());
    if (id == null || id <= 0) {
      throw FormatException(
        'Invalid book id on row $rowNumber: "${parts[0]}".',
      );
    }

    final code = parts[1].trim().toUpperCase();
    if (code.isEmpty) {
      throw FormatException('Empty book code on row $rowNumber.');
    }

    final name = parts[2].trim();
    if (name.isEmpty) {
      throw FormatException('Empty book name on row $rowNumber.');
    }

    final chapters = int.tryParse(parts[3].trim());
    if (chapters == null || chapters <= 0) {
      throw FormatException(
        'Invalid chapter count on row $rowNumber: "${parts[3]}".',
      );
    }

    final abbr = parts[4].trim();
    if (abbr.isEmpty) {
      throw FormatException('Empty book abbreviation on row $rowNumber.');
    }

    if (!seenIds.add(id)) {
      throw FormatException('Duplicate book id $id on row $rowNumber.');
    }
    if (!seenCodes.add(code)) {
      throw FormatException('Duplicate book code "$code" on row $rowNumber.');
    }
    if (!seenAbbrs.add(abbr)) {
      throw FormatException(
        'Duplicate book abbreviation "$abbr" on row $rowNumber.',
      );
    }

    books.add(
      Book(id: id, code: code, name: name, chapters: chapters, abbr: abbr),
    );
  }

  return List<Book>.unmodifiable(books);
}
