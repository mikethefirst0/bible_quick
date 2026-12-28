import 'package:flutter/services.dart';
import 'package:sqflite/sqflite.dart';

import '../domain/text_normalizer.dart';
import 'books_asset_loader.dart';
import 'database_factory_provider.dart';

/// SQLite database configuration, schema creation, and migrations for `bible_quick`.
abstract final class BibleDatabase {
  /// Default SQLite database filename on device storage.
  static const String dbFileName = 'bible_quick.db';

  /// Current SQLite schema version.
  static const int schemaVersion = 13;

  /// Table storing Bible book metadata.
  static const String booksTable = 'books';

  /// Table storing Bible verses.
  static const String versesTable = 'verses';

  /// FTS4 virtual table indexing normalized verse texts.
  static const String versesFtsTable = 'verses_fts';

  /// Table storing saved verse bookmarks.
  static const String bookmarksTable = 'bookmarks';

  /// Table storing recently opened passages (`<= 5` items).
  static const String recentHistoryTable = 'recent_history';

  /// Table storing persisted app preferences (`key`/`value`).
  static const String appSettingsTable = 'app_settings';

  /// Table storing spaced-repetition progress for verse memorization cards.
  static const String memoryProgressTable = 'memory_progress';

  /// Table storing in-verse color highlights (`[start_offset, end_offset)`).
  static const String verseHighlightsTable = 'verse_highlights';

  /// Index ordering/filtering highlights by `(book_id, chapter, verse)`.
  static const String verseHighlightsChapterIndex =
      'idx_verse_highlights_chapter';

  /// Table storing translation footnotes attached to verses (schema v10).
  static const String footnotesTable = 'footnotes';

  /// Table storing chapter headings/superscriptions (schema v11).
  static const String headingsTable = 'headings';

  /// Table storing free-form personal Bible records (schema v12).
  static const String bibleRecordsTable = 'bible_records';

  /// FTS4 virtual table indexing normalized personal record text (schema v13).
  static const String bibleRecordsFtsTable = 'bible_records_fts';

  /// Index ordering pinned personal records before recently edited ones.
  static const String bibleRecordsPinnedUpdatedAtIndex =
      'idx_bible_records_pinned_updated_at';

  /// Composite index covering `(book_id, chapter, verse)` lookups.
  static const String versesLookupIndex = 'idx_verses_book_chapter_verse';

  /// Index covering `verses(text_norm)` for fallback prefix/LIKE queries.
  static const String versesNormIndex = 'idx_verses_text_norm';

  /// Index ordering bookmarks by creation timestamp descending.
  static const String bookmarksCreatedAtIndex = 'idx_bookmarks_created_at';

  /// Index ordering recent history entries by timestamp descending.
  static const String recentHistoryOpenedAtIndex =
      'idx_recent_history_opened_at';

  /// Index ordering personal Bible records by last edit descending.
  static const String bibleRecordsUpdatedAtIndex =
      'idx_bible_records_updated_at';

