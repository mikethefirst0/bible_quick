import 'package:flutter/services.dart';

import '../domain/books_csv_parser.dart';
import '../domain/models/book.dart';

/// Loads Bible book metadata from bundled CSV assets.
class BooksAssetLoader {
  /// Creates a [BooksAssetLoader].
  const BooksAssetLoader();

  /// Default asset path for the 66-book catalog.
  static const String defaultAssetPath = 'assets/books.csv';

  /// Reads and parses books from [assetPath] using [bundle] (or [rootBundle]).
  Future<List<Book>> load({
    AssetBundle? bundle,
    String assetPath = defaultAssetPath,
  }) async {
    final csv = await (bundle ?? rootBundle).loadString(
      assetPath,
      cache: false,
    );
    return parseBooksCsv(csv);
  }
}
