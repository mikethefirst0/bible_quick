import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../domain/book_catalog_translation.dart';
import '../domain/book_code_search.dart';
import '../domain/input_controller.dart';
import '../domain/memorization/memory_models.dart';
import '../domain/memorization/memory_progress.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/bible_record.dart';
import '../domain/models/bible_translation.dart';
import '../domain/models/book.dart';
import '../domain/models/bookmark.dart';
import '../domain/models/footnote.dart';
import '../domain/models/heading.dart';
import '../domain/models/recent_passage.dart';
import '../domain/models/search_hit.dart';
import '../domain/models/verse.dart';
import '../domain/models/verse_highlight.dart';
import '../domain/search_query.dart';
import '../domain/study_notes_exporter.dart';
import '../domain/text_normalizer.dart';
import '../domain/versification_mapper.dart';
import 'bible_database.dart';
import 'books_asset_loader.dart';

/// Repository for querying Bible books, verses, bookmarks, and search results.
class BibleRepository {
  /// Creates a [BibleRepository] backed by [_db].
  BibleRepository(this._db);

  final Database _db;

  /// Maximum number of chapters kept in the in-memory chapter cache.
  static const int chapterCacheCapacity = 16;

  final Map<String, Future<List<Verse>>> _chapterFutures =
      <String, Future<List<Verse>>>{};
  final Map<String, List<Verse>> _chapterValues = <String, List<Verse>>{};

  static String _chapterKey(
    BibleTranslation translation,
    int bookId,
    int chapter,
  ) => '${translation.id}:$bookId:$chapter';

  /// Starts loading [chapter] of [bookId] in the background so a following
  /// [getChapter] call resolves from memory.
  void prefetchChapter(
    int bookId,
    int chapter, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) {
    if (chapter < 1) {
      return;
    }
    getChapter(bookId, chapter, translation: translation).ignore();
  }

  /// Returns the already-loaded verses of a chapter, or `null` when the
  /// chapter is not (yet) in the cache.
  List<Verse>? peekChapter(
    int bookId,
    int chapter, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) => _chapterValues[_chapterKey(translation, bookId, chapter)];

  /// Drops every cached chapter (call after verses are replaced).
  void clearChapterCache() {
    _cacheGeneration++;
    _chapterFutures.clear();
    _chapterValues.clear();
  }