  /// Creates the full v3 schema (tables, indexes, and optional FTS4 index) on [db].
  static Future<void> createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE $booksTable (
        id INTEGER PRIMARY KEY,
        code TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        chapters INTEGER NOT NULL,
        abbr TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE $versesTable (
        translation TEXT NOT NULL DEFAULT 'nwt',
        book_id INTEGER NOT NULL,
        chapter INTEGER NOT NULL,
        verse INTEGER NOT NULL,
        text TEXT NOT NULL,
        text_norm TEXT NOT NULL DEFAULT '',
        PRIMARY KEY (translation, book_id, chapter, verse),
        FOREIGN KEY (book_id) REFERENCES $booksTable(id) ON DELETE CASCADE
      )
    ''');

    // No extra verse indexes: the PRIMARY KEY already covers
    // (translation, book_id, chapter, verse), and text_norm is searched via
    // FTS4 or leading-wildcard LIKE, which a B-tree index cannot serve.

    await _createBookmarksSchema(db);
    await _createV4Schema(db);
    await _createV5Schema(db);
    await _createV6Schema(db);
    await _createV10Schema(db);
    await _createV11Schema(db);
    await _createV12Schema(db);
    await _createV13Schema(db);
    await ensureFts4Schema(db);
  }

  /// Checks whether SQLite FTS4 virtual tables are supported on this runtime.
  static Future<bool> isFts4Supported(Database db) async {
    const probeTable = '_fts4_probe';
    try {
      await db.execute('CREATE VIRTUAL TABLE $probeTable USING fts4(x)');
      await db.execute('DROP TABLE IF EXISTS $probeTable');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Creates the `verses_fts` virtual table and synchronization triggers if
  /// FTS4 is supported on the current SQLite engine.
  ///
  /// Returns `true` when FTS4 is available, or `false` when callers must fall
  /// back to `LIKE` search on `verses.text_norm`.
  static Future<bool> ensureFts4Schema(Database db) async {
    final existing = await db.query(
      'sqlite_master',
      columns: const <String>['name'],
      where: 'type = ? AND name = ?',
      whereArgs: const <Object>['table', versesFtsTable],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return true;
    }

    try {
      await db.execute('''
        CREATE VIRTUAL TABLE IF NOT EXISTS $versesFtsTable USING fts4(
          book_id,
          chapter,
          verse,
          text_norm,
          notindexed=book_id,
          notindexed=chapter,
          notindexed=verse
        )
      ''');

      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS verses_ai AFTER INSERT ON $versesTable BEGIN
          INSERT INTO $versesFtsTable(docid, book_id, chapter, verse, text_norm)
          VALUES (new.rowid, new.book_id, new.chapter, new.verse, new.text_norm);
        END
      ''');

      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS verses_ad AFTER DELETE ON $versesTable BEGIN
          DELETE FROM $versesFtsTable WHERE docid = old.rowid;
        END
      ''');

      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS verses_au AFTER UPDATE ON $versesTable BEGIN
          DELETE FROM $versesFtsTable WHERE docid = old.rowid;
          INSERT INTO $versesFtsTable(docid, book_id, chapter, verse, text_norm)
          VALUES (new.rowid, new.book_id, new.chapter, new.verse, new.text_norm);
        END
      ''');

      return true;
    } catch (_) {
      await db.execute('DROP TRIGGER IF EXISTS verses_ai');
      await db.execute('DROP TRIGGER IF EXISTS verses_ad');
      await db.execute('DROP TRIGGER IF EXISTS verses_au');
      await db.execute('DROP TABLE IF EXISTS $versesFtsTable');
      return false;
    }
  }

  /// Upgrades existing database schema from [oldVersion] to [newVersion]
  /// without deleting existing user data.
  static Future<void> upgradeSchema(
    Database db,
    int oldVersion,
    int newVersion, {
    BooksAssetLoader? booksAssetLoader,
    AssetBundle? bundle,
  }) async {
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE $booksTable ADD COLUMN abbr TEXT NOT NULL DEFAULT ''",
      );

      final loader = booksAssetLoader ?? const BooksAssetLoader();
      final csvBooks = await loader.load(bundle: bundle);
      final batch = db.batch();
      for (final book in csvBooks) {
        batch.update(
          booksTable,
          <String, Object?>{'abbr': book.abbr},
          where: 'id = ?',
          whereArgs: <Object>[book.id],
        );
      }
      await batch.commit(noResult: true);

      await db.execute("UPDATE $booksTable SET abbr = code WHERE abbr = ''");

      await _createBookmarksSchema(db);
    }

    if (oldVersion < 3) {
      final columns = await db.rawQuery('PRAGMA table_info($versesTable)');
      final hasTextNorm = columns.any((col) => col['name'] == 'text_norm');
      if (!hasTextNorm) {
        await db.execute(
          "ALTER TABLE $versesTable ADD COLUMN text_norm TEXT NOT NULL DEFAULT ''",
        );
      }

      await db.execute('''
        CREATE INDEX IF NOT EXISTS $versesNormIndex
        ON $versesTable (text_norm)
      ''');

      final existingVerses = await db.rawQuery(
        'SELECT rowid, text FROM $versesTable',
      );
      if (existingVerses.isNotEmpty) {
        final batch = db.batch();
        for (final row in existingVerses) {
          final rowId = row['rowid']! as int;
          final text = row['text']! as String;
          batch.update(
            versesTable,
            <String, Object?>{'text_norm': normalizeSearchText(text)},
            where: 'rowid = ?',
            whereArgs: <Object>[rowId],
          );
        }
        await batch.commit(noResult: true);
      }

      final ftsOk = await ensureFts4Schema(db);
      if (ftsOk) {
        await db.execute('DELETE FROM $versesFtsTable');
        await db.execute('''
          INSERT INTO $versesFtsTable(docid, book_id, chapter, verse, text_norm)
          SELECT rowid, book_id, chapter, verse, text_norm FROM $versesTable
        ''');
      }
    }

    if (oldVersion < 4) {
      await _createV4Schema(db);
    }

    if (oldVersion < 5) {
      await _createV5Schema(db);
    }

    if (oldVersion < 6) {
      await _createV6Schema(db);
    }

    if (oldVersion < 7) {
      await _upgradeToV7(db);
    }

    if (oldVersion < 8) {
      await _upgradeToV8(db);
    }

    if (oldVersion < 9) {
      await dropRedundantVerseIndexes(db);
    }

    if (oldVersion < 10) {
      await _createV10Schema(db);
    }

    if (oldVersion < 11) {
      await _createV11Schema(db);
    }

    if (oldVersion < 12) {
      await _createV12Schema(db);
    }

    if (oldVersion < 13) {
      await _createV13Schema(db);
    }
  }

  /// Creates the v10 `footnotes` table keyed by
  /// `(translation, book_id, chapter, note_number)`.
  ///
  /// Existing databases upgraded to v10 start with an empty table; footnotes
  /// appear after the user re-imports the NWT EPUB (the EPUB is not stored).
  static Future<void> _createV10Schema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $footnotesTable (
        translation TEXT NOT NULL DEFAULT 'nwt',
        book_id INTEGER NOT NULL,
        chapter INTEGER NOT NULL,
        verse INTEGER NOT NULL,
        note_number INTEGER NOT NULL,
        label TEXT NOT NULL DEFAULT '',
        text TEXT NOT NULL,
        offset INTEGER,
        PRIMARY KEY (translation, book_id, chapter, note_number)
      )
    ''');
  }

  /// Creates the v11 `headings` table keyed by
  /// `(translation, book_id, chapter, after_verse, ord)`.
  ///
  /// Existing databases upgraded to v11 start with an empty table; headings
  /// appear after the user re-imports the NWT EPUB (the EPUB is not stored).
  static Future<void> _createV11Schema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $headingsTable (
        translation TEXT NOT NULL DEFAULT 'nwt',
        book_id INTEGER NOT NULL,
        chapter INTEGER NOT NULL,
        after_verse INTEGER NOT NULL DEFAULT 0,
        ord INTEGER NOT NULL DEFAULT 0,
        kind TEXT NOT NULL,
        text TEXT NOT NULL,
        PRIMARY KEY (translation, book_id, chapter, after_verse, ord)
      )
    ''');
  }

  /// Creates the v12 `bible_records` table for free-form personal records.
  static Future<void> _createV12Schema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $bibleRecordsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        text TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS $bibleRecordsUpdatedAtIndex
      ON $bibleRecordsTable (updated_at DESC)
    ''');
  }

  /// Upgrades `bible_records` (schema v13) with title, folder, tags, pinning,
  /// and the normalized search column; creates the optional FTS4 index.
  static Future<void> _createV13Schema(Database db) async {
    final columns = await db.rawQuery(
      'PRAGMA table_info($bibleRecordsTable)',
    );
    final names = columns.map((col) => col['name']).whereType<String>().toSet();
    const additions = <String, String>{
      'title': "TEXT NOT NULL DEFAULT ''",
      'folder': "TEXT NOT NULL DEFAULT ''",
      'tags': "TEXT NOT NULL DEFAULT ''",
      'pinned': 'INTEGER NOT NULL DEFAULT 0',
      'text_norm': "TEXT NOT NULL DEFAULT ''",
    };
    for (final entry in additions.entries) {
      if (!names.contains(entry.key)) {
        await db.execute(
          'ALTER TABLE $bibleRecordsTable ADD COLUMN '
          '${entry.key} ${entry.value}',
        );
      }
    }

    await db.execute('''
      CREATE INDEX IF NOT EXISTS $bibleRecordsPinnedUpdatedAtIndex
      ON $bibleRecordsTable (pinned DESC, updated_at DESC)
    ''');

    final rows = await db.query(bibleRecordsTable);
    final batch = db.batch();
    var needsBackfill = false;
    for (final row in rows) {
      final title = (row['title'] as String?) ?? '';
      final text = (row['text'] as String?) ?? '';
      final folder = (row['folder'] as String?) ?? '';
      final tags = (row['tags'] as String?) ?? '';
      final normalized = normalizeSearchText(
        <String>[title, text, folder, tags].join(' '),
      );
      if (normalized != row['text_norm']) {
        needsBackfill = true;
        batch.update(
          bibleRecordsTable,
          <String, Object?>{'text_norm': normalized},
          where: 'id = ?',
          whereArgs: <Object?>[row['id']],
        );
      }
    }
    if (needsBackfill) {
      await batch.commit(noResult: true);
    }

    await ensureRecordsFts4Schema(db);
  }

  /// Creates the `bible_records_fts` FTS4 table and its synchronization
  /// triggers when the current SQLite engine supports FTS4.
  static Future<bool> ensureRecordsFts4Schema(Database db) async {
    final existing = await db.query(
      'sqlite_master',
      columns: const <String>['name'],
      where: 'type = ? AND name = ?',
      whereArgs: const <Object>['table', bibleRecordsFtsTable],
      limit: 1,
    );
    final created = existing.isEmpty;

    try {
      if (created) {
        await db.execute('''
          CREATE VIRTUAL TABLE IF NOT EXISTS $bibleRecordsFtsTable USING fts4(
            text_norm
          )
        ''');
      }

      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS bible_records_ai
        AFTER INSERT ON $bibleRecordsTable BEGIN
          INSERT INTO $bibleRecordsFtsTable(docid, text_norm)
          VALUES (new.rowid, new.text_norm);
        END
      ''');

      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS bible_records_ad
        AFTER DELETE ON $bibleRecordsTable BEGIN
          DELETE FROM $bibleRecordsFtsTable WHERE docid = old.rowid;
        END
      ''');

      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS bible_records_au
        AFTER UPDATE OF text_norm ON $bibleRecordsTable BEGIN
          DELETE FROM $bibleRecordsFtsTable WHERE docid = old.rowid;
          INSERT INTO $bibleRecordsFtsTable(docid, text_norm)
          VALUES (new.rowid, new.text_norm);
        END
      ''');

      if (created) {
        await db.execute('''
          INSERT INTO $bibleRecordsFtsTable(docid, text_norm)
          SELECT rowid, text_norm FROM $bibleRecordsTable
        ''');
      }
      return true;
    } catch (_) {
      await db.execute('DROP TRIGGER IF EXISTS bible_records_ai');
      await db.execute('DROP TRIGGER IF EXISTS bible_records_ad');
      await db.execute('DROP TRIGGER IF EXISTS bible_records_au');
      if (created) {
        await db.execute('DROP TABLE IF EXISTS $bibleRecordsFtsTable');
      }
      return false;
    }
  }

  /// Drops verse indexes that duplicate the PRIMARY KEY or cannot serve
  /// search queries; saves storage and speeds up imports (schema v9).
  static Future<void> dropRedundantVerseIndexes(Database db) async {
    await db.execute('DROP INDEX IF EXISTS $versesLookupIndex');
    await db.execute('DROP INDEX IF EXISTS $versesNormIndex');
  }

  static Future<void> _upgradeToV8(Database db) async {
    // Re-normalize verses containing combining acute accents (U+0301 = 769)
    // so accented Russian NWT words (e.g. «сло́во») are indexed as whole tokens.
    final accentedRows = await db.rawQuery(
      'SELECT rowid, text FROM $versesTable WHERE instr(text, char(769)) > 0',
    );
    if (accentedRows.isEmpty) {
      return;
    }
    const chunkSize = 2000;
    for (var i = 0; i < accentedRows.length; i += chunkSize) {
      final chunk = accentedRows.sublist(
        i,
        (i + chunkSize).clamp(0, accentedRows.length),
      );
      final batch = db.batch();
      for (final row in chunk) {
        final rowId = row['rowid']! as int;
        final text = row['text']! as String;
        batch.update(
          versesTable,
          <String, Object?>{'text_norm': normalizeSearchText(text)},
          where: 'rowid = ?',
          whereArgs: <Object>[rowId],
        );
      }
      await batch.commit(noResult: true);
    }
  }

  static Future<void> _upgradeToV7(Database db) async {
    await db.execute('DROP TRIGGER IF EXISTS verses_ai');
    await db.execute('DROP TRIGGER IF EXISTS verses_ad');
    await db.execute('DROP TRIGGER IF EXISTS verses_au');
    await db.execute('DROP TABLE IF EXISTS $versesFtsTable');

    final verseCols = await db.rawQuery('PRAGMA table_info($versesTable)');
    final versesHasTranslation = verseCols.any(
      (col) => col['name'] == 'translation',
    );
    if (!versesHasTranslation) {
      await db.execute('DROP INDEX IF EXISTS $versesLookupIndex');
      await db.execute('DROP INDEX IF EXISTS $versesNormIndex');
      await db.execute('''
        CREATE TABLE ${versesTable}_v7 (
          translation TEXT NOT NULL DEFAULT 'nwt',
          book_id INTEGER NOT NULL,
          chapter INTEGER NOT NULL,
          verse INTEGER NOT NULL,
          text TEXT NOT NULL,
          text_norm TEXT NOT NULL DEFAULT '',
          PRIMARY KEY (translation, book_id, chapter, verse),
          FOREIGN KEY (book_id) REFERENCES $booksTable(id) ON DELETE CASCADE
        )
      ''');
      await db.execute('''
        INSERT INTO ${versesTable}_v7
          (translation, book_id, chapter, verse, text, text_norm)
        SELECT 'nwt', book_id, chapter, verse, text, text_norm
        FROM $versesTable
      ''');
      await db.execute('DROP TABLE $versesTable');
      await db.execute('ALTER TABLE ${versesTable}_v7 RENAME TO $versesTable');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS $versesLookupIndex
        ON $versesTable (translation, book_id, chapter, verse)
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS $versesNormIndex
        ON $versesTable (translation, text_norm)
      ''');
    }

    final ftsOk = await ensureFts4Schema(db);
    if (ftsOk) {
      await db.execute('''
        INSERT INTO $versesFtsTable(docid, book_id, chapter, verse, text_norm)
        SELECT rowid, book_id, chapter, verse, text_norm FROM $versesTable
      ''');
    }

    final hlCols = await db.rawQuery(
      'PRAGMA table_info($verseHighlightsTable)',
    );
    final hlHasTranslation = hlCols.any((col) => col['name'] == 'translation');
    if (!hlHasTranslation) {
      await db.execute(
        "ALTER TABLE $verseHighlightsTable ADD COLUMN translation TEXT NOT NULL DEFAULT 'nwt'",
      );
    }
    await db.execute('DROP INDEX IF EXISTS $verseHighlightsChapterIndex');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS $verseHighlightsChapterIndex
      ON $verseHighlightsTable (translation, book_id, chapter, verse)
    ''');
  }

  static Future<void> _createV6Schema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $verseHighlightsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        translation TEXT NOT NULL DEFAULT 'nwt',
        book_id INTEGER NOT NULL,
        chapter INTEGER NOT NULL,
        verse INTEGER NOT NULL,
        start_offset INTEGER NOT NULL,
        end_offset INTEGER NOT NULL,
        color TEXT NOT NULL,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS $verseHighlightsChapterIndex
      ON $verseHighlightsTable (translation, book_id, chapter, verse)
    ''');
  }

  static Future<void> _createV5Schema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $memoryProgressTable (
        card_id TEXT PRIMARY KEY,
        box INTEGER NOT NULL DEFAULT 0,
        correct_count INTEGER NOT NULL DEFAULT 0,
        wrong_count INTEGER NOT NULL DEFAULT 0,
        streak INTEGER NOT NULL DEFAULT 0,
        last_reviewed_at INTEGER NOT NULL DEFAULT 0,
        next_review_at INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<void> _createV4Schema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $recentHistoryTable (
        book_id INTEGER NOT NULL,
        chapter INTEGER NOT NULL,
        verse INTEGER NOT NULL,
        opened_at INTEGER NOT NULL,
        PRIMARY KEY (book_id, chapter, verse)
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS $recentHistoryOpenedAtIndex
      ON $recentHistoryTable (opened_at DESC)
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $appSettingsTable (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _createBookmarksSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $bookmarksTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        book_id INTEGER NOT NULL,
        chapter INTEGER NOT NULL,
        verse INTEGER NOT NULL,
        note TEXT,
        created_at INTEGER NOT NULL,
        UNIQUE(book_id, chapter, verse)
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS $bookmarksCreatedAtIndex
      ON $bookmarksTable (created_at DESC)
    ''');
  }

  /// Opens the SQLite database at [path] (or the default databases directory).
  static Future<Database> open({
    DatabaseFactory? factory,
    String? path,
    BooksAssetLoader? booksAssetLoader,
    AssetBundle? bundle,
  }) async {
    final dbFactory = factory ?? getDefaultDatabaseFactory();
    final dbPath =
        path ?? await resolveDefaultDatabasePath(dbFactory, dbFileName);

    return dbFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) => createSchema(db),
        onUpgrade: (db, oldVersion, newVersion) => upgradeSchema(
          db,
          oldVersion,
          newVersion,
          booksAssetLoader: booksAssetLoader,
          bundle: bundle,
        ),
      ),
    );
  }

  /// Opens an isolated in-memory SQLite database (primarily for tests).
  static Future<Database> openInMemory({DatabaseFactory? factory}) {
    return open(factory: factory, path: inMemoryDatabasePath);
  }
}
