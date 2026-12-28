import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/haptics.dart';
import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/widgets/swipe_action.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const Key _childKey = Key('swipe_child');
const Key _backgroundKey = Key('swipe_background');
const Key _swipeKey = Key('swipe');

Widget _host({
  required VoidCallback onDismissed,
  Future<bool> Function()? onConfirmDismiss,
  bool reduceMotion = false,
}) {
  return MaterialApp(
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 400,
              height: 80,
              child: AppSwipeAction(
                key: _swipeKey,
                background: const ColoredBox(
                  key: _backgroundKey,
                  color: Color(0xFFB3261E),
                ),
                onConfirmDismiss: onConfirmDismiss,
                onDismissed: onDismissed,
                child: Container(
                  key: _childKey,
                  color: const Color(0xFFFFFFFF),
                  alignment: Alignment.centerLeft,
                  child: const Text('Строка'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

double _childDx(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(_childKey)).dx;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppSwipeAction', () {
    late List<String> fired;

    setUp(() {
      fired = <String>[];
      AppHaptics.reset();
      AppHaptics.enabled = true;
      AppHaptics.onFired = fired.add;
      // Every call gets its own 100 ms step, so the 50 ms rate limit never
      // hides an extra tick: any extra call shows up in `fired`.
      var tick = 0;
      AppHaptics.clock = () =>
          DateTime(2026, 1, 1).add(Duration(milliseconds: 100 * tick++));
    });

    tearDown(() {
      AppHaptics.onFired = null;
      AppHaptics.clock = DateTime.now;
      AppHaptics.reset();
      AppHaptics.enabled = true;
    });

    testWidgets('row follows the finger and springs back below the threshold', (
      tester,
    ) async {
      var dismissed = 0;
      await tester.pumpWidget(_host(onDismissed: () => dismissed++));

      // Background stays hidden at rest.
      expect(find.byKey(_backgroundKey), findsNothing);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(_childKey)),
      );
      await gesture.moveBy(const Offset(-100, 0));
      await tester.pump();

      expect(_childDx(tester), closeTo(-100, 0.01));
      expect(find.byKey(_backgroundKey), findsOneWidget);
      expect(fired, isEmpty);

      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(_childDx(tester), lessThan(0));
      expect(_childDx(tester), greaterThan(-100));

      await tester.pumpAndSettle();
      expect(_childDx(tester), closeTo(0, 0.01));
      expect(dismissed, 0);
      expect(fired, isEmpty);
      expect(find.byKey(_backgroundKey), findsNothing);
    });

    testWidgets('selection haptic ticks once when the threshold is crossed', (
      tester,
    ) async {
      await tester.pumpWidget(_host(onDismissed: () {}));

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(_childKey)),
      );
      Future<void> move(double dx) async {
        await gesture.moveBy(Offset(dx, 0));
        await tester.pump();
      }

      await move(-80);
      expect(fired, isEmpty);
      await move(-120); // crosses 160
      expect(fired, <String>['selection']);
      await move(-40);
      await move(-40);
      await move(-40);
      expect(fired, <String>['selection']);
      await move(240); // back below the threshold, re-arms
      expect(fired, <String>['selection']);
      await move(-120); // second crossing
      expect(fired, <String>['selection', 'selection']);
      await move(240);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(fired, <String>['selection', 'selection']);
    });

    testWidgets(
      'release below the threshold hands the leftward velocity to the spring',
      (tester) async {
        var dismissed = 0;
        await tester.pumpWidget(_host(onDismissed: () => dismissed++));

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(_childKey)),
        );
        // Moves are 20 ms apart: the velocity tracker drops gaps over 40 ms.
        for (var i = 0; i < 4; i++) {
          await gesture.moveBy(
            const Offset(-30, 0),
            timeStamp: Duration(milliseconds: 20 * (i + 1)),
          );
        }
        await tester.pump();
        expect(_childDx(tester), closeTo(-120, 0.01));
        expect(fired, isEmpty);

        // Release with ~1500 px/s to the left: the spring first carries the
        // row further left (a spring released from rest would only move right
        // from -120), then brings it back to rest.
        await gesture.up(timeStamp: const Duration(milliseconds: 90));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        expect(_childDx(tester), lessThan(-125));

        await tester.pumpAndSettle();
        expect(_childDx(tester), closeTo(0, 0.01));
        expect(dismissed, 0);
      },
    );

    testWidgets(
      'release past the threshold leaves on the spring and dismisses once',
      (tester) async {
        var dismissed = 0;
        await tester.pumpWidget(_host(onDismissed: () => dismissed++));

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(_childKey)),
        );
        // Moves are 20 ms apart: the velocity tracker drops gaps over 40 ms.
        for (var i = 0; i < 4; i++) {
          await gesture.moveBy(
            const Offset(-50, 0),
            timeStamp: Duration(milliseconds: 20 * (i + 1)),
          );
        }
        await tester.pump();
        expect(_childDx(tester), closeTo(-200, 0.01));
        expect(fired, <String>['selection']);

        // Release with ~2500 px/s to the left: the commit spring carries the
        // gesture velocity, so in 16 ms the row is far past where a spring
        // released from rest would be (-208).
        await gesture.up(timeStamp: const Duration(milliseconds: 90));
        await tester.pump();
        expect(dismissed, 0);

        await tester.pump(const Duration(milliseconds: 16));
        expect(_childDx(tester), lessThan(-230));
        expect(dismissed, 0);

        await tester.pumpAndSettle();
        expect(_childDx(tester), closeTo(-400, 0.01));
        expect(dismissed, 1);
        expect(fired, <String>['selection']);
      },
    );

    testWidgets('declined confirmation springs the row back', (tester) async {
      var dismissed = 0;
      var asked = 0;
      await tester.pumpWidget(
        _host(
          onDismissed: () => dismissed++,
          onConfirmDismiss: () async {
            asked++;
            return false;
          },
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(_childKey)),
      );
      await gesture.moveBy(const Offset(-200, 0));
      await tester.pump();
      expect(_childDx(tester), closeTo(-200, 0.01));
      expect(fired, <String>['selection']);

      await gesture.up();
      await tester.pump();
      expect(asked, 1);

      await tester.pumpAndSettle();
      expect(_childDx(tester), closeTo(0, 0.01));
      expect(dismissed, 0);
      expect(fired, <String>['selection']);
    });

    testWidgets('accepted confirmation leaves and dismisses once', (
      tester,
    ) async {
      var dismissed = 0;
      var asked = 0;
      await tester.pumpWidget(
        _host(
          onDismissed: () => dismissed++,
          onConfirmDismiss: () async {
            asked++;
            return true;
          },
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(_childKey)),
      );
      await gesture.moveBy(const Offset(-200, 0));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(asked, 1);

      await tester.pumpAndSettle();
      expect(dismissed, 1);
      expect(_childDx(tester), closeTo(-400, 0.01));
      expect(fired, <String>['selection']);
    });

    testWidgets('reduced motion keeps the row still and fades it out on commit', (
      tester,
    ) async {
      var dismissed = 0;
      await tester.pumpWidget(
        _host(onDismissed: () => dismissed++, reduceMotion: true),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(_childKey)),
      );
      await gesture.moveBy(const Offset(-200, 0));
      await tester.pump();
      expect(_childDx(tester), closeTo(0, 0.01));
      expect(find.byKey(_backgroundKey), findsNothing);
      expect(fired, <String>['selection']);
      expect(
        AppMotion.reduceMotionOf(tester.element(find.byKey(_swipeKey))),
        isTrue,
      );

      await gesture.up();
      await tester.pump();
      await tester.pump(AppMotion.fastEffectsDuration ~/ 2);
      final opacity = tester.widget<Opacity>(
        find
            .descendant(
              of: find.byKey(_swipeKey),
              matching: find.byType(Opacity),
            )
            .first,
      );
      expect(opacity.opacity, greaterThan(0));
      expect(opacity.opacity, lessThan(1));
      expect(dismissed, 0);

      await tester.pumpAndSettle();
      expect(dismissed, 1);
      expect(_childDx(tester), closeTo(0, 0.01));
    });

    testWidgets('reduced motion below the threshold does nothing on release', (
      tester,
    ) async {
      var dismissed = 0;
      await tester.pumpWidget(
        _host(onDismissed: () => dismissed++, reduceMotion: true),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(_childKey)),
      );
      await gesture.moveBy(const Offset(-100, 0));
      await tester.pump();
      expect(_childDx(tester), closeTo(0, 0.01));
      expect(fired, isEmpty);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(dismissed, 0);
      expect(fired, isEmpty);
      expect(_childDx(tester), closeTo(0, 0.01));
    });
  });

  group('records and bookmarks swipe with a threshold', () {
    late Database db;
    late BibleRepository repository;
    late List<Book> allBooks;
    late List<String> fired;

    setUp(() async {
      db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      repository = BibleRepository(db);
      await repository.loadBooksFromAssets();
      allBooks = await repository.getAllBooks();
      fired = <String>[];
      AppHaptics.reset();
      AppHaptics.enabled = true;
      AppHaptics.onFired = fired.add;
      var tick = 0;
      AppHaptics.clock = () =>
          DateTime(2026, 1, 1).add(Duration(milliseconds: 100 * tick++));
    });

    tearDown(() async {
      AppHaptics.onFired = null;
      AppHaptics.clock = DateTime.now;
      AppHaptics.reset();
      AppHaptics.enabled = true;
      await db.close();
    });

    void setViewport(WidgetTester tester, double width, double height) {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    }

    Future<void> flushFfiAndSettle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets(
      'bookmark swipe below the threshold springs back and keeps the bookmark',
      (tester) async {
        setViewport(tester, 412, 915);
        await tester.runAsync(
          () => repository.addBookmark(
            bookId: 46,
            chapter: 13,
            verse: 4,
            createdAt: 2000,
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: BookmarksScreen(repository: repository, books: allBooks),
          ),
        );
        await flushFfiAndSettle(tester);

        final row = find.byKey(const Key('bookmark_dismiss_46_13_4'));
        final tile = find.byKey(const Key('bookmark_tile_46_13_4'));
        expect(row, findsOneWidget);
        final restDx = tester.getTopLeft(tile).dx;
        final width = tester.getSize(row).width;

        final gesture = await tester.startGesture(tester.getCenter(row));
        await gesture.moveBy(Offset(-width * 0.2, 0));
        await tester.pump();
        expect(tester.getTopLeft(tile).dx, lessThan(restDx - width * 0.1));
        expect(fired, isEmpty);
        await gesture.up();
        await tester.pumpAndSettle();

        expect(tester.getTopLeft(tile).dx, closeTo(restDx, 0.01));
        expect(find.text('Закладка удалена'), findsNothing);
        expect(fired, isEmpty);
        final stored = await tester.runAsync(
          () => repository.isBookmarked(bookId: 46, chapter: 13, verse: 4),
        );
        expect(stored, isTrue);
      },
    );

    testWidgets(
      'bookmark swipe past the threshold ticks once, deletes and offers undo',
      (tester) async {
        setViewport(tester, 412, 915);
        await tester.runAsync(
          () => repository.addBookmark(
            bookId: 46,
            chapter: 13,
            verse: 4,
            createdAt: 2000,
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: BookmarksScreen(repository: repository, books: allBooks),
          ),
        );
        await flushFfiAndSettle(tester);

        final row = find.byKey(const Key('bookmark_dismiss_46_13_4'));
        final tile = find.byKey(const Key('bookmark_tile_46_13_4'));
        expect(row, findsOneWidget);
        final width = tester.getSize(row).width;

        final gesture = await tester.startGesture(tester.getCenter(row));
        await gesture.moveBy(Offset(-width * 0.3, 0));
        await tester.pump();
        expect(fired, isEmpty);
        await gesture.moveBy(Offset(-width * 0.2, 0));
        await tester.pump();
        expect(fired, <String>['selection']);
        await gesture.moveBy(Offset(-width * 0.1, 0));
        await tester.pump();
        expect(fired, <String>['selection']);

        await gesture.up();
        await tester.pumpAndSettle();
        await flushFfiAndSettle(tester);

        expect(tile, findsNothing);
        expect(find.text('Закладка удалена'), findsOneWidget);
        final storedAfterDelete = await tester.runAsync(
          () => repository.isBookmarked(bookId: 46, chapter: 13, verse: 4),
        );
        expect(storedAfterDelete, isFalse);

        await tester.tap(find.text('Отменить'));
        await flushFfiAndSettle(tester);

        expect(find.byKey(const Key('bookmark_tile_46_13_4')), findsOneWidget);
        expect(find.byKey(const Key('bookmark_dismiss_46_13_4')), findsOneWidget);
        final storedAfterUndo = await tester.runAsync(
          () => repository.isBookmarked(bookId: 46, chapter: 13, verse: 4),
        );
        expect(storedAfterUndo, isTrue);
      },
    );

    testWidgets(
      'record swipe asks for confirmation, springs back on cancel and deletes on confirm',
      (tester) async {
        setViewport(tester, 412, 915);
        await tester.runAsync(
          () => repository.addBibleRecord(
            text: 'Утренняя запись MF 6 33',
            createdAt: 1000,
            updatedAt: 1000,
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: BookmarksScreen(repository: repository, books: allBooks),
          ),
        );
        await flushFfiAndSettle(tester);
        await tester.tap(find.byKey(const Key('tab_records')));
        await tester.pumpAndSettle();

        final row = find.byKey(const Key('record_dismiss_1'));
        final card = find.byKey(const Key('record_card_1'));
        expect(row, findsOneWidget);
        final restDx = tester.getTopLeft(card).dx;
        final width = tester.getSize(row).width;

        // First swipe: cancel in the dialog and spring back.
        await tester.drag(row, Offset(-width * 0.6, 0));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('record_delete_dialog')), findsOneWidget);
        expect(fired, <String>['selection']);

        await tester.tap(find.text('Оставить'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('record_delete_dialog')), findsNothing);
        expect(tester.getTopLeft(card).dx, closeTo(restDx, 0.01));
        final kept = await tester.runAsync(() => repository.listBibleRecords());
        expect(kept, hasLength(1));

        // Second swipe: confirm and delete with undo.
        await tester.drag(row, Offset(-width * 0.6, 0));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('record_delete_dialog')), findsOneWidget);
        expect(fired, <String>['selection', 'selection']);

        await tester.tap(find.byKey(const Key('record_delete_confirm_button')));
        // First the dialog closes and the row leaves on the spring; the
        // storage removal only starts after that settle, so the FFI flush has
        // to run afterwards.
        await tester.pumpAndSettle();
        await flushFfiAndSettle(tester);
        expect(find.byKey(const Key('record_card_1')), findsNothing);
        expect(find.text('Запись удалена'), findsOneWidget);
        final deleted = await tester.runAsync(
          () => repository.listBibleRecords(),
        );
        expect(deleted, isEmpty);

        await tester.tap(find.text('Отменить'));
        await flushFfiAndSettle(tester);
        final restored = await tester.runAsync(
          () => repository.listBibleRecords(),
        );
        expect(restored, hasLength(1));
        final restoredId = restored!.single.id!;
        expect(find.byKey(Key('record_card_$restoredId')), findsOneWidget);
        expect(find.byKey(Key('record_dismiss_$restoredId')), findsOneWidget);
      },
    );
  });
}