  /// Upserts [books] in a single SQLite transaction without deleting existing rows.
  Future<void> seedBooks(List<Book> books) async {
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final book in books) {
        batch.rawInsert(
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
      await batch.commit(noResult: true);
    });
  }

  /// Loads books from `assets/books.csv` and seeds the `books` table.
  Future<void> loadBooksFromAssets({
    BooksAssetLoader? loader,
    AssetBundle? bundle,
  }) async {
    final books = await (loader ?? const BooksAssetLoader()).load(
      bundle: bundle,
    );
    await seedBooks(books);
  }

  /// Returns all books ordered by canonical [Book.id].
  Future<List<Book>> getAllBooks() async {
    final rows = await _db.query(BibleDatabase.booksTable, orderBy: 'id ASC');
    return rows.map(Book.fromMap).toList(growable: false);
  }

  /// Returns a book by canonical [id], or `null` if not found.
  Future<Book?> getBookById(int id) async {
    final rows = await _db.query(
      BibleDatabase.booksTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Book.fromMap(rows.first);
  }

  /// Returns a book by exact [code] (case-insensitive, trimmed), or `null`.
  Future<Book?> getBookByCode(String code) async {
    final normalized = normalizeBookCode(code);
    if (normalized.isEmpty) {
      return null;
    }

    final rows = await _db.query(
      BibleDatabase.booksTable,
      where: 'code = ?',
      whereArgs: <Object>[normalized],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Book.fromMap(rows.first);
  }

  /// Returns all books whose code starts with [prefix], ordered by [Book.id].
  Future<List<Book>> findBooksByCodePrefix(String prefix) async {
    final books = await getAllBooks();
    return BookCodeSearch.filterByPrefix(books, prefix);
  }

  /// Searches books by [prefix] and returns matching books and next letters.
  Future<BookPrefixSearchResult> searchBooksByCodePrefix(String prefix) async {
    final books = await getAllBooks();
    return BookCodeSearch.searchPrefix(books, prefix);
  }

  /// Returns all verses of [chapter] in [bookId] for [translation], ordered
  /// ascending by verse number.
  Future<List<Verse>> getChapter(
    int bookId,
    int chapter, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) {
    final key = _chapterKey(translation, bookId, chapter);
    final cached = _chapterFutures.remove(key);
    if (cached != null) {
      _chapterFutures[key] = cached;
      return cached;
    }
    final generation = _cacheGeneration;
    final future = _queryChapter(bookId, chapter, translation);
    _chapterFutures[key] = future;
    future.then(
      (verses) {
        if (generation == _cacheGeneration &&
            identical(_chapterFutures[key], future)) {
          _chapterValues[key] = verses;
        }
      },
      onError: (Object _) {
        if (identical(_chapterFutures[key], future)) {
          _chapterFutures.remove(key);
          _chapterValues.remove(key);
        }
      },
    );
    while (_chapterFutures.length > chapterCacheCapacity) {
      final oldest = _chapterFutures.keys.first;
      _chapterFutures.remove(oldest);
      _chapterValues.remove(oldest);
    }
    return future;
  }

  int _cacheGeneration = 0;

  Future<List<Verse>> _queryChapter(
    int bookId,
    int chapter,
    BibleTranslation translation,
  ) async {
    final rows = await _db.query(
      BibleDatabase.versesTable,
      where: 'translation = ? AND book_id = ? AND chapter = ?',
      whereArgs: <Object>[translation.id, bookId, chapter],
      orderBy: 'verse ASC',
    );
    return rows.map(Verse.fromMap).toList(growable: false);
  }

  /// Returns all footnotes of [chapter] in [bookId] for [translation],
  /// ordered by verse, inline marker position (`offset IS NULL` last), then
  /// note number.
  Future<List<Footnote>> getChapterFootnotes(
    int bookId,
    int chapter, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) async {
    final rows = await _db.query(
      BibleDatabase.footnotesTable,
      where: 'translation = ? AND book_id = ? AND chapter = ?',
      whereArgs: <Object>[translation.id, bookId, chapter],
      orderBy:
          'verse ASC, CASE WHEN offset IS NULL THEN 1 ELSE 0 END ASC, '
          'offset ASC, note_number ASC',
    );
    return rows.map(Footnote.fromMap).toList(growable: false);
  }

  /// Returns all headings of [chapter] in [bookId] for [translation], ordered
  /// by their document-order anchor ([Heading.afterVerse]) then [Heading.order].
  Future<List<Heading>> getChapterHeadings(
    int bookId,
    int chapter, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) async {
    final rows = await _db.query(
      BibleDatabase.headingsTable,
      where: 'translation = ? AND book_id = ? AND chapter = ?',
      whereArgs: <Object>[translation.id, bookId, chapter],
      orderBy: 'after_verse ASC, ord ASC',
    );
    return rows.map(Heading.fromMap).toList(growable: false);
  }

  /// Returns a single verse identified by ([bookId], [chapter], [verse]).
  Future<Verse?> getVerse(
    int bookId,
    int chapter,
    int verse, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) async {
    final rows = await _db.query(
      BibleDatabase.versesTable,
      where: 'translation = ? AND book_id = ? AND chapter = ? AND verse = ?',
      whereArgs: <Object>[translation.id, bookId, chapter, verse],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Verse.fromMap(rows.first);
  }

  /// Returns the verse at zero-based [index] in canonical order
  /// (`book_id`, `chapter`, `verse`) of [translation], or `null` when [index]
  /// is negative or out of range.
  Future<Verse?> getVerseAtIndex(
    int index, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) async {
    if (index < 0) {
      return null;
    }
    final rows = await _db.query(
      BibleDatabase.versesTable,
      where: 'translation = ?',
      whereArgs: <Object>[translation.id],
      orderBy: 'book_id ASC, chapter ASC, verse ASC',
      limit: 1,
      offset: index,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Verse.fromMap(rows.first);
  }

  /// Returns a random verse of [translation] or `null` when none is imported.
  ///
  /// [random] may be provided for deterministic tests.
  Future<Verse?> getRandomVerse({
    BibleTranslation translation = BibleTranslation.nwt,
    Random? random,
  }) async {
    final count = await getVersesCount(translation: translation);
    if (count <= 0) {
      return null;
    }
    final index = (random ?? Random()).nextInt(count);
    return getVerseAtIndex(index, translation: translation);
  }

  /// Returns `true` if verses exist in SQLite (either for [translation] when
  /// specified, or for any translation when `null`).
  Future<bool> hasImportedVerses({BibleTranslation? translation}) async {
    final rows = await _db.query(
      BibleDatabase.versesTable,
      columns: const <String>['book_id'],
      where: translation != null ? 'translation = ?' : null,
      whereArgs: translation != null ? <Object>[translation.id] : null,
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Returns all [BibleTranslation]s that currently have at least one verse in
  /// SQLite, preserving enum order.
  Future<Set<BibleTranslation>> getImportedTranslations() async {
    final rows = await _db.rawQuery(
      'SELECT DISTINCT translation FROM ${BibleDatabase.versesTable}',
    );
    final present = <String>{
      for (final row in rows)
        if (row['translation'] is String) row['translation'] as String,
    };
    final imported = <BibleTranslation>{
      for (final translation in BibleTranslation.values)
        if (present.contains(translation.id)) translation,
    };
    return Set<BibleTranslation>.unmodifiable(imported);
  }

  /// Returns the total number of verses stored in SQLite (filtered by
  /// [translation] when provided).
  Future<int> getVersesCount({BibleTranslation? translation}) async {
    final rows = await _db.rawQuery(
      translation != null
          ? 'SELECT COUNT(*) AS cnt FROM ${BibleDatabase.versesTable} WHERE translation = ?'
          : 'SELECT COUNT(*) AS cnt FROM ${BibleDatabase.versesTable}',
      translation != null ? <Object>[translation.id] : null,
    );
    final raw = rows.first['cnt'];
    return raw is int ? raw : int.tryParse('$raw') ?? 0;
  }

  /// Computes the maximum verse number stored for each `(bookId, chapter)` in
  /// [translation].
  Future<ChapterVerseCounts> getMaxVersesByChapter({
    BibleTranslation translation = BibleTranslation.nwt,
  }) async {
    final rows = await _db.rawQuery(
      '''
      SELECT book_id, chapter, MAX(verse) AS max_verse
      FROM ${BibleDatabase.versesTable}
      WHERE translation = ?
      GROUP BY book_id, chapter
      ''',
      <Object>[translation.id],
    );
    final map = <({int bookId, int chapter}), int>{};
    for (final row in rows) {
      final bookId = row['book_id'] as int?;
      final chapter = row['chapter'] as int?;
      final rawMax = row['max_verse'];
      final maxVerse = rawMax is int ? rawMax : int.tryParse('$rawMax');
      if (bookId != null &&
          chapter != null &&
          maxVerse != null &&
          bookId >= 1 &&
          chapter >= 1 &&
          maxVerse >= 1) {
        map[(bookId: bookId, chapter: chapter)] = maxVerse;
      }
    }
    return ChapterVerseCounts.unmodifiable(map);
  }

  /// Replaces all stored verses belonging to [translation] atomically.
  Future<void> replaceTranslationVerses(
    BibleTranslation translation,
    List<Verse> verses,
  ) async {
    clearChapterCache();
    await _db.transaction((txn) async {
      await txn.delete(
        BibleDatabase.versesTable,
        where: 'translation = ?',
        whereArgs: <Object>[translation.id],
      );

      const chunkSize = 2000;
      for (var i = 0; i < verses.length; i += chunkSize) {
        final chunk = verses.sublist(
          i,
          (i + chunkSize).clamp(0, verses.length),
        );
        final batch = txn.batch();
        for (final verse in chunk) {
          batch.insert(BibleDatabase.versesTable, <String, Object?>{
            ...verse.toMap(),
            'translation': translation.id,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await batch.commit(noResult: true);
      }
    });
  }

  /// Returns whether the `verses_fts` virtual table is available in SQLite.
  bool? _ftsAvailable;
  final Map<BibleTranslation, Map<int, Book>> _searchBooks =
      <BibleTranslation, Map<int, Book>>{};

  Future<bool> _ftsAvailableCached() async =>
      _ftsAvailable ??= await isFts4Available();

  Future<Map<int, Book>> _searchBooksFor(BibleTranslation translation) async {
    final cached = _searchBooks[translation];
    if (cached != null) return cached;
    final books = await getAllBooks();
    return _searchBooks[translation] = <int, Book>{
      for (final b in books) b.id: localizeBookForTranslation(b, translation),
    };
  }

  /// Join of the FTS index with `verses`, index first.
  ///
  /// `CROSS JOIN` pins the join order in SQLite. With `INNER JOIN` the planner
  /// iterates `verses` and re-runs the whole MATCH for each of ~31k verses:
  /// 31 s instead of 24 ms for one word on a desktop.
  @visibleForTesting
  static const String ftsVersesJoin =
      '${BibleDatabase.versesFtsTable} '
      'CROSS JOIN ${BibleDatabase.versesTable} v '
      'ON v.rowid = ${BibleDatabase.versesFtsTable}.docid';

  /// Whether the FTS4 index exists in this database.
  Future<bool> isFts4Available() async {
    final rows = await _db.query(
      'sqlite_master',
      columns: const <String>['name'],
      where: 'type = ? AND name = ?',
      whereArgs: const <Object>['table', BibleDatabase.versesFtsTable],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Searches normalized verse text by word prefix (`ё=е`, case-insensitive,
  /// ignoring punctuation), scoped to [translation], using SQLite FTS4 when
  /// available or `LIKE` on `verses.text_norm` as fallback.
  Future<List<SearchHit>> searchVerses(
    String query, {
    int limit = 100,
    int offset = 0,
    bool forceLikeFallback = false,
    BibleTranslation translation = BibleTranslation.nwt,
  }) async {
    final tokens = tokenizeSearchQuery(query);
    if (tokens.isEmpty) {
      return const <SearchHit>[];
    }

    if (!forceLikeFallback && await isFts4Available()) {
      try {
        final ftsQuery = tokens.map((token) => '$token*').join(' ');
        final rows = await _db.rawQuery(
          '''
          SELECT v.book_id, v.chapter, v.verse, v.text, v.text_norm,
                 b.id AS b_id, b.code AS b_code, b.name AS b_name,
                 b.chapters AS b_chapters, b.abbr AS b_abbr
          FROM $ftsVersesJoin
          INNER JOIN ${BibleDatabase.booksTable} b ON b.id = v.book_id
          WHERE ${BibleDatabase.versesFtsTable}.text_norm MATCH ?
            AND v.translation = ?
          ORDER BY v.book_id ASC, v.chapter ASC, v.verse ASC
          LIMIT ? OFFSET ?
          ''',
          <Object>[ftsQuery, translation.id, limit, offset],
        );
        return rows
            .map((row) => _mapSearchHitRow(row, translation: translation))
            .toList(growable: false);
      } catch (_) {
        // Fall through to LIKE fallback on engines with FTS4 query quirks.
      }
    }

    return _searchVersesWithLike(
      tokens,
      limit: limit,
      offset: offset,
      translation: translation,
    );
  }

  /// Runs [query] against the full-text index and returns every matching
  /// verse (up to [maxCandidates]) ordered by relevance, then canonically.
  ///
  /// Uses FTS4 when available and a `LIKE` scan otherwise; both paths are
  /// verified with [CompiledSearchQuery.matchesNormalized] so results and
  /// highlights always agree.
  Future<List<SearchHit>> searchVersesRanked(
    CompiledSearchQuery query, {
    BibleTranslation translation = BibleTranslation.nwt,
    SearchScope scope = SearchScope.all,
    bool forceLikeFallback = false,
    // Above the verse count of any single translation (~31.2k), so frequent
    // words are never silently truncated before ranking.
    int maxCandidates = 40000,
  }) async {
    List<Map<String, Object?>>? rows;
    // Only coordinates + display text cross the platform channel; book rows
    // come from an in-memory cache and text_norm is recomputed in Dart.
    const selectColumns = 'v.book_id, v.chapter, v.verse, v.text';
    final booksById = await _searchBooksFor(translation);
    if (!forceLikeFallback && await _ftsAvailableCached()) {
      try {
        rows = await _db.rawQuery(
          '''
          SELECT $selectColumns
          FROM $ftsVersesJoin
          WHERE ${BibleDatabase.versesFtsTable}.text_norm MATCH ?
            AND v.translation = ?
            AND v.book_id BETWEEN ? AND ?
          LIMIT ?
          ''',
          <Object>[
            query.toFts4Match(),
            translation.id,
            scope.firstBookId,
            scope.lastBookId,
            maxCandidates,
          ],
        );
      } catch (_) {
        rows = null;
      }
    }
    if (rows == null) {
      if (query.terms.isEmpty) {
        return const <SearchHit>[];
      }
      final conditions = <String>[];
      final args = <Object>[
        translation.id,
        scope.firstBookId,
        scope.lastBookId,
      ];
      for (final term in query.terms) {
        if (term.exact) {
          conditions.add("(' ' || v.text_norm || ' ') LIKE ?");
          args.add('% ${term.word} %');
        } else {
          conditions.add(
            '(${List<String>.filled(term.prefixes.length, "(' ' || v.text_norm) LIKE ?").join(' OR ')})',
          );
          args.addAll(term.prefixes.map((p) => '% $p%'));
        }
      }
      args.add(maxCandidates);
      rows = await _db.rawQuery('''
        SELECT $selectColumns
        FROM ${BibleDatabase.versesTable} v
        WHERE v.translation = ? AND v.book_id BETWEEN ? AND ?
          AND ${conditions.join(' AND ')}
        LIMIT ?
        ''', args);
    }

    final scored = <({SearchHit hit, double score})>[];
    for (final row in rows) {
      final book = booksById[row['book_id']! as int];
      if (book == null) continue;
      final text = row['text']! as String;
      final norm = normalizeSearchText(text);
      final hit = SearchHit(
        book: book,
        verse: Verse(
          bookId: book.id,
          chapter: row['chapter']! as int,
          verse: row['verse']! as int,
          text: text,
          textNorm: norm,
        ),
      );
      if (!query.matchesNormalized(norm)) {
        continue;
      }
      scored.add((hit: hit, score: query.score(norm)));
    }
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) {
        return byScore;
      }
      final av = a.hit.verse;
      final bv = b.hit.verse;
      if (av.bookId != bv.bookId) {
        return av.bookId.compareTo(bv.bookId);
      }
      if (av.chapter != bv.chapter) {
        return av.chapter.compareTo(bv.chapter);
      }
      return av.verse.compareTo(bv.verse);
    });
    return List<SearchHit>.unmodifiable(scored.map((e) => e.hit));
  }

  Future<List<SearchHit>> _searchVersesWithLike(
    List<String> tokens, {
    required int limit,
    required int offset,
    required BibleTranslation translation,
  }) async {
    final conditions = List<String>.filled(
      tokens.length,
      "(' ' || v.text_norm || ' ') LIKE ?",
    ).join(' AND ');
    final args = <Object>[
      translation.id,
      for (final token in tokens) '% $token%',
      limit,
      offset,
    ];

    final rows = await _db.rawQuery('''
      SELECT v.book_id, v.chapter, v.verse, v.text, v.text_norm,
             b.id AS b_id, b.code AS b_code, b.name AS b_name,
             b.chapters AS b_chapters, b.abbr AS b_abbr
      FROM ${BibleDatabase.versesTable} v
      INNER JOIN ${BibleDatabase.booksTable} b ON b.id = v.book_id
      WHERE v.translation = ? AND $conditions
      ORDER BY v.book_id ASC, v.chapter ASC, v.verse ASC
      LIMIT ? OFFSET ?
      ''', args);
    return rows
        .map((row) => _mapSearchHitRow(row, translation: translation))
        .toList(growable: false);
  }

  static SearchHit _mapSearchHitRow(
    Map<String, Object?> row, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) {
    final baseBook = Book(
      id: row['b_id']! as int,
      code: row['b_code']! as String,
      name: row['b_name']! as String,
      chapters: row['b_chapters']! as int,
      abbr: row['b_abbr']! as String,
    );
    final verse = Verse.fromMap(row);
    return SearchHit(
      book: localizeBookForTranslation(baseBook, translation),
      verse: verse,
    );
  }

  /// Adds or updates a bookmark for ([bookId], [chapter], [verse]) and
  /// returns the persisted [Bookmark].
  Future<Bookmark> addBookmark({
    required int bookId,
    required int chapter,
    required int verse,
    String? note,
    int? createdAt,
  }) async {
    final timestamp = createdAt ?? DateTime.now().millisecondsSinceEpoch;
    await _db.rawInsert(
      '''
      INSERT INTO ${BibleDatabase.bookmarksTable}
        (book_id, chapter, verse, note, created_at)
      VALUES (?, ?, ?, ?, ?)
      ON CONFLICT(book_id, chapter, verse) DO UPDATE SET
        note = excluded.note,
        created_at = excluded.created_at
      ''',
      <Object?>[bookId, chapter, verse, note, timestamp],
    );

    final rows = await _db.query(
      BibleDatabase.bookmarksTable,
      where: 'book_id = ? AND chapter = ? AND verse = ?',
      whereArgs: <Object>[bookId, chapter, verse],
      limit: 1,
    );
    return Bookmark.fromMap(rows.first);
  }

  /// Removes the bookmark matching ([bookId], [chapter], [verse]).
  ///
  /// Returns `true` if a row was deleted.
  Future<bool> removeBookmark({
    required int bookId,
    required int chapter,
    required int verse,
  }) async {
    final deletedCount = await _db.delete(
      BibleDatabase.bookmarksTable,
      where: 'book_id = ? AND chapter = ? AND verse = ?',
      whereArgs: <Object>[bookId, chapter, verse],
    );
    return deletedCount > 0;
  }

  /// Returns whether ([bookId], [chapter], [verse]) is currently bookmarked.
  Future<bool> isBookmarked({
    required int bookId,
    required int chapter,
    required int verse,
  }) async {
    final rows = await _db.query(
      BibleDatabase.bookmarksTable,
      columns: const <String>['id'],
      where: 'book_id = ? AND chapter = ? AND verse = ?',
      whereArgs: <Object>[bookId, chapter, verse],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Returns all bookmarks ordered by creation time descending (newest first).
  Future<List<Bookmark>> listBookmarks() async {
    final rows = await _db.query(
      BibleDatabase.bookmarksTable,
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(Bookmark.fromMap).toList(growable: false);
  }

  static List<String> _normalizeRecordTags(Iterable<String> tags) {
    return BibleRecord.parseTags(tags.join(','));
  }

  static String _recordTextNorm({
    required String title,
    required String text,
    required String folder,
    required List<String> tags,
  }) {
    return normalizeSearchText(
      <String>[title, text, folder, ...tags].join(' '),
    );
  }

  /// Inserts a personal Bible record and returns the persisted row.
  Future<BibleRecord> addBibleRecord({
    required String text,
    String title = '',
    String folder = '',
    List<String> tags = const <String>[],
    bool pinned = false,
    int? createdAt,
    int? updatedAt,
  }) async {
    final timestamp = createdAt ?? DateTime.now().millisecondsSinceEpoch;
    final editedAt = updatedAt ?? timestamp;
    final cleanTitle = title.trim();
    final cleanFolder = folder.trim();
    final cleanTags = _normalizeRecordTags(tags);
    final textNorm = _recordTextNorm(
      title: cleanTitle,
      text: text,
      folder: cleanFolder,
      tags: cleanTags,
    );
    final id = await _db.insert(
      BibleDatabase.bibleRecordsTable,
      <String, Object?>{
        'title': cleanTitle,
        'text': text,
        'folder': cleanFolder,
        'tags': cleanTags.join(', '),
        'pinned': pinned ? 1 : 0,
        'created_at': timestamp,
        'updated_at': editedAt,
        'text_norm': textNorm,
      },
    );
    return BibleRecord(
      id: id,
      title: cleanTitle,
      text: text,
      folder: cleanFolder,
      tags: cleanTags,
      pinned: pinned,
      createdAt: timestamp,
      updatedAt: editedAt,
    );
  }

  /// Updates record [id]; omitted metadata keeps its stored value. Returns
  /// `null` when no row with that ID exists.
  Future<BibleRecord?> updateBibleRecord({
    required int id,
    required String text,
    String? title,
    String? folder,
    List<String>? tags,
    bool? pinned,
    int? updatedAt,
  }) async {
    final rows = await _db.query(
      BibleDatabase.bibleRecordsTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final existing = BibleRecord.fromMap(rows.first);
    final editedAt = updatedAt ?? DateTime.now().millisecondsSinceEpoch;
    final cleanTitle = (title ?? existing.title).trim();
    final cleanFolder = (folder ?? existing.folder).trim();
    final cleanTags = tags == null ? existing.tags : _normalizeRecordTags(tags);
    final nextPinned = pinned ?? existing.pinned;
    final textNorm = _recordTextNorm(
      title: cleanTitle,
      text: text,
      folder: cleanFolder,
      tags: cleanTags,
    );
    final changed = await _db.update(
      BibleDatabase.bibleRecordsTable,
      <String, Object?>{
        'title': cleanTitle,
        'text': text,
        'folder': cleanFolder,
        'tags': cleanTags.join(', '),
        'pinned': nextPinned ? 1 : 0,
        'updated_at': editedAt,
        'text_norm': textNorm,
      },
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
    if (changed == 0) {
      return null;
    }
    return BibleRecord(
      id: existing.id,
      title: cleanTitle,
      text: text,
      folder: cleanFolder,
      tags: cleanTags,
      pinned: nextPinned,
      createdAt: existing.createdAt,
      updatedAt: editedAt,
    );
  }

  /// Pins or unpins record [id] without changing its last-edit timestamp.
  Future<BibleRecord?> setBibleRecordPinned({
    required int id,
    required bool pinned,
  }) async {
    final rows = await _db.query(
      BibleDatabase.bibleRecordsTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    final existing = BibleRecord.fromMap(rows.first);
    await _db.update(
      BibleDatabase.bibleRecordsTable,
      <String, Object?>{'pinned': pinned ? 1 : 0},
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
    return existing.copyWith(pinned: pinned);
  }

  /// Deletes the personal Bible record with [id]; returns `true` if removed.
  Future<bool> deleteBibleRecord(int id) async {
    final deletedCount = await _db.delete(
      BibleDatabase.bibleRecordsTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
    return deletedCount > 0;
  }

  /// Returns all personal Bible records, pinned first, then by last edit.
  Future<List<BibleRecord>> listBibleRecords() async {
    final rows = await _db.query(
      BibleDatabase.bibleRecordsTable,
      orderBy: 'pinned DESC, updated_at DESC, id DESC',
    );
    return rows.map(BibleRecord.fromMap).toList(growable: false);
  }

  /// Whether the personal-records FTS4 index exists in this database.
  Future<bool> isRecordsFts4Available() async {
    final rows = await _db.query(
      'sqlite_master',
      columns: const <String>['name'],
      where: 'type = ? AND name = ?',
      whereArgs: const <Object>['table', BibleDatabase.bibleRecordsFtsTable],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  /// Join of the personal-records FTS4 index with `bible_records`.
  ///
  /// `CROSS JOIN` pins the join order (the index is always the outer loop).
  /// The FTS table must not be aliased: the `MATCH` operator needs its real
  /// table name, otherwise SQLite fails with `no such column` and the caller
  /// silently falls back to the `LIKE` scan.
  @visibleForTesting
  static const String recordsFtsJoin =
      '${BibleDatabase.bibleRecordsFtsTable} '
      'CROSS JOIN ${BibleDatabase.bibleRecordsTable} r '
      'ON r.id = ${BibleDatabase.bibleRecordsFtsTable}.docid';

  /// Searches personal records by word prefix over title, text, folder and
  /// tags; pinned first, then most recently edited. Uses the FTS4 index when
  /// available and a normalized `LIKE` scan as fallback.
  Future<List<BibleRecord>> searchBibleRecords(
    String query, {
    bool forceLikeFallback = false,
  }) async {
    final tokens = tokenizeSearchQuery(query);
    if (tokens.isEmpty) {
      return listBibleRecords();
    }

    if (!forceLikeFallback && await isRecordsFts4Available()) {
      try {
        final ftsQuery = tokens.map((token) => '$token*').join(' ');
        final rows = await _db.rawQuery(
          '''
          SELECT r.*
          FROM $recordsFtsJoin
          WHERE ${BibleDatabase.bibleRecordsFtsTable}.text_norm MATCH ?
          ORDER BY r.pinned DESC, r.updated_at DESC, r.id DESC
          ''',
          <Object>[ftsQuery],
        );
        return rows.map(BibleRecord.fromMap).toList(growable: false);
      } catch (_) {
        // Fall through to the LIKE fallback on engines without FTS4.
      }
    }

    final conditions = List<String>.filled(
      tokens.length,
      "(' ' || text_norm || ' ') LIKE ?",
    ).join(' AND ');
    final rows = await _db.query(
      BibleDatabase.bibleRecordsTable,
      where: conditions,
      whereArgs: <Object?>[for (final token in tokens) '% $token%'],
      orderBy: 'pinned DESC, updated_at DESC, id DESC',
    );
    return rows.map(BibleRecord.fromMap).toList(growable: false);
  }

  /// Records a recently opened passage and caps stored history at [maxItems].
  Future<void> recordRecentPassage({
    required int bookId,
    required int chapter,
    required int verse,
    int? openedAt,
    int maxItems = 5,
  }) async {
    final timestamp = openedAt ?? DateTime.now().millisecondsSinceEpoch;
    await _db.transaction((txn) async {
      await txn.rawInsert(
        '''
        INSERT INTO ${BibleDatabase.recentHistoryTable}
          (book_id, chapter, verse, opened_at)
        VALUES (?, ?, ?, ?)
        ON CONFLICT(book_id, chapter, verse) DO UPDATE SET
          opened_at = excluded.opened_at
        ''',
        <Object>[bookId, chapter, verse, timestamp],
      );

      await txn.rawDelete(
        '''
        DELETE FROM ${BibleDatabase.recentHistoryTable}
        WHERE rowid NOT IN (
          SELECT rowid FROM ${BibleDatabase.recentHistoryTable}
          ORDER BY opened_at DESC
          LIMIT ?
        )
        ''',
        <Object>[maxItems],
      );
    });
  }

  /// Returns up to [limit] most recently opened passages ordered newest-first.
  Future<List<RecentPassage>> listRecentPassages({int limit = 5}) async {
    final rows = await _db.query(
      BibleDatabase.recentHistoryTable,
      orderBy: 'opened_at DESC',
      limit: limit,
    );
    return rows.map(RecentPassage.fromMap).toList(growable: false);
  }

  /// Returns the single most recently opened passage, or `null` if empty.
  Future<RecentPassage?> getLastOpenedPassage() async {
    final items = await listRecentPassages(limit: 1);
    return items.isEmpty ? null : items.first;
  }

  /// Loads persisted application preferences from SQLite.
  Future<AppSettings> loadSettings() async {
    final rows = await _db.query(BibleDatabase.appSettingsTable);
    final map = <String, String>{
      for (final row in rows) row['key']! as String: row['value']! as String,
    };
    return AppSettings.fromKeyValueMap(map);
  }

  /// Saves all [settings] entries atomically into SQLite `app_settings`.
  Future<void> saveSettings(AppSettings settings) async {
    final entries = settings.toKeyValueMap();
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final entry in entries.entries) {
        batch.rawInsert(
          '''
          INSERT INTO ${BibleDatabase.appSettingsTable} (key, value)
          VALUES (?, ?)
          ON CONFLICT(key) DO UPDATE SET value = excluded.value
          ''',
          <Object>[entry.key, entry.value],
        );
      }
      await batch.commit(noResult: true);
    });
  }

  /// Reads one raw value of the `app_settings` key-value table.
  Future<String?> loadSettingValue(String key) async {
    final rows = await _db.query(
      BibleDatabase.appSettingsTable,
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object>[key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  /// Writes one raw value of the `app_settings` key-value table.
  Future<void> saveSettingValue(String key, String value) async {
    await _db.rawInsert(
      '''
      INSERT INTO ${BibleDatabase.appSettingsTable} (key, value)
      VALUES (?, ?)
      ON CONFLICT(key) DO UPDATE SET value = excluded.value
      ''',
      <Object>[key, value],
    );
  }

  /// Returns matching verses for [verseNumbers] in ([bookId], [chapter]),
  /// ordered ascending by verse number.
  Future<List<Verse>> getVerses(
    int bookId,
    int chapter,
    List<int> verseNumbers, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) async {
    if (verseNumbers.isEmpty) {
      return const <Verse>[];
    }
    final placeholders = List<String>.filled(
      verseNumbers.length,
      '?',
    ).join(',');
    final rows = await _db.query(
      BibleDatabase.versesTable,
      where:
          'translation = ? AND book_id = ? AND chapter = ? AND verse IN ($placeholders)',
      whereArgs: <Object>[translation.id, bookId, chapter, ...verseNumbers],
      orderBy: 'verse ASC',
    );
    return rows.map(Verse.fromMap).toList(growable: false);
  }

  /// Batch-loads imported verses for [cards] keyed by `MemoryCard.id`,
  /// mapping NWT card coordinates to [translation] when needed.
  ///
  /// Cards with zero matching verses in SQLite are omitted from the returned map.
  Future<Map<String, List<Verse>>> loadVersesForMemoryCards(
    List<MemoryCard> cards, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) async {
    if (cards.isEmpty) {
      return const <String, List<Verse>>{};
    }

    final localizedById = <String, MemoryCard>{
      for (final card in cards)
        card.id: localizeMemoryCardForTranslation(card, translation),
    };

    final distinctChapters = <({int bookId, int chapter})>{
      for (final card in localizedById.values)
        (bookId: card.bookId, chapter: card.chapter),
    }.toList(growable: false);

    final chaptersCache = <({int bookId, int chapter}), Map<int, Verse>>{};
    const chunkSize = 25;
    for (var i = 0; i < distinctChapters.length; i += chunkSize) {
      final chunk = distinctChapters.sublist(
        i,
        (i + chunkSize).clamp(0, distinctChapters.length),
      );
      final chapterFilter = List<String>.filled(
        chunk.length,
        '(book_id = ? AND chapter = ?)',
      ).join(' OR ');
      final args = <Object>[
        translation.id,
        for (final key in chunk) ...<Object>[key.bookId, key.chapter],
      ];
      final rows = await _db.query(
        BibleDatabase.versesTable,
        where: 'translation = ? AND ($chapterFilter)',
        whereArgs: args,
        orderBy: 'book_id ASC, chapter ASC, verse ASC',
      );
      for (final row in rows) {
        final verse = Verse.fromMap(row);
        final key = (bookId: verse.bookId, chapter: verse.chapter);
        chaptersCache.putIfAbsent(key, () => <int, Verse>{})[verse.verse] =
            verse;
      }
    }

    final result = <String, List<Verse>>{};
    for (final card in cards) {
      final localized = localizedById[card.id]!;
      final byNumber =
          chaptersCache[(bookId: localized.bookId, chapter: localized.chapter)];
      if (byNumber == null || byNumber.isEmpty) {
        continue;
      }
      final matched = <Verse>[
        for (final verseNum in localized.verses)
          if (byNumber[verseNum] != null) byNumber[verseNum]!,
      ];
      if (matched.isNotEmpty) {
        result[card.id] = List<Verse>.unmodifiable(matched);
      }
    }
    return result;
  }

  /// Loads all persisted memorization card progress records keyed by `cardId`.
  Future<Map<String, MemoryProgress>> loadMemoryProgress() async {
    final rows = await _db.query(BibleDatabase.memoryProgressTable);
    return <String, MemoryProgress>{
      for (final row in rows)
        row['card_id']! as String: MemoryProgress.fromMap(row),
    };
  }

  /// Persists or updates spaced-repetition progress for a memorization card.
  Future<void> saveMemoryProgress(MemoryProgress progress) async {
    await _db.rawInsert(
      '''
      INSERT INTO ${BibleDatabase.memoryProgressTable}
        (card_id, box, correct_count, wrong_count, streak, last_reviewed_at, next_review_at)
      VALUES (?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(card_id) DO UPDATE SET
        box = excluded.box,
        correct_count = excluded.correct_count,
        wrong_count = excluded.wrong_count,
        streak = excluded.streak,
        last_reviewed_at = excluded.last_reviewed_at,
        next_review_at = excluded.next_review_at
      ''',
      <Object>[
        progress.cardId,
        progress.box,
        progress.correctCount,
        progress.wrongCount,
        progress.streak,
        progress.lastReviewedAt,
        progress.nextReviewAt,
      ],
    );
  }

  /// Resets saved memorization progress either completely (`cardIds == null`) or
  /// only for the specified [cardIds].
  Future<void> resetMemoryProgress({Iterable<String>? cardIds}) async {
    if (cardIds == null) {
      await _db.delete(BibleDatabase.memoryProgressTable);
      return;
    }
    final ids = cardIds.toList(growable: false);
    if (ids.isEmpty) {
      return;
    }
    final placeholders = List<String>.filled(ids.length, '?').join(',');
    await _db.delete(
      BibleDatabase.memoryProgressTable,
      where: 'card_id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  /// Inserts a new in-verse highlight span and returns the persisted [VerseHighlight].
  Future<VerseHighlight> addVerseHighlight({
    required int bookId,
    required int chapter,
    required int verse,
    required int startOffset,
    required int endOffset,
    required HighlightColor color,
    BibleTranslation translation = BibleTranslation.nwt,
    int? createdAt,
  }) async {
    final timestamp = createdAt ?? DateTime.now().millisecondsSinceEpoch;
    final id = await _db.insert(
      BibleDatabase.verseHighlightsTable,
      <String, Object?>{
        'translation': translation.id,
        'book_id': bookId,
        'chapter': chapter,
        'verse': verse,
        'start_offset': startOffset,
        'end_offset': endOffset,
        'color': color.storageKey,
        'created_at': timestamp,
      },
    );
    return VerseHighlight(
      id: id,
      bookId: bookId,
      chapter: chapter,
      verse: verse,
      startOffset: startOffset,
      endOffset: endOffset,
      color: color,
      createdAt: timestamp,
    );
  }

  /// Deletes a single highlight by [id], returning `true` if a row was removed.
  Future<bool> removeVerseHighlight(int id) async {
    final deleted = await _db.delete(
      BibleDatabase.verseHighlightsTable,
      where: 'id = ?',
      whereArgs: <Object>[id],
    );
    return deleted > 0;
  }

  /// Deletes all highlights attached to ([bookId], [chapter], [verse]) in [translation].
  Future<int> clearVerseHighlights({
    required int bookId,
    required int chapter,
    required int verse,
    BibleTranslation translation = BibleTranslation.nwt,
  }) {
    return _db.delete(
      BibleDatabase.verseHighlightsTable,
      where: 'translation = ? AND book_id = ? AND chapter = ? AND verse = ?',
      whereArgs: <Object>[translation.id, bookId, chapter, verse],
    );
  }

  /// Returns all highlights within ([bookId], [chapter]) for [translation]
  /// ordered oldest-first so overlapping spans render newest-on-top deterministically.
  Future<List<VerseHighlight>> getChapterHighlights(
    int bookId,
    int chapter, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) async {
    final rows = await _db.query(
      BibleDatabase.verseHighlightsTable,
      where: 'translation = ? AND book_id = ? AND chapter = ?',
      whereArgs: <Object>[translation.id, bookId, chapter],
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map(VerseHighlight.fromMap).toList(growable: false);
  }

  /// Returns all highlights across the entire Bible (optionally filtered by
  /// [translation]), ordered newest-first.
  Future<List<VerseHighlight>> listAllHighlights({
    BibleTranslation? translation,
  }) async {
    final rows = await _db.query(
      BibleDatabase.verseHighlightsTable,
      where: translation != null ? 'translation = ?' : null,
      whereArgs: translation != null ? <Object>[translation.id] : null,
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(VerseHighlight.fromMap).toList(growable: false);
  }

  /// Batch-loads raw verse texts for arbitrary `(bookId, chapter, verse)` keys
  /// from [translation].
  Future<Map<VerseKey, String>> loadVerseTextsForKeys(
    Iterable<VerseKey> keys, {
    BibleTranslation translation = BibleTranslation.nwt,
  }) async {
    final distinctChapters = <({int bookId, int chapter})>{
      for (final k in keys) (bookId: k.bookId, chapter: k.chapter),
    }.toList(growable: false);
    if (distinctChapters.isEmpty) {
      return const <VerseKey, String>{};
    }

    final result = <VerseKey, String>{};
    const chunkSize = 25;
    for (var i = 0; i < distinctChapters.length; i += chunkSize) {
      final chunk = distinctChapters.sublist(
        i,
        (i + chunkSize).clamp(0, distinctChapters.length),
      );
      final chapterFilter = List<String>.filled(
        chunk.length,
        '(book_id = ? AND chapter = ?)',
      ).join(' OR ');
      final args = <Object>[
        translation.id,
        for (final key in chunk) ...<Object>[key.bookId, key.chapter],
      ];
      final rows = await _db.query(
        BibleDatabase.versesTable,
        columns: const <String>['book_id', 'chapter', 'verse', 'text'],
        where: 'translation = ? AND ($chapterFilter)',
        whereArgs: args,
      );
      for (final row in rows) {
        final key = (
          bookId: row['book_id']! as int,
          chapter: row['chapter']! as int,
          verse: row['verse']! as int,
        );
        result[key] = row['text']! as String;
      }
    }
    return result;
  }
}
