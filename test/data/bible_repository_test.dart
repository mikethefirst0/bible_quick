import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/data/synodal_asset_importer.dart';
import 'package:bib_go/domain/memorization/memorization_catalog.dart';
import 'package:bib_go/domain/memorization/memory_models.dart';
import 'package:bib_go/domain/memorization/memory_progress.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/heading.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/models/verse_highlight.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Database db;
  late BibleRepository repository;

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('BibleDatabase & BibleRepository', () {
    test(
      'creates v3 books, verses, bookmarks tables, indexes, and FTS4 table',
      () async {
        final objects = await db.query(
          'sqlite_master',
          columns: <String>['type', 'name'],
          where: 'name IN (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
          whereArgs: <Object>[
            BibleDatabase.booksTable,
            BibleDatabase.versesTable,
            BibleDatabase.bookmarksTable,
            BibleDatabase.recentHistoryTable,
            BibleDatabase.appSettingsTable,
            BibleDatabase.memoryProgressTable,
            BibleDatabase.verseHighlightsTable,
            BibleDatabase.footnotesTable,
            BibleDatabase.headingsTable,
            BibleDatabase.versesLookupIndex,
            BibleDatabase.versesNormIndex,
            BibleDatabase.bookmarksCreatedAtIndex,
            BibleDatabase.recentHistoryOpenedAtIndex,
            BibleDatabase.verseHighlightsChapterIndex,
            BibleDatabase.versesFtsTable,
          ],
        );

        final namesByType = <String, String>{
          for (final row in objects)
            row['name']! as String: row['type']! as String,
        };
        expect(namesByType[BibleDatabase.booksTable], 'table');
        expect(namesByType[BibleDatabase.versesTable], 'table');
        expect(namesByType[BibleDatabase.bookmarksTable], 'table');
        expect(namesByType[BibleDatabase.recentHistoryTable], 'table');
        expect(namesByType[BibleDatabase.appSettingsTable], 'table');
        expect(namesByType[BibleDatabase.memoryProgressTable], 'table');
        expect(namesByType[BibleDatabase.verseHighlightsTable], 'table');
        expect(namesByType[BibleDatabase.footnotesTable], 'table');
        expect(namesByType[BibleDatabase.headingsTable], 'table');
        expect(namesByType[BibleDatabase.verseHighlightsChapterIndex], 'index');
        // Redundant verse indexes are no longer created (schema v9).
        expect(namesByType[BibleDatabase.versesLookupIndex], isNull);
        expect(namesByType[BibleDatabase.versesNormIndex], isNull);
        expect(namesByType[BibleDatabase.bookmarksCreatedAtIndex], 'index');
        expect(namesByType[BibleDatabase.recentHistoryOpenedAtIndex], 'index');
        final ftsSupported = await BibleDatabase.isFts4Supported(db);
        expect(await repository.isFts4Available(), ftsSupported);
        if (ftsSupported) {
          expect(namesByType[BibleDatabase.versesFtsTable], 'table');
        } else {
          expect(
            namesByType.containsKey(BibleDatabase.versesFtsTable),
            isFalse,
          );
        }
      },
    );

    test(
      'loadBooksFromAssets seeds all 66 books with abbr idempotently',
      () async {
        await repository.loadBooksFromAssets();
        final firstLoad = await repository.getAllBooks();
        expect(firstLoad, hasLength(66));
        expect(firstLoad.first.code, 'БТ');
        expect(firstLoad.first.abbr, 'Бт');
        expect(firstLoad.last.code, 'ОТ');
        expect(firstLoad.last.abbr, 'Отк');

        final matthew = await repository.getBookById(40);
        expect(matthew?.abbr, 'Мф');
        final cor1 = await repository.getBookById(46);
        expect(cor1?.abbr, '1 Кор');

        await repository.loadBooksFromAssets();
        final secondLoad = await repository.getAllBooks();
        expect(secondLoad, equals(firstLoad));
      },
    );

    test('getBookByCode returns matching book or null', () async {
      await repository.loadBooksFromAssets();

      final psalms = await repository.getBookByCode('ПС');
      expect(psalms?.id, 19);
      expect(psalms?.name, 'Псалмы');
      expect(psalms?.chapters, 150);
      expect(psalms?.abbr, 'Пс');

      final genLower = await repository.getBookByCode('  бт ');
      expect(genLower?.id, 1);

      final numbered = await repository.getBookByCode('1см');
      expect(numbered?.id, 9);
      expect(numbered?.name, '1 Самуила');
      expect(numbered?.abbr, '1 Сам');

      expect(await repository.getBookByCode('НЕТ'), isNull);
      expect(await repository.getBookByCode('   '), isNull);
    });

    test('prefix search queries work against seeded SQLite books', () async {
      await repository.loadBooksFromAssets();

      final pBooks = await repository.findBooksByCodePrefix('П');
      expect(pBooks.map((b) => b.code).toList(), <String>[
        'ПС',
        'ПР',
        'ПП',
        'ПЛ',
      ]);

      final digitOneBooks = await repository.findBooksByCodePrefix('1');
      expect(digitOneBooks, hasLength(8));

      final threeResult = await repository.searchBooksByCodePrefix('3');
      expect(threeResult.isUniqueMatch, isTrue);
      expect(threeResult.resolvedBook?.code, '3ИН');

      final psResult = await repository.searchBooksByCodePrefix('ПС');
      expect(psResult.isUniqueMatch, isTrue);
      expect(psResult.resolvedBook?.id, 19);

      final lowerResult = await repository.searchBooksByCodePrefix('бт');
      expect(lowerResult.isUniqueMatch, isTrue);
      expect(lowerResult.resolvedBook?.id, 1);

      final noneResult = await repository.searchBooksByCodePrefix('Я');
      expect(noneResult.hasNoMatches, isTrue);
    });

    test(
      'prefetchChapter fills cache, peekChapter reads it, replace clears it',
      () async {
        await repository.loadBooksFromAssets();
        await db.insert(
          BibleDatabase.versesTable,
          const Verse(
            bookId: 5,
            chapter: 3,
            verse: 1,
            text: 'Pre one.',
          ).toMap(),
        );

        expect(repository.peekChapter(5, 3), isNull);
        repository.prefetchChapter(5, 3);
        final first = await repository.getChapter(5, 3);
        expect(first.single.text, 'Pre one.');
        expect(identical(repository.peekChapter(5, 3), first), isTrue);
        expect(identical(await repository.getChapter(5, 3), first), isTrue);

        await repository.replaceTranslationVerses(
          BibleTranslation.nwt,
          const <Verse>[
            Verse(bookId: 5, chapter: 3, verse: 1, text: 'Fresh one.'),
          ],
        );
        expect(repository.peekChapter(5, 3), isNull);
        expect((await repository.getChapter(5, 3)).single.text, 'Fresh one.');
      },
    );

    test('getChapter and getVerse return ordered synthetic verses', () async {
      await repository.loadBooksFromAssets();

      const syntheticVerses = <Verse>[
        Verse(bookId: 19, chapter: 1, verse: 2, text: 'Synthetic verse two.'),
        Verse(bookId: 19, chapter: 1, verse: 1, text: 'Synthetic verse one.'),
        Verse(bookId: 19, chapter: 1, verse: 3, text: 'Synthetic verse three.'),
        Verse(
          bookId: 19,
          chapter: 2,
          verse: 1,
          text: 'Synthetic chapter two verse one.',
        ),
      ];

      await db.transaction((txn) async {
        for (final verse in syntheticVerses) {
          await txn.insert(BibleDatabase.versesTable, verse.toMap());
        }
      });

      final chapter1 = await repository.getChapter(19, 1);
      expect(chapter1.map((v) => v.verse).toList(), <int>[1, 2, 3]);
      expect(chapter1[0].text, 'Synthetic verse one.');
      expect(chapter1[1].text, 'Synthetic verse two.');
      expect(chapter1[2].text, 'Synthetic verse three.');

      expect(await repository.getChapter(19, 99), isEmpty);

      final verse2 = await repository.getVerse(19, 1, 2);
      expect(verse2, syntheticVerses[0]);

      expect(await repository.getVerse(19, 1, 99), isNull);
    });

    test(
      'addBookmark, isBookmarked, listBookmarks, and removeBookmark work',
      () async {
        await repository.loadBooksFromAssets();

        expect(
          await repository.isBookmarked(bookId: 40, chapter: 6, verse: 33),
          isFalse,
        );
        expect(await repository.listBookmarks(), isEmpty);

        final older = await repository.addBookmark(
          bookId: 40,
          chapter: 6,
          verse: 33,
          createdAt: 1000,
        );
        final newer = await repository.addBookmark(
          bookId: 46,
          chapter: 13,
          verse: 4,
          note: 'Синтетическая заметка',
          createdAt: 2000,
        );

        expect(older.id, isNotNull);
        expect(newer.id, isNotNull);
        expect(
          await repository.isBookmarked(bookId: 40, chapter: 6, verse: 33),
          isTrue,
        );
        expect(
          await repository.isBookmarked(bookId: 46, chapter: 13, verse: 4),
          isTrue,
        );

        // Sorted by created_at DESC (newest first)
        final listed = await repository.listBookmarks();
        expect(listed.map((b) => b.bookId).toList(), <int>[46, 40]);

        // Upsert existing (book_id, chapter, verse) updates without duplicating
        final updated = await repository.addBookmark(
          bookId: 40,
          chapter: 6,
          verse: 33,
          note: 'Обновлено',
          createdAt: 3000,
        );
        expect(updated.note, 'Обновлено');
        final listedAfterUpsert = await repository.listBookmarks();
        expect(listedAfterUpsert, hasLength(2));
        expect(listedAfterUpsert.first.bookId, 40);

        expect(
          await repository.removeBookmark(bookId: 40, chapter: 6, verse: 33),
          isTrue,
        );
        expect(
          await repository.removeBookmark(bookId: 40, chapter: 6, verse: 33),
          isFalse,
        );
        expect(
          await repository.isBookmarked(bookId: 40, chapter: 6, verse: 33),
          isFalse,
        );
        expect(await repository.listBookmarks(), <Object>[newer]);
      },
    );

    test(
      'onUpgrade v1 -> v2 adds books.abbr and bookmarks without deleting data',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('bible_quick_v1_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });
        final dbPath = p.join(tempDir.path, 'legacy.db');

        // 1. Create and populate v1 database (4-column books, verses, no bookmarks)
        final v1Db = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 1,
            onConfigure: (database) =>
                database.execute('PRAGMA foreign_keys = ON'),
            onCreate: (database, _) async {
              await database.execute('''
              CREATE TABLE books (
                id INTEGER PRIMARY KEY,
                code TEXT NOT NULL UNIQUE,
                name TEXT NOT NULL,
                chapters INTEGER NOT NULL
              )
            ''');
              await database.execute('''
              CREATE TABLE verses (
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                text TEXT NOT NULL,
                PRIMARY KEY (book_id, chapter, verse),
                FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
              )
            ''');
            },
          ),
        );

        await v1Db.insert('books', <String, Object?>{
          'id': 1,
          'code': 'БТ',
          'name': 'Бытие',
          'chapters': 50,
        });
        await v1Db.insert('books', <String, Object?>{
          'id': 40,
          'code': 'МФ',
          'name': 'Матфея',
          'chapters': 28,
        });
        await v1Db.insert('books', <String, Object?>{
          'id': 46,
          'code': '1КР',
          'name': '1 Коринфянам',
          'chapters': 16,
        });
        await v1Db.insert('verses', <String, Object?>{
          'book_id': 40,
          'chapter': 6,
          'verse': 33,
          'text': 'Синтетический сохранённый стих.',
        });
        await v1Db.close();

        // 2. Re-open with BibleDatabase.open() (version 2 + onUpgrade)
        final upgradedDb = await BibleDatabase.open(
          factory: databaseFactoryFfi,
          path: dbPath,
        );
        addTearDown(() async {
          await upgradedDb.close();
        });

        final upgradedRepo = BibleRepository(upgradedDb);

        // Existing books & synthetic verse must still exist, with abbr populated from books.csv
        final gen = await upgradedRepo.getBookById(1);
        final mat = await upgradedRepo.getBookById(40);
        final cor1 = await upgradedRepo.getBookById(46);
        expect(gen?.abbr, 'Бт');
        expect(mat?.abbr, 'Мф');
        expect(cor1?.abbr, '1 Кор');

        final existingVerse = await upgradedRepo.getVerse(40, 6, 33);
        expect(existingVerse?.text, 'Синтетический сохранённый стих.');

        // Bookmarks table must be ready for inserts & queries
        await upgradedRepo.addBookmark(
          bookId: 40,
          chapter: 6,
          verse: 33,
          createdAt: 42000,
        );
        expect(
          await upgradedRepo.isBookmarked(bookId: 40, chapter: 6, verse: 33),
          isTrue,
        );
        final bookmarks = await upgradedRepo.listBookmarks();
        expect(bookmarks, hasLength(1));
        expect(bookmarks.first.createdAt, 42000);

        // v3 columns and FTS4 search must also be available on upgraded v1 DB
        final hits = await upgradedRepo.searchVerses('синтетическ');
        expect(hits, hasLength(1));
        expect(hits.first.verse.verse, 33);
      },
    );

    test(
      'onUpgrade v2 -> v3 adds text_norm and verses_fts without deleting data',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('bible_quick_v2_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });
        final dbPath = p.join(tempDir.path, 'legacy_v2.db');

        final v2Db = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 2,
            onConfigure: (database) =>
                database.execute('PRAGMA foreign_keys = ON'),
            onCreate: (database, _) async {
              await database.execute('''
              CREATE TABLE books (
                id INTEGER PRIMARY KEY,
                code TEXT NOT NULL UNIQUE,
                name TEXT NOT NULL,
                chapters INTEGER NOT NULL,
                abbr TEXT NOT NULL
              )
            ''');
              await database.execute('''
              CREATE TABLE verses (
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                text TEXT NOT NULL,
                PRIMARY KEY (book_id, chapter, verse),
                FOREIGN KEY (book_id) REFERENCES books(id) ON DELETE CASCADE
              )
            ''');
              await database.execute('''
              CREATE TABLE bookmarks (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                note TEXT,
                created_at INTEGER NOT NULL,
                UNIQUE(book_id, chapter, verse)
              )
            ''');
            },
          ),
        );

        await v2Db.insert('books', <String, Object?>{
          'id': 40,
          'code': 'МФ',
          'name': 'Матфея',
          'chapters': 28,
          'abbr': 'Мф',
        });
        await v2Db.insert('verses', <String, Object?>{
          'book_id': 40,
          'chapter': 6,
          'verse': 33,
          'text': '«Всё» Царство — тестовая строка!',
        });
        await v2Db.insert('bookmarks', <String, Object?>{
          'book_id': 40,
          'chapter': 6,
          'verse': 33,
          'note': 'Моя заметка',
          'created_at': 77777,
        });
        await v2Db.close();

        final upgradedDb = await BibleDatabase.open(
          factory: databaseFactoryFfi,
          path: dbPath,
        );
        addTearDown(() async {
          await upgradedDb.close();
        });

        final upgradedRepo = BibleRepository(upgradedDb);
        expect(
          await upgradedRepo.isFts4Available(),
          await BibleDatabase.isFts4Supported(upgradedDb),
        );

        final migratedVerse = await upgradedRepo.getVerse(40, 6, 33);
        expect(migratedVerse?.textNorm, 'все царство тестовая строка');

        final bookmarks = await upgradedRepo.listBookmarks();
        expect(bookmarks, hasLength(1));
        expect(bookmarks.first.note, 'Моя заметка');

        final hits = await upgradedRepo.searchVerses('все царств');
        expect(hits, hasLength(1));
        expect(hits.first.book.abbr, 'Мф');
        expect(hits.first.verse.verse, 33);
      },
    );

    test('searchVerses works with FTS4 and identical LIKE fallback', () async {
      await repository.loadBooksFromAssets();

      const syntheticVerses = <Verse>[
        Verse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: '«Царство» — всё тестовое слово!',
        ),
        Verse(
          bookId: 40,
          chapter: 6,
          verse: 34,
          text: 'Второй ёжик: царствие и свет.',
        ),
        Verse(
          bookId: 46,
          chapter: 13,
          verse: 4,
          text: 'Третья синтетическая строка про царство.',
        ),
      ];

      await db.transaction((txn) async {
        for (final verse in syntheticVerses) {
          await txn.insert(BibleDatabase.versesTable, verse.toMap());
        }
      });

      for (final forceLike in const <bool>[false, true]) {
        // Prefix search case-insensitively
        final kingdomHits = await repository.searchVerses(
          'ЦАРСТВ',
          forceLikeFallback: forceLike,
        );
        expect(kingdomHits.map((h) => h.verse.verse).toList(), <int>[
          33,
          34,
          4,
        ]);

        // ё == е equivalence in both directions
        final yoHits = await repository.searchVerses(
          'все',
          forceLikeFallback: forceLike,
        );
        expect(yoHits.map((h) => h.verse.verse).toList(), <int>[33]);

        final reverseYoHits = await repository.searchVerses(
          'ёж',
          forceLikeFallback: forceLike,
        );
        expect(reverseYoHits.map((h) => h.verse.verse).toList(), <int>[34]);

        // Multi-word AND + punctuation ignored in query
        final phraseHits = await repository.searchVerses(
          '«Второй», свет!',
          forceLikeFallback: forceLike,
        );
        expect(phraseHits.map((h) => h.verse.verse).toList(), <int>[34]);

        // Pagination (limit & offset)
        final page1 = await repository.searchVerses(
          'царств',
          limit: 2,
          offset: 0,
          forceLikeFallback: forceLike,
        );
        final page2 = await repository.searchVerses(
          'царств',
          limit: 2,
          offset: 2,
          forceLikeFallback: forceLike,
        );
        expect(page1.map((h) => h.verse.verse).toList(), <int>[33, 34]);
        expect(page2.map((h) => h.verse.verse).toList(), <int>[4]);
      }
    });

    test(
      'recordRecentPassage caps at 5 newest-first and persists AppSettings',
      () async {
        await repository.loadBooksFromAssets();
        expect(await repository.getLastOpenedPassage(), isNull);

        for (var i = 1; i <= 6; i++) {
          await repository.recordRecentPassage(
            bookId: 40,
            chapter: i,
            verse: i,
            openedAt: i * 1000,
          );
        }

        // Re-opening chapter 2 moves it to the front without duplicating
        await repository.recordRecentPassage(
          bookId: 40,
          chapter: 2,
          verse: 2,
          openedAt: 9999,
        );

        final recent = await repository.listRecentPassages();
        expect(recent, hasLength(5));
        expect(recent.map((r) => r.chapter).toList(), <int>[2, 6, 5, 4, 3]);
        expect((await repository.getLastOpenedPassage())?.chapter, 2);

        // Default settings
        expect(await repository.loadSettings(), const AppSettings());

        // Save custom settings & reload
        const updated = AppSettings(
          fontSize: 21.0,
          lineHeight: 1.75,
          themeMode: AppThemeMode.amoled,
          fontFamily: ReaderFontFamily.serif,
          keepScreenOn: true,
          autoOpenVerse: false,
          leftHandedMode: true,
        );
        await repository.saveSettings(updated);
        expect(await repository.loadSettings(), updated);
      },
    );

    test(
      'onUpgrade v3 -> v4 adds recent_history and app_settings cleanly',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('bible_quick_v3_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });
        final dbPath = p.join(tempDir.path, 'legacy_v3.db');

        final v3Db = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 3,
            onCreate: (database, _) async {
              await database.execute('''
              CREATE TABLE books (
                id INTEGER PRIMARY KEY,
                code TEXT NOT NULL UNIQUE,
                name TEXT NOT NULL,
                chapters INTEGER NOT NULL,
                abbr TEXT NOT NULL
              )
            ''');
              await database.execute('''
              CREATE TABLE verses (
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                text TEXT NOT NULL,
                text_norm TEXT NOT NULL DEFAULT '',
                PRIMARY KEY (book_id, chapter, verse)
              )
            ''');
              await database.execute('''
              CREATE TABLE bookmarks (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                note TEXT,
                created_at INTEGER NOT NULL,
                UNIQUE(book_id, chapter, verse)
              )
            ''');
            },
          ),
        );
        await v3Db.insert('books', <String, Object?>{
          'id': 40,
          'code': 'МФ',
          'name': 'Матфея',
          'chapters': 28,
          'abbr': 'Мф',
        });
        await v3Db.insert('verses', <String, Object?>{
          'book_id': 40,
          'chapter': 5,
          'verse': 3,
          'text': 'Синтетический стих v3.',
          'text_norm': 'синтетический стих v3',
        });
        await v3Db.close();

        final upgradedDb = await BibleDatabase.open(
          factory: databaseFactoryFfi,
          path: dbPath,
        );
        addTearDown(() async {
          await upgradedDb.close();
        });

        final upgradedRepo = BibleRepository(upgradedDb);
        expect(
          (await upgradedRepo.getVerse(40, 5, 3))?.text,
          'Синтетический стих v3.',
        );

        await upgradedRepo.recordRecentPassage(
          bookId: 40,
          chapter: 5,
          verse: 3,
          openedAt: 12345,
        );
        expect((await upgradedRepo.getLastOpenedPassage())?.verse, 3);
      },
    );

    test(
      'onUpgrade v4 -> v5 creates memory_progress without deleting data',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('bible_quick_v4_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });
        final dbPath = p.join(tempDir.path, 'legacy_v4.db');

        final v4Db = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 4,
            onCreate: (database, _) async {
              await database.execute('''
              CREATE TABLE books (
                id INTEGER PRIMARY KEY,
                code TEXT NOT NULL UNIQUE,
                name TEXT NOT NULL,
                chapters INTEGER NOT NULL,
                abbr TEXT NOT NULL
              )
            ''');
              await database.execute('''
              CREATE TABLE verses (
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                text TEXT NOT NULL,
                text_norm TEXT NOT NULL DEFAULT '',
                PRIMARY KEY (book_id, chapter, verse)
              )
            ''');
              await database.execute('''
              CREATE TABLE bookmarks (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                note TEXT,
                created_at INTEGER NOT NULL,
                UNIQUE(book_id, chapter, verse)
              )
            ''');
              await database.execute('''
              CREATE TABLE recent_history (
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                opened_at INTEGER NOT NULL,
                PRIMARY KEY (book_id, chapter, verse)
              )
            ''');
              await database.execute('''
              CREATE TABLE app_settings (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL
              )
            ''');
            },
          ),
        );
        await v4Db.insert('books', <String, Object?>{
          'id': 19,
          'code': 'ПС',
          'name': 'Псалмы',
          'chapters': 150,
          'abbr': 'Пс',
        });
        await v4Db.insert('verses', <String, Object?>{
          'book_id': 19,
          'chapter': 104,
          'verse': 5,
          'text': 'Синтетический стих v4.',
          'text_norm': 'синтетический стих v4',
        });
        await v4Db.insert('recent_history', <String, Object?>{
          'book_id': 19,
          'chapter': 104,
          'verse': 5,
          'opened_at': 55555,
        });
        await v4Db.close();

        final upgradedDb = await BibleDatabase.open(
          factory: databaseFactoryFfi,
          path: dbPath,
        );
        addTearDown(() async {
          await upgradedDb.close();
        });

        final upgradedRepo = BibleRepository(upgradedDb);
        expect(
          (await upgradedRepo.getVerse(19, 104, 5))?.text,
          'Синтетический стих v4.',
        );
        expect((await upgradedRepo.getLastOpenedPassage())?.chapter, 104);

        const savedProgress = MemoryProgress(
          cardId: '19_104_5',
          box: 2,
          correctCount: 3,
          wrongCount: 1,
          streak: 2,
          lastReviewedAt: 1000,
          nextReviewAt: 2000,
        );
        await upgradedRepo.saveMemoryProgress(savedProgress);
        final loaded = await upgradedRepo.loadMemoryProgress();
        expect(loaded['19_104_5'], savedProgress);
      },
    );

    test(
      'getVerses, loadVersesForMemoryCards, and resetMemoryProgress work',
      () async {
        await repository.loadBooksFromAssets();
        await db.transaction((txn) async {
          for (final verse in const <Verse>[
            Verse(bookId: 40, chapter: 24, verse: 3, text: 'Синт 24:3.'),
            Verse(bookId: 40, chapter: 24, verse: 7, text: 'Синт 24:7.'),
            Verse(bookId: 40, chapter: 24, verse: 8, text: 'Синт 24:8.'),
          ]) {
            await txn.insert(BibleDatabase.versesTable, verse.toMap());
          }
        });

        expect(await repository.getVerses(40, 24, const <int>[]), isEmpty);
        final verses = await repository.getVerses(40, 24, const <int>[3, 8]);
        expect(verses.map((v) => v.verse).toList(), <int>[3, 8]);

        final card = memorizationCards.firstWhere((c) => c.id == '40_24_3-7-8');
        final unseededCard = memorizationCards.firstWhere(
          (c) => c.id == '19_104_5',
        );
        final loadedMap = await repository.loadVersesForMemoryCards(
          <MemoryCard>[card, unseededCard],
        );
        expect(loadedMap.keys, <String>['40_24_3-7-8']);
        expect(loadedMap['40_24_3-7-8']!.map((v) => v.verse).toList(), <int>[
          3,
          7,
          8,
        ]);

        const p1 = MemoryProgress(
          cardId: '40_24_3-7-8',
          box: 1,
          correctCount: 1,
        );
        const p2 = MemoryProgress(cardId: '19_104_5', box: 3, correctCount: 3);
        await repository.saveMemoryProgress(p1);
        await repository.saveMemoryProgress(p2);

        await repository.resetMemoryProgress(
          cardIds: const <String>['40_24_3-7-8'],
        );
        var allProgress = await repository.loadMemoryProgress();
        expect(allProgress.keys, <String>['19_104_5']);

        await repository.resetMemoryProgress();
        allProgress = await repository.loadMemoryProgress();
        expect(allProgress, isEmpty);
      },
    );

    test(
      'getMaxVersesByChapter computes per-chapter upper bounds dynamically',
      () async {
        await repository.loadBooksFromAssets();
        expect(await repository.getMaxVersesByChapter(), isEmpty);

        await db.transaction((txn) async {
          for (var v = 1; v <= 33; v++) {
            await txn.insert(
              BibleDatabase.versesTable,
              Verse(
                bookId: 49,
                chapter: 5,
                verse: v,
                text: 'Синтетический стих Эф 5:$v.',
              ).toMap(),
            );
          }
          for (var v = 1; v <= 2; v++) {
            await txn.insert(
              BibleDatabase.versesTable,
              Verse(
                bookId: 19,
                chapter: 117,
                verse: v,
                text: 'Синтетический стих Пс 117:$v.',
              ).toMap(),
            );
          }
        });

        final counts = await repository.getMaxVersesByChapter();
        expect(counts[(bookId: 49, chapter: 5)], 33);
        expect(counts[(bookId: 19, chapter: 117)], 2);
        expect(counts[(bookId: 40, chapter: 1)], isNull);
      },
    );

    test('verse_highlights CRUD, onUpgrade v5 -> v6, and loadVerseTextsForKeys work', () async {
      await repository.loadBooksFromAssets();
      await db.transaction((txn) async {
        await txn.insert(
          BibleDatabase.versesTable,
          const Verse(
            bookId: 40,
            chapter: 6,
            verse: 33,
            text: 'Синтетический стих для выделений и экспорта.',
          ).toMap(),
        );
      });

      final first = await repository.addVerseHighlight(
        bookId: 40,
        chapter: 6,
        verse: 33,
        startOffset: 0,
        endOffset: 13,
        color: HighlightColor.yellow,
        createdAt: 1000,
      );
      final second = await repository.addVerseHighlight(
        bookId: 40,
        chapter: 6,
        verse: 33,
        startOffset: 19,
        endOffset: 22,
        color: HighlightColor.green,
        createdAt: 2000,
      );

      expect(await repository.getChapterHighlights(40, 6), <VerseHighlight>[
        first,
        second,
      ]);
      expect(await repository.listAllHighlights(), <VerseHighlight>[
        second,
        first,
      ]);

      final loadedTexts = await repository.loadVerseTextsForKeys(
        const <({int bookId, int chapter, int verse})>[
          (bookId: 40, chapter: 6, verse: 33),
        ],
      );
      expect(
        loadedTexts[(bookId: 40, chapter: 6, verse: 33)],
        'Синтетический стих для выделений и экспорта.',
      );

      expect(await repository.removeVerseHighlight(first.id!), isTrue);
      expect(await repository.getChapterHighlights(40, 6), <VerseHighlight>[
        second,
      ]);
      expect(
        await repository.clearVerseHighlights(
          bookId: 40,
          chapter: 6,
          verse: 33,
        ),
        1,
      );
      expect(await repository.listAllHighlights(), isEmpty);

      // Verify onUpgrade v5 -> v6 keeps existing memory_progress untouched
      final tempDir = Directory.systemTemp.createTempSync('bible_quick_v5_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });
      final dbPath = p.join(tempDir.path, 'legacy_v5.db');
      final v5Db = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 5,
          onCreate: (database, _) async {
            await database.execute('''
              CREATE TABLE books (
                id INTEGER PRIMARY KEY,
                code TEXT NOT NULL UNIQUE,
                name TEXT NOT NULL,
                chapters INTEGER NOT NULL,
                abbr TEXT NOT NULL
              )
            ''');
            await database.execute('''
              CREATE TABLE verses (
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                text TEXT NOT NULL,
                text_norm TEXT NOT NULL DEFAULT '',
                PRIMARY KEY (book_id, chapter, verse)
              )
            ''');
            await database.execute('''
              CREATE TABLE bookmarks (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                note TEXT,
                created_at INTEGER NOT NULL,
                UNIQUE(book_id, chapter, verse)
              )
            ''');
            await database.execute('''
              CREATE TABLE recent_history (
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                opened_at INTEGER NOT NULL,
                PRIMARY KEY (book_id, chapter, verse)
              )
            ''');
            await database.execute('''
              CREATE TABLE app_settings (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL
              )
            ''');
            await database.execute('''
              CREATE TABLE memory_progress (
                card_id TEXT PRIMARY KEY,
                box INTEGER NOT NULL DEFAULT 0,
                correct_count INTEGER NOT NULL DEFAULT 0,
                wrong_count INTEGER NOT NULL DEFAULT 0,
                streak INTEGER NOT NULL DEFAULT 0,
                last_reviewed_at INTEGER NOT NULL DEFAULT 0,
                next_review_at INTEGER NOT NULL DEFAULT 0
              )
            ''');
          },
        ),
      );
      await v5Db.insert(
        'memory_progress',
        const MemoryProgress(cardId: '19_104_5', box: 2).toMap(),
      );
      await v5Db.close();

      final upgradedDb = await BibleDatabase.open(
        factory: databaseFactoryFfi,
        path: dbPath,
      );
      addTearDown(() async {
        await upgradedDb.close();
      });
      final upgradedRepo = BibleRepository(upgradedDb);
      expect((await upgradedRepo.loadMemoryProgress())['19_104_5']?.box, 2);

      final addedAfterUpgrade = await upgradedRepo.addVerseHighlight(
        bookId: 40,
        chapter: 6,
        verse: 33,
        startOffset: 0,
        endOffset: 5,
        color: HighlightColor.blue,
        createdAt: 500,
      );
      expect(addedAfterUpgrade.id, isNotNull);
    });

    test(
      'onUpgrade v6 -> v7 preserves NWT data alongside Synodal verses',
      () async {
        final tempDir = Directory.systemTemp.createTempSync(
          'bible_quick_v6_v7_',
        );
        addTearDown(() => tempDir.deleteSync(recursive: true));
        final dbPath = p.join(tempDir.path, 'legacy_v6.db');

        final v6Db = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 6,
            onCreate: (database, _) async {
              await database.execute('''
              CREATE TABLE books (
                id INTEGER PRIMARY KEY,
                code TEXT NOT NULL UNIQUE,
                name TEXT NOT NULL,
                chapters INTEGER NOT NULL,
                abbr TEXT NOT NULL
              )
            ''');
              await database.execute('''
              CREATE TABLE verses (
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                text TEXT NOT NULL,
                text_norm TEXT NOT NULL DEFAULT '',
                PRIMARY KEY (book_id, chapter, verse)
              )
            ''');
              await database.execute('''
              CREATE TABLE bookmarks (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                note TEXT,
                created_at INTEGER NOT NULL,
                UNIQUE(book_id, chapter, verse)
              )
            ''');
              await database.execute('''
              CREATE TABLE recent_history (
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                opened_at INTEGER NOT NULL,
                PRIMARY KEY (book_id, chapter, verse)
              )
            ''');
              await database.execute('''
              CREATE TABLE app_settings (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL
              )
            ''');
              await database.execute('''
              CREATE TABLE memory_progress (
                card_id TEXT PRIMARY KEY,
                box INTEGER NOT NULL DEFAULT 0,
                correct_count INTEGER NOT NULL DEFAULT 0,
                wrong_count INTEGER NOT NULL DEFAULT 0,
                streak INTEGER NOT NULL DEFAULT 0,
                last_reviewed_at INTEGER NOT NULL DEFAULT 0,
                next_review_at INTEGER NOT NULL DEFAULT 0
              )
            ''');
              await database.execute('''
              CREATE TABLE verse_highlights (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL,
                verse INTEGER NOT NULL,
                start_offset INTEGER NOT NULL,
                end_offset INTEGER NOT NULL,
                color TEXT NOT NULL,
                created_at INTEGER NOT NULL
              )
            ''');
            },
          ),
        );

        await v6Db.insert('books', const <String, Object?>{
          'id': 40,
          'code': 'МФ',
          'name': 'Матфея',
          'chapters': 28,
          'abbr': 'Мф',
        });
        await v6Db.insert(
          'verses',
          const Verse(
            bookId: 40,
            chapter: 6,
            verse: 33,
            text: 'Прежний стих ПНМ.',
            textNorm: 'прежний стих пнм',
          ).toMap(),
        );
        await v6Db.insert('verse_highlights', const <String, Object?>{
          'book_id': 40,
          'chapter': 6,
          'verse': 33,
          'start_offset': 0,
          'end_offset': 7,
          'color': 'yellow',
          'created_at': 1234,
        });
        await v6Db.close();

        final upgradedDb = await BibleDatabase.open(
          factory: databaseFactoryFfi,
          path: dbPath,
        );
        addTearDown(() => upgradedDb.close());
        final upgradedRepo = BibleRepository(upgradedDb);

        // v9 drops the verse indexes that v7 created.
        final legacyIndexes = await upgradedDb.query(
          'sqlite_master',
          where: 'type = ? AND name IN (?, ?)',
          whereArgs: <Object>[
            'index',
            BibleDatabase.versesLookupIndex,
            BibleDatabase.versesNormIndex,
          ],
        );
        expect(legacyIndexes, isEmpty);

        final nwtVerse = await upgradedRepo.getVerse(
          40,
          6,
          33,
          translation: BibleTranslation.nwt,
        );
        expect(nwtVerse?.text, 'Прежний стих ПНМ.');

        final nwtHl = await upgradedRepo.getChapterHighlights(
          40,
          6,
          translation: BibleTranslation.nwt,
        );
        expect(nwtHl, hasLength(1));

        await upgradedRepo.replaceTranslationVerses(
          BibleTranslation.synodal,
          const <Verse>[
            Verse(
              bookId: 40,
              chapter: 6,
              verse: 33,
              text: 'Ищите же прежде Царства Божия и правды Его.',
              textNorm: 'ищите же прежде царства божия и правды его',
            ),
          ],
        );

        expect(
          (await upgradedRepo.getVerse(
            40,
            6,
            33,
            translation: BibleTranslation.nwt,
          ))?.text,
          'Прежний стих ПНМ.',
        );
        expect(
          (await upgradedRepo.getVerse(
            40,
            6,
            33,
            translation: BibleTranslation.synodal,
          ))?.text,
          contains('Царства Божия'),
        );
      },
    );

    test(
      'SynodalAssetImporter loads all 31169 Synodal verses from bundled asset',
      () async {
        await repository.loadBooksFromAssets();
        final importer = SynodalAssetImporter(repository);

        final count = await importer.ensureImported();
        expect(count, 31169);
        expect(
          await repository.getVersesCount(
            translation: BibleTranslation.synodal,
          ),
          31169,
        );

        // Idempotent second call skips re-parsing
        expect(await importer.ensureImported(), 31169);

        final ps82 = await repository.getVerse(
          19,
          82,
          19,
          translation: BibleTranslation.synodal,
        );
        expect(ps82?.text, contains('имя Господь'));

        final job39 = await repository.getVerse(
          18,
          39,
          31,
          translation: BibleTranslation.synodal,
        );
        expect(job39?.text, contains('продолжал Господь'));

        final rom14 = await repository.getVerse(
          45,
          14,
          24,
          translation: BibleTranslation.synodal,
        );
        expect(rom14?.text, contains('Могущему же утвердить'));

        final cor2 = await repository.getVerse(
          47,
          13,
          13,
          translation: BibleTranslation.synodal,
        );
        expect(cor2?.text, contains('Благодать Господа нашего'));

        final hits = await repository.searchVerses(
          'Господь Которого одного',
          translation: BibleTranslation.synodal,
        );
        expect(hits, isNotEmpty);
        expect(hits.first.book.name, 'Псалтирь');
      },
    );

    test(
      'getChapterFootnotes orders notes and filters by translation',
      () async {
        Future<void> insertFootnote({
          required String translation,
          required int verse,
          required int noteNumber,
          int? offset,
          String label = '',
          String text = 'Note',
        }) {
          return db.insert(BibleDatabase.footnotesTable, <String, Object?>{
            'translation': translation,
            'book_id': 1,
            'chapter': 1,
            'verse': verse,
            'note_number': noteNumber,
            'label': label,
            'text': '$text $noteNumber',
            'offset': offset,
          });
        }

        await insertFootnote(
          translation: 'nwt',
          verse: 2,
          noteNumber: 4,
          offset: null,
        );
        await insertFootnote(
          translation: 'nwt',
          verse: 1,
          noteNumber: 2,
          offset: 10,
        );
        await insertFootnote(
          translation: 'nwt',
          verse: 2,
          noteNumber: 3,
          offset: 5,
        );
        await insertFootnote(
          translation: 'nwt',
          verse: 1,
          noteNumber: 1,
          offset: null,
        );
        await insertFootnote(
          translation: 'nwt',
          verse: 1,
          noteNumber: 5,
          offset: 2,
          label: 'Gen 1:1',
        );
        await insertFootnote(
          translation: BibleTranslation.srp.id,
          verse: 1,
          noteNumber: 9,
          offset: 0,
        );
        await insertFootnote(
          translation: 'nwt',
          verse: 1,
          noteNumber: 6,
          offset: 0,
        );
        await db.insert(BibleDatabase.footnotesTable, <String, Object?>{
          'translation': 'nwt',
          'book_id': 1,
          'chapter': 2,
          'verse': 1,
          'note_number': 1,
          'label': '',
          'text': 'Other chapter',
          'offset': null,
        });

        final nwtNotes = await repository.getChapterFootnotes(1, 1);
        expect(nwtNotes.map((f) => f.noteNumber).toList(), <int>[
          6,
          5,
          2,
          1,
          3,
          4,
        ]);
        expect(nwtNotes[1].label, 'Gen 1:1');
        expect(nwtNotes[1].offset, 2);
        expect(nwtNotes[3].offset, isNull);
        expect(nwtNotes[3].text, 'Note 1');

        final srpNotes = await repository.getChapterFootnotes(
          1,
          1,
          translation: BibleTranslation.srp,
        );
        expect(srpNotes.map((f) => f.noteNumber).toList(), <int>[9]);
        expect(
          await repository.getChapterFootnotes(
            1,
            2,
            translation: BibleTranslation.srp,
          ),
          isEmpty,
        );
      },
    );

    test(
      'getChapterHeadings orders by afterVerse/order and filters translation',
      () async {
        Future<void> insertHeading({
          required String translation,
          required int chapter,
          required int afterVerse,
          required int order,
          required String kind,
          required String text,
        }) {
          return db.insert(BibleDatabase.headingsTable, <String, Object?>{
            'translation': translation,
            'book_id': 19,
            'chapter': chapter,
            'after_verse': afterVerse,
            'ord': order,
            'kind': kind,
            'text': text,
          });
        }

        await insertHeading(
          translation: 'nwt',
          chapter: 1,
          afterVerse: 2,
          order: 1,
          kind: 'note',
          text: 'Note after verse two',
        );
        await insertHeading(
          translation: 'nwt',
          chapter: 1,
          afterVerse: 0,
          order: 1,
          kind: 'section',
          text: 'Second before verse one',
        );
        await insertHeading(
          translation: 'nwt',
          chapter: 1,
          afterVerse: 0,
          order: 0,
          kind: 'superscription',
          text: 'Title',
        );
        await insertHeading(
          translation: 'nwt',
          chapter: 1,
          afterVerse: 2,
          order: 0,
          kind: 'section',
          text: 'Acrostic',
        );
        await insertHeading(
          translation: 'nwt',
          chapter: 1,
          afterVerse: 1,
          order: 0,
          kind: 'section',
          text: 'Between verses',
        );
        await insertHeading(
          translation: 'nwt',
          chapter: 2,
          afterVerse: 0,
          order: 0,
          kind: 'superscription',
          text: 'Other chapter',
        );
        await insertHeading(
          translation: BibleTranslation.srp.id,
          chapter: 1,
          afterVerse: 0,
          order: 0,
          kind: 'superscription',
          text: 'Srp title',
        );

        final nwtHeadings = await repository.getChapterHeadings(19, 1);
        expect(nwtHeadings.map((h) => h.text).toList(), <String>[
          'Title',
          'Second before verse one',
          'Between verses',
          'Acrostic',
          'Note after verse two',
        ]);
        expect(nwtHeadings.first.kind, HeadingKind.superscription);
        expect(nwtHeadings[1].order, 1);
        expect(nwtHeadings.last.kind, HeadingKind.note);
        expect(
          nwtHeadings.every((h) => h.bookId == 19 && h.chapter == 1),
          isTrue,
        );

        final srpHeadings = await repository.getChapterHeadings(
          19,
          1,
          translation: BibleTranslation.srp,
        );
        expect(srpHeadings.map((h) => h.text).toList(), <String>['Srp title']);
        expect(
          await repository.getChapterHeadings(
            19,
            2,
            translation: BibleTranslation.srp,
          ),
          isEmpty,
        );
      },
    );

    test(
      'onUpgrade v10 -> v11 adds headings table and preserves footnotes',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('bible_quick_v10_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });
        final dbPath = p.join(tempDir.path, 'legacy.db');

        final v10Db = await databaseFactoryFfi.openDatabase(
          dbPath,
          options: OpenDatabaseOptions(
            version: 10,
            onCreate: (database, _) async {
              await BibleDatabase.createSchema(database);
              await database.execute(
                'DROP TABLE ${BibleDatabase.headingsTable}',
              );
            },
          ),
        );
        await v10Db.insert(BibleDatabase.footnotesTable, <String, Object?>{
          'translation': 'nwt',
          'book_id': 40,
          'chapter': 6,
          'verse': 33,
          'note_number': 1,
          'label': 'Мф 6:33',
          'text': 'Preserved note.',
          'offset': 2,
        });
        await v10Db.close();

        final upgradedDb = await BibleDatabase.open(
          factory: databaseFactoryFfi,
          path: dbPath,
        );
        addTearDown(() async {
          await upgradedDb.close();
        });
        final upgradedRepo = BibleRepository(upgradedDb);

        final headingsTables = await upgradedDb.query(
          'sqlite_master',
          columns: <String>['name'],
          where: 'type = ? AND name = ?',
          whereArgs: <Object>['table', BibleDatabase.headingsTable],
        );
        expect(headingsTables, hasLength(1));
        expect(
          (await upgradedRepo.getChapterFootnotes(40, 6)).single.text,
          'Preserved note.',
        );

        await upgradedDb.insert(BibleDatabase.headingsTable, <String, Object?>{
          'translation': 'nwt',
          'book_id': 19,
          'chapter': 3,
          'after_verse': 0,
          'ord': 0,
          'kind': 'superscription',
          'text': 'Upgraded title',
        });
        final headings = await upgradedRepo.getChapterHeadings(19, 3);
        expect(headings.single.text, 'Upgraded title');
        expect(headings.single.kind, HeadingKind.superscription);
      },
    );

    test(
      'getImportedTranslations reports distinct translations in enum order',
      () async {
        await db.insert(BibleDatabase.booksTable, <String, Object?>{
          'id': 40,
          'code': 'МФ',
          'name': 'Матфея',
          'chapters': 28,
          'abbr': 'Мф',
        });
        await db.insert(BibleDatabase.versesTable, <String, Object?>{
          ...const Verse(
            bookId: 40,
            chapter: 6,
            verse: 33,
            text: 'Синодальный стих.',
          ).toMap(),
          'translation': BibleTranslation.synodal.id,
        });
        await db.insert(BibleDatabase.versesTable, <String, Object?>{
          ...const Verse(
            bookId: 40,
            chapter: 6,
            verse: 34,
            text: 'Стих перевода нового мира.',
          ).toMap(),
          'translation': BibleTranslation.nwt.id,
        });

        final imported = await repository.getImportedTranslations();
        expect(imported.toList(), <BibleTranslation>[
          BibleTranslation.nwt,
          BibleTranslation.synodal,
        ]);

        await db.delete(BibleDatabase.versesTable);
        expect(await repository.getImportedTranslations(), isEmpty);
      },
    );
  });
}
