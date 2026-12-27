import 'dart:async';

import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../domain/custom_bible_epub_parser.dart';
import '../domain/epub_import_models.dart';
import '../domain/epub_parser.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/book.dart';
import '../domain/models/footnote.dart';
import '../domain/models/heading.dart';
import '../domain/models/verse.dart';
import 'bible_database.dart';
import 'books_asset_loader.dart';
import 'epub_parse_runner.dart';

export '../domain/epub_import_models.dart';

/// EPUB layout parser used for [translation], or `null` for the JW layout.
CustomEpubFormat? customEpubFormatFor(BibleTranslation translation) =>
    switch (translation) {
      BibleTranslation.vostochniy => CustomEpubFormat.vostochniy,
      BibleTranslation.srp => CustomEpubFormat.srp,
      _ => null,
    };

/// Imports a user-supplied EPUB file into SQLite using [Isolate.run].
class EpubImporter {
  /// Creates an [EpubImporter] backed by [_db].
  const EpubImporter(this._db, {BooksAssetLoader? booksAssetLoader})
    : _booksAssetLoader = booksAssetLoader ?? const BooksAssetLoader();

  final Database _db;
  final BooksAssetLoader _booksAssetLoader;

  /// Parses an EPUB file at [epubFilePath] inside a background worker and stores
  /// all books and verses in SQLite inside a single transaction.
  Future<EpubImportReport> importFile(
    String epubFilePath, {
    BibleTranslation translation = BibleTranslation.nwt,
    List<Book>? expectedBooks,
    AssetBundle? bundle,
    void Function(EpubImportProgress)? onProgress,
  }) async {
    final referenceBooks =
        expectedBooks ?? await _booksAssetLoader.load(bundle: bundle);

    final parsed = await parseEpubFileInBackground(
      epubFilePath,
      referenceBooks,
      allowPartialBooks: translation == BibleTranslation.nwtCv,
      customFormat: customEpubFormatFor(translation),
      onProgress: onProgress,
    );

    return _persistParsedEpub(
      parsed,
      translation: translation,
      onProgress: onProgress,
    );
  }

  /// Parses raw [epubBytes] inside a background worker and stores all books and
  /// verses in SQLite inside a single transaction.
  Future<EpubImportReport> importBytes(
    Uint8List epubBytes, {
    BibleTranslation translation = BibleTranslation.nwt,
    List<Book>? expectedBooks,
    AssetBundle? bundle,
    void Function(EpubImportProgress)? onProgress,
  }) async {
    final referenceBooks =
        expectedBooks ?? await _booksAssetLoader.load(bundle: bundle);

    final parsed = await parseEpubBytesInBackground(
      epubBytes,
      referenceBooks,
      allowPartialBooks: translation == BibleTranslation.nwtCv,
      customFormat: customEpubFormatFor(translation),
      onProgress: onProgress,
    );

    return _persistParsedEpub(
      parsed,
      translation: translation,
      onProgress: onProgress,
    );
  }

  Future<EpubImportReport> _persistParsedEpub(
    ParsedEpub parsed, {
    required BibleTranslation translation,
    void Function(EpubImportProgress)? onProgress,
  }) async {
    await _saveToDatabase(
      parsed,
      translation: translation,
      onProgress: onProgress,
    );

    onProgress?.call(
      EpubImportProgress(
        stage: EpubImportStage.completed,
        current: parsed.chaptersCount,
        total: parsed.chaptersCount,
        message: 'Import completed.',
      ),
    );

    return EpubImportReport(
      booksCount: parsed.books.length,
      chaptersCount: parsed.chaptersCount,
      versesCount: parsed.verses.length,
      missingVerses: parsed.missingVerses,
      footnotesCount: parsed.footnotes.length,
      headingsCount: parsed.headings.length,
    );
  }

  Future<void> _saveToDatabase(
    ParsedEpub parsed, {
    required BibleTranslation translation,
    void Function(EpubImportProgress)? onProgress,
  }) async {
    final versesByBook = <int, List<Verse>>{};
    for (final verse in parsed.verses) {
      (versesByBook[verse.bookId] ??= <Verse>[]).add(verse);
    }
    final footnotesByBook = <int, List<Footnote>>{};
    for (final footnote in parsed.footnotes) {
      (footnotesByBook[footnote.bookId] ??= <Footnote>[]).add(footnote);
    }
    final headingsByBook = <int, List<Heading>>{};
    for (final heading in parsed.headings) {
      (headingsByBook[heading.bookId] ??= <Heading>[]).add(heading);
    }

    await _db.transaction((txn) async {
      // Clear only the target translation verses on re-import so other
      // translations, bookmarks, notes, highlights, and progress stay intact.
      await txn.delete(
        BibleDatabase.versesTable,
        where: 'translation = ?',
        whereArgs: <Object>[translation.id],
      );
      // Footnotes are replaced together with the translation's verses; a
      // translation without footnotes (e.g. custom layouts) ends up with none.
      await txn.delete(
        BibleDatabase.footnotesTable,
        where: 'translation = ?',
        whereArgs: <Object>[translation.id],
      );
      // Headings are likewise tied to the translation's verses.
      await txn.delete(
        BibleDatabase.headingsTable,
        where: 'translation = ?',
        whereArgs: <Object>[translation.id],
      );

      if (translation == BibleTranslation.nwt) {
        final booksBatch = txn.batch();
        for (final book in parsed.books) {
          booksBatch.rawInsert(
            '''
            INSERT INTO ${BibleDatabase.booksTable} (id, code, name, chapters, abbr)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(id) DO UPDATE SET
              code = excluded.code,
              name = excluded.name,
              chapters = excluded.chapters,
              abbr = excluded.abbr
            ''',
            <Object>[book.id, book.code, book.name, book.chapters, book.abbr],
          );
        }
        await booksBatch.commit(noResult: true);
      }

      var savedBooks = 0;
      final totalBooks = parsed.books.length;
      for (final book in parsed.books) {
        final bookVerses = versesByBook[book.id] ?? const <Verse>[];
        if (bookVerses.isNotEmpty) {
          final versesBatch = txn.batch();
          for (final verse in bookVerses) {
            versesBatch.insert(BibleDatabase.versesTable, <String, Object?>{
              ...verse.toMap(),
              'translation': translation.id,
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
          await versesBatch.commit(noResult: true);
        }

        final bookFootnotes = footnotesByBook[book.id] ?? const <Footnote>[];
        if (bookFootnotes.isNotEmpty) {
          final footnotesBatch = txn.batch();
          for (final footnote in bookFootnotes) {
            footnotesBatch.insert(
              BibleDatabase.footnotesTable,
              <String, Object?>{
                ...footnote.toMap(),
                'translation': translation.id,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
          await footnotesBatch.commit(noResult: true);
        }

        final bookHeadings = headingsByBook[book.id] ?? const <Heading>[];
        if (bookHeadings.isNotEmpty) {
          final headingsBatch = txn.batch();
          for (final heading in bookHeadings) {
            headingsBatch.insert(
              BibleDatabase.headingsTable,
              <String, Object?>{
                ...heading.toMap(),
                'translation': translation.id,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
          await headingsBatch.commit(noResult: true);
        }

        savedBooks++;
        onProgress?.call(
          EpubImportProgress(
            stage: EpubImportStage.savingToDatabase,
            current: savedBooks,
            total: totalBooks,
            message: 'Saved ${book.name}',
          ),
        );
      }
    });
  }
}
