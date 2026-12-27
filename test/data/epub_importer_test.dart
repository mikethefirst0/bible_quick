import 'dart:io';
import 'dart:typed_data';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/data/epub_importer.dart';
import 'package:bib_go/domain/memorization/memory_progress.dart';
import 'package:bib_go/domain/models/heading.dart';
import 'package:bib_go/domain/models/verse_highlight.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../fixtures/synthetic_epub_builder.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const fixturePath = 'test/fixtures/synthetic_mini_bible.epub';

  late Database db;
  late BibleRepository repository;
  late EpubImporter importer;

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
    importer = EpubImporter(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('EpubImporter', () {
    test(
      'imports synthetic mini-EPUB in Isolate.run with progress and edge cases',
      () async {
        expect(
          File(fixturePath).existsSync(),
          isTrue,
          reason: 'Missing synthetic fixture $fixturePath',
        );

        final progressEvents = <EpubImportProgress>[];
        final report = await importer.importFile(
          fixturePath,
          onProgress: progressEvents.add,
        );

        expect(report.booksCount, 66);
        expect(report.chaptersCount, 1189);
        expect(report.versesCount, 1194);
        expect(
          report.missingVerses,
          List<MissingVerseEntry>.generate(
            11,
            (i) => MissingVerseEntry(bookId: 43, chapter: 8, verse: i + 1),
          ),
        );

        final stages = progressEvents.map((e) => e.stage).toSet();
        expect(
          stages,
          containsAll(<EpubImportStage>[
            EpubImportStage.readingArchive,
            EpubImportStage.parsingSpine,
            EpubImportStage.parsingChapters,
            EpubImportStage.savingToDatabase,
            EpubImportStage.completed,
          ]),
        );
        expect(progressEvents.last.stage, EpubImportStage.completed);
        expect(progressEvents.last.fraction, 1.0);

        final books = await repository.getAllBooks();
        expect(books, hasLength(66));

        // Book 1 ch 1: multi-verse sb, pageNum & noteref stripped
        final gen1 = await repository.getChapter(1, 1);
        expect(gen1.map((v) => v.verse).toList(), <int>[1, 2]);
        expect(gen1[0].text, 'Synthetic gen one alpha.');
        expect(gen1[1].text, 'Synthetic gen two.');

        // Book 1 ch 2: multi-paragraph sb -> sz continuation
        final gen2 = await repository.getVerse(1, 2, 1);
        expect(gen2?.text, 'Synthetic line one:\nSynthetic line two.');

        // Book 9 ch 2: sl continuation without anchor
        final sam2 = await repository.getVerse(9, 2, 1);
        expect(sam2?.text, 'Synthetic intro:\n— Synthetic continuation sl.');

        // Book 19 ch 1: ss book divider ignored, poetic continuation & U+00A0/U+202F stripped
        final ps1 = await repository.getChapter(19, 1);
        expect(
          ps1[0].text,
          'Synthetic psalm one line a,\nSynthetic psalm one line b.',
        );
        expect(ps1[1].text, 'Synthetic psalm two.');

        // Book 19 ch 3: sw superscription ignored, em preserved
        final ps3 = await repository.getVerse(19, 3, 1);
        expect(ps3?.text, 'Synthetic psalm three verse one. (Sela.)');

        // Book 19 ch 111: acrostic ss splitting a verse between sl and sz
        final ps111 = await repository.getChapter(19, 111);
        expect(ps111[0].text, 'Synthetic acrostic head.');
        expect(
          ps111[1].text,
          'Synthetic verse two part a,\nSynthetic verse two part b.',
        );

        // Book 31 ch 1: single-chapter book
        final oba1 = await repository.getVerse(31, 1, 1);
        expect(oba1?.text, 'Synthetic single chapter verse one.');

        // Book 35 ch 3 & Book 39 ch 4: ss postscript and sd editorial note excluded
        expect(
          (await repository.getVerse(35, 3, 1))?.text,
          'Synthetic prayer verse.',
        );
        expect(
          (await repository.getVerse(39, 4, 1))?.text,
          'Synthetic last OT verse.',
        );

        // Book 40 ch 17: omitted dash verse preserved
        final mat17 = await repository.getChapter(40, 17);
        expect(mat17[1].verse, 2);
        expect(mat17[1].text, '——');

        // Book 43 ch 8: verses 1..11 missing, starts at verse 12 cleanly
        expect(await repository.getVerse(43, 8, 1), isNull);
        expect(
          (await repository.getVerse(43, 8, 12))?.text,
          'Synthetic verse twelve.',
        );
        expect(
          (await repository.getVerse(43, 8, 13))?.text,
          'Synthetic verse thirteen.',
        );

        // Book 66 ch 22: prosaic sb continuation
        final rev22 = await repository.getVerse(66, 22, 1);
        expect(
          rev22?.text,
          'Synthetic final verse line one.\nSynthetic final verse line two.',
        );

        // Footnotes: 1 inline + 2 heading + 5 single-chapter + 1 omitted dash
        expect(report.footnotesCount, 9);
        // Headings: 1 book divider + 1 superscription + 2 acrostics + 2 closing
        expect(report.headingsCount, 6);

        final genFootnotes = await repository.getChapterFootnotes(1, 1);
        expect(genFootnotes, hasLength(1));
        final genNote = genFootnotes.single;
        expect(genNote.bookId, 1);
        expect(genNote.chapter, 1);
        expect(genNote.verse, 1);
        expect(genNote.noteNumber, 1);
        expect(genNote.label, 'Synth 1:1');
        expect(genNote.text, 'Synthetic note one.');
        expect(genNote.offset, 17);
        expect(genNote.hasInlineMarker, isTrue);

        final titleNotes = await repository.getChapterFootnotes(19, 3);
        expect(titleNotes, hasLength(1));
        expect(titleNotes.single.noteNumber, 11);
        expect(titleNotes.single.verse, 1);
        expect(titleNotes.single.label, 'Synth 3:1');
        expect(titleNotes.single.text, 'Synthetic title note.');
        expect(titleNotes.single.offset, isNull);

        final acrosticNotes = await repository.getChapterFootnotes(19, 111);
        expect(acrosticNotes, hasLength(1));
        expect(acrosticNotes.single.noteNumber, 50);
        expect(acrosticNotes.single.verse, 1);
        expect(acrosticNotes.single.label, 'Synth 111:1');
        expect(acrosticNotes.single.text, 'Synthetic acrostic note.');
        expect(acrosticNotes.single.offset, isNull);

        final obadiah = await repository.getBookById(31);
        final singleChapterNotes = await repository.getChapterFootnotes(31, 1);
        expect(singleChapterNotes, hasLength(1));
        expect(singleChapterNotes.single.noteNumber, 1);
        expect(singleChapterNotes.single.verse, 1);
        expect(singleChapterNotes.single.label, '${obadiah!.code} 1');
        expect(singleChapterNotes.single.text, 'Synthetic single note.');
        expect(singleChapterNotes.single.offset, isNull);

        final omittedNotes = await repository.getChapterFootnotes(40, 17);
        expect(omittedNotes, hasLength(1));
        expect(omittedNotes.single.verse, 2);
        expect(omittedNotes.single.label, 'Synth 17:2');
        expect(omittedNotes.single.text, 'Synthetic omitted note.');
        expect(omittedNotes.single.offset, 2);

        expect(await repository.getChapterFootnotes(1, 2), isEmpty);
        expect(await repository.getChapterFootnotes(47, 13), isEmpty);
        expect(await repository.getChapterFootnotes(66, 22), isEmpty);

        final ps1Headings = await repository.getChapterHeadings(19, 1);
        expect(ps1Headings, hasLength(1));
        expect(ps1Headings.single.kind, HeadingKind.section);
        expect(ps1Headings.single.afterVerse, 0);
        expect(ps1Headings.single.text, 'BOOK ONE');

        final ps3Headings = await repository.getChapterHeadings(19, 3);
        expect(ps3Headings, hasLength(1));
        expect(ps3Headings.single.kind, HeadingKind.superscription);
        expect(ps3Headings.single.afterVerse, 0);
        expect(ps3Headings.single.text, 'Synthetic psalm title.');

        final ps111Headings = await repository.getChapterHeadings(19, 111);
        expect(ps111Headings.map((h) => h.text).toList(), <String>[
          'A [aleph]',
          'B [bet]',
        ]);
        expect(ps111Headings.map((h) => h.afterVerse).toList(), <int>[1, 2]);

        final hab3Headings = await repository.getChapterHeadings(35, 3);
        expect(hab3Headings, hasLength(1));
        expect(hab3Headings.single.afterVerse, 1);
        expect(hab3Headings.single.text, 'Synthetic musical postscript.');

        final mal4Headings = await repository.getChapterHeadings(39, 4);
        expect(mal4Headings, hasLength(1));
        expect(mal4Headings.single.kind, HeadingKind.note);
        expect(mal4Headings.single.afterVerse, 1);
        expect(mal4Headings.single.text, '(Synthetic editorial divider.)');

        expect(await repository.getChapterHeadings(1, 1), isEmpty);
        expect(await repository.getChapterHeadings(40, 17), isEmpty);
      },
    );

    test(
      're-importing replaces verses cleanly and preserves bookmarks',
      () async {
        final first = await importer.importFile(fixturePath);

        final bm1 = await repository.addBookmark(
          bookId: 40,
          chapter: 6,
          verse: 33,
          note: 'Синтетическая 1',
          createdAt: 1000,
        );
        final bm2 = await repository.addBookmark(
          bookId: 46,
          chapter: 13,
          verse: 4,
          note: 'Синтетическая 2',
          createdAt: 2000,
        );
        const memoryProgress = MemoryProgress(
          cardId: '19_104_5',
          box: 3,
          correctCount: 3,
          streak: 3,
          lastReviewedAt: 1500,
          nextReviewAt: 25000,
        );
        await repository.saveMemoryProgress(memoryProgress);
        final savedHighlight = await repository.addVerseHighlight(
          bookId: 19,
          chapter: 1,
          verse: 2,
          startOffset: 0,
          endOffset: 9,
          color: HighlightColor.yellow,
          createdAt: 3000,
        );

        final second = await importer.importFile(fixturePath);

        expect(second.booksCount, first.booksCount);
        expect(second.chaptersCount, first.chaptersCount);
        expect(second.versesCount, first.versesCount);
        expect(second.footnotesCount, first.footnotesCount);
        expect(second.headingsCount, first.headingsCount);
        expect(await repository.getAllBooks(), hasLength(66));

        final footnotesAfterReimport = await repository.getChapterFootnotes(
          40,
          17,
        );
        expect(footnotesAfterReimport, hasLength(1));
        expect(footnotesAfterReimport.single.offset, 2);
        expect(footnotesAfterReimport.single.text, 'Synthetic omitted note.');

        final headingsAfterReimport = await repository.getChapterHeadings(
          19,
          111,
        );
        expect(headingsAfterReimport, hasLength(2));

        final bookmarksAfterReimport = await repository.listBookmarks();
        expect(bookmarksAfterReimport, <Object>[bm2, bm1]);
        final progressAfterReimport = await repository.loadMemoryProgress();
        expect(progressAfterReimport['19_104_5'], memoryProgress);
        expect(await repository.listAllHighlights(), <VerseHighlight>[
          savedHighlight,
        ]);

        // Full-text index is populated and searchable after re-import
        final hits = await repository.searchVerses('synthetic', limit: 20);
        expect(hits, isNotEmpty);
        expect(hits.first.verse.textNorm, isNotEmpty);
      },
    );

    test(
      'strict validation rejects invalid EPUBs without touching SQLite',
      () async {
        final invalidCases = <String, Uint8List>{
          '65 books': buildSyntheticMiniEpub(omitLastBook: true),
          'chapter count mismatch': buildSyntheticMiniEpub(
            dropChapterInBook1: true,
          ),
          'empty chapter': buildSyntheticMiniEpub(emptyChapterBook1Ch1: true),
          'chapter missing from spine': buildSyntheticMiniEpub(
            omitBook1Ch1FromSpine: true,
          ),
          'bibleversenav mismatch': buildSyntheticMiniEpub(
            mismatchVerseNav: true,
          ),
        };

        for (final entry in invalidCases.entries) {
          await expectLater(
            () => importer.importBytes(entry.value),
            throwsA(isA<EpubValidationException>()),
            reason: entry.key,
          );
          expect(await repository.getAllBooks(), isEmpty, reason: entry.key);
          expect(await repository.getChapter(1, 1), isEmpty, reason: entry.key);
        }
      },
    );
  });
}
