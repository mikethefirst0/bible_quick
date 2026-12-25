import 'package:bib_go/domain/bookmarks_controller.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/bookmark.dart';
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

  group('Bookmark', () {
    test('round-trips SQLite map and supports copyWith and equality', () {
      const original = Bookmark(
        id: 7,
        bookId: 40,
        chapter: 6,
        verse: 33,
        note: 'Заметка',
        createdAt: 1700000000000,
      );

      final roundTripped = Bookmark.fromMap(original.toMap());
      expect(roundTripped, equals(original));

      const unsaved = Bookmark(
        bookId: 46,
        chapter: 13,
        verse: 4,
        createdAt: 1700000001000,
      );
      expect(unsaved.toMap().containsKey('id'), isFalse);

      final clearedNote = original.copyWith(clearNote: true);
      expect(clearedNote.note, isNull);
    });
  });

  group('BookmarksController', () {
    test('sorts bookmarks newest-first and formats references', () {
      const older = Bookmark(
        id: 1,
        bookId: 40,
        chapter: 6,
        verse: 33,
        createdAt: 1000,
      );
      const newer = Bookmark(
        id: 2,
        bookId: 46,
        chapter: 13,
        verse: 4,
        createdAt: 2000,
      );

      final controller = BookmarksController(<Bookmark>[older, newer]);

      expect(controller.bookmarks, <Bookmark>[newer, older]);
      expect(
        controller.isBookmarked(bookId: 40, chapter: 6, verse: 33),
        isTrue,
      );
      expect(
        controller.isBookmarked(bookId: 40, chapter: 6, verse: 34),
        isFalse,
      );
      expect(BookmarksController.formatReference(older, matthew), 'Мф 6:33');
      expect(BookmarksController.formatReference(newer, cor1), '1 Кор 13:4');
    });

    test('upsert replaces matching verse and remove returns item for Undo', () {
      const initial = Bookmark(
        id: 1,
        bookId: 40,
        chapter: 6,
        verse: 33,
        createdAt: 1000,
      );
      final controller = BookmarksController(<Bookmark>[initial]);

      final updated = initial.copyWith(createdAt: 5000, note: 'Обновлено');
      controller.upsert(updated);
      expect(controller.bookmarks, hasLength(1));
      expect(controller.bookmarks.first, updated);

      final removed = controller.remove(bookId: 40, chapter: 6, verse: 33);
      expect(removed, updated);
      expect(controller.bookmarks, isEmpty);
      expect(controller.remove(bookId: 40, chapter: 6, verse: 33), isNull);

      // Undo restoration
      controller.upsert(removed!);
      expect(controller.bookmarks, <Bookmark>[updated]);
    });

    test('normalizeNote, find, and noteFor handle notes and blanks', () {
      expect(BookmarksController.normalizeNote(null), isNull);
      expect(BookmarksController.normalizeNote(''), isNull);
      expect(BookmarksController.normalizeNote('   \n\t '), isNull);
      expect(
        BookmarksController.normalizeNote('  Важная мысль  '),
        'Важная мысль',
      );

      const withNote = Bookmark(
        id: 1,
        bookId: 40,
        chapter: 6,
        verse: 33,
        note: '  Текст заметки  ',
        createdAt: 1000,
      );
      const blankNote = Bookmark(
        id: 2,
        bookId: 46,
        chapter: 13,
        verse: 4,
        note: '   ',
        createdAt: 2000,
      );
      final controller = BookmarksController(<Bookmark>[withNote, blankNote]);

      expect(controller.find(bookId: 40, chapter: 6, verse: 33), withNote);
      expect(controller.find(bookId: 1, chapter: 1, verse: 1), isNull);
      expect(
        controller.noteFor(bookId: 40, chapter: 6, verse: 33),
        'Текст заметки',
      );
      expect(controller.noteFor(bookId: 46, chapter: 13, verse: 4), isNull);
      expect(controller.noteFor(bookId: 1, chapter: 1, verse: 1), isNull);
    });
  });
}
