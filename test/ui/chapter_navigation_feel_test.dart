import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/haptics.dart';
import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/widgets/chapter_pager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  const matthew = Book(
    id: 40,
    code: 'МФ',
    name: 'Матфея',
    chapters: 28,
    abbr: 'Мф',
  );

  final fired = <String>[];
  late DateTime tick;

  setUp(() {
    AppHaptics.enabled = true;
    AppHaptics.reset();
    tick = DateTime(2026, 1, 1);
    AppHaptics.clock = () => tick = tick.add(const Duration(seconds: 1));
    AppHaptics.onFired = fired.add;
    fired.clear();
  });

  tearDown(() {
    AppHaptics.enabled = true;
    AppHaptics.reset();
    AppHaptics.clock = DateTime.now;
    AppHaptics.onFired = null;
  });

  void setViewport(WidgetTester tester, {Size size = const Size(400, 800)}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Widget buildPager({
    VoidCallback? onPrevious,
    VoidCallback? onNext,
    bool reduceMotion = false,
    bool scrollEnabled = true,
  }) {
    return MaterialApp(
      home: Builder(
        builder: (context) {
          return MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(disableAnimations: reduceMotion),
            child: Scaffold(
              body: ChapterPager(
                key: const ValueKey<String>('test_pager'),
                scrollEnabled: scrollEnabled,
                onPreviousChapter: onPrevious,
                onNextChapter: onNext,
                previousPage: const Center(
                  key: Key('page_prev'),
                  child: Text('Предыдущая'),
                ),
                currentPage: const Center(
                  key: Key('page_current'),
                  child: Text('Текущая'),
                ),
                nextPage: const Center(
                  key: Key('page_next'),
                  child: Text('Следующая'),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  PageController pageControllerOf(WidgetTester tester) {
    return tester.widget<PageView>(find.byType(PageView)).controller!;
  }

  Color verseBackground(WidgetTester tester, int verse) {
    final container = tester.widget<Container>(
      find
          .descendant(
            of: find
                .ancestor(
                  of: find.byKey(Key('verse_tile_$verse')),
                  matching: find.byType(AnimatedContainer),
                )
                .first,
            matching: find.byType(Container),
          )
          .first,
    );
    final decoration = container.decoration! as BoxDecoration;
    return decoration.color!;
  }

  FixedScrollMetrics metricsFor({required double width, required double page}) {
    return FixedScrollMetrics(
      minScrollExtent: 0,
      maxScrollExtent: 2 * width,
      pixels: page * width,
      viewportDimension: width,
      axisDirection: AxisDirection.right,
      devicePixelRatio: 1.0,
    );
  }

  group('ChapterPageScrollPhysics', () {
    const width = 400.0;
    final physics = const ChapterPageScrollPhysics();

    void expectSettles(
      ChapterPageScrollPhysics physics,
      double page,
      double velocity,
      double targetPage,
    ) {
      final simulation = physics.createBallisticSimulation(
        metricsFor(width: width, page: page),
        velocity,
      );
      expect(simulation, isA<ScrollSpringSimulation>());
      final spring = simulation! as ScrollSpringSimulation;
      // Same spring, same start, end and release velocity as the token build.
      final expected = ScrollSpringSimulation(
        AppMotion.slowSpatial,
        page * width,
        targetPage * width,
        velocity,
      );
      expect(spring.x(0.05), closeTo(expected.x(0.05), 1e-6));
      expect(spring.dx(0.05), closeTo(expected.dx(0.05), 1e-6));
      var t = 0.0;
      while (!spring.isDone(t) && t < 60) {
        t += 0.05;
      }
      expect(spring.isDone(t), isTrue);
      expect(spring.x(t), closeTo(targetPage * width, 0.01));
    }

    test('hands the release velocity to the slowSpatial settle spring', () {
      final page = 1.2;
      final simulation = physics.createBallisticSimulation(
        metricsFor(width: width, page: page),
        -1400,
      )! as ScrollSpringSimulation;
      final rest = ScrollSpringSimulation(
        AppMotion.slowSpatial,
        page * width,
        width,
        0,
      );
      expect(simulation.x(0.05), isNot(closeTo(rest.x(0.05), 1e-3)));
    });

    test('turns on a fling even below the distance threshold', () {
      expectSettles(physics, 1.05, 300, 2);
      expectSettles(physics, 1.05, -300, 1);
      expectSettles(physics, 0.95, -300, 0);
      expectSettles(physics, 0.95, 300, 1);
    });

    test('turns past 20% of the width and springs back below it', () {
      expectSettles(physics, 1.25, 0, 2);
      expectSettles(physics, 1.15, 0, 1);
      expectSettles(physics, 0.75, 0, 0);
      expectSettles(physics, 0.85, 0, 1);
    });

    test('a fling back cancels a pending turn', () {
      expectSettles(physics, 1.4, -600, 1);
      expectSettles(physics, 0.6, 600, 1);
    });

    test('blocks a turn towards a missing neighbour and stays centred at rest', () {
      const lastChapter = ChapterPageScrollPhysics(canGoNext: false);
      expectSettles(lastChapter, 1.3, 900, 1);
      expectSettles(lastChapter, 0.7, 0, 0);

      const firstChapter = ChapterPageScrollPhysics(canGoPrevious: false);
      expectSettles(firstChapter, 0.7, -900, 1);
      expect(
        firstChapter.createBallisticSimulation(
          metricsFor(width: width, page: 1.0),
          -900,
        ),
        isNull,
      );

      // Already resting on the current page: no settle needed.
      expect(
        physics.createBallisticSimulation(
          metricsFor(width: width, page: 1.0),
          0,
        ),
        isNull,
      );
      expect(
        lastChapter.createBallisticSimulation(
          metricsFor(width: width, page: 1.0),
          900,
        ),
        isNull,
      );
    });

    test('blocks finger offset towards a missing neighbour only', () {
      const lastChapter = ChapterPageScrollPhysics(canGoNext: false);
      final metrics = metricsFor(width: width, page: 1.0);
      expect(lastChapter.applyPhysicsToUserOffset(metrics, -30), 0);
      expect(lastChapter.applyPhysicsToUserOffset(metrics, 30), 30);

      const firstChapter = ChapterPageScrollPhysics(canGoPrevious: false);
      expect(firstChapter.applyPhysicsToUserOffset(metrics, 30), 0);
      expect(firstChapter.applyPhysicsToUserOffset(metrics, -30), -30);
    });
  });

  group('ChapterPager', () {
    testWidgets('page follows the finger and springs back below the threshold', (
      tester,
    ) async {
      setViewport(tester);
      var nextCount = 0;
      var prevCount = 0;
      await tester.pumpWidget(
        buildPager(
          onPrevious: () => prevCount++,
          onNext: () => nextCount++,
        ),
      );
      final controller = pageControllerOf(tester);
      final centerPixels = controller.position.viewportDimension;
      final restingLeft = tester
          .getTopLeft(find.byKey(const Key('page_current')))
          .dx;

      final gesture = await tester.startGesture(const Offset(200, 400));
      await gesture.moveBy(
        const Offset(-30, 0),
        timeStamp: const Duration(milliseconds: 100),
      );
      await gesture.moveBy(
        const Offset(-30, 0),
        timeStamp: const Duration(milliseconds: 300),
      );
      await tester.pump();

      // The page tracks the finger 1:1, and the next chapter preview slides in.
      expect(
        controller.position.pixels - centerPixels,
        closeTo(60, 0.5),
      );
      expect(
        tester.getTopLeft(find.byKey(const Key('page_current'))).dx,
        closeTo(restingLeft - 60, 0.5),
      );
      expect(find.byKey(const Key('page_next')), findsOneWidget);

      await gesture.up(timeStamp: const Duration(milliseconds: 320));
      await tester.pumpAndSettle();

      expect(controller.position.pixels, closeTo(centerPixels, 0.01));
      expect(nextCount, 0);
      expect(prevCount, 0);
      expect(fired, isEmpty);
    });

    testWidgets(
      'fling settles on the slowSpatial spring and commits once with a selection haptic',
      (tester) async {
        setViewport(tester);
        var nextCount = 0;
        var prevCount = 0;
        await tester.pumpWidget(
          buildPager(
            onPrevious: () => prevCount++,
            onNext: () => nextCount++,
          ),
        );
        final controller = pageControllerOf(tester);
        final centerPixels = controller.position.viewportDimension;

        await tester.fling(
          find.byType(ChapterPager),
          const Offset(-150, 0),
          900,
        );
        await tester.pump(const Duration(milliseconds: 40));
        // Still settling between chapters: the callback waits for the settle.
        expect(controller.position.pixels, greaterThan(centerPixels));
        expect(nextCount, 0);

        await tester.pumpAndSettle();
        expect(nextCount, 1);
        expect(prevCount, 0);
        expect(fired, <String>['selection']);
        // Without a parent chapter change the pager returns to the centre.
        expect(controller.position.pixels, closeTo(centerPixels, 0.01));

        await tester.fling(
          find.byType(ChapterPager),
          const Offset(150, 0),
          900,
        );
        await tester.pumpAndSettle();
        expect(prevCount, 1);
        expect(nextCount, 1);
        expect(fired, <String>['selection', 'selection']);
        expect(controller.position.pixels, closeTo(centerPixels, 0.01));
      },
    );

    testWidgets('slow drag past 20% of the width commits after the settle', (
      tester,
    ) async {
      setViewport(tester);
      var nextCount = 0;
      await tester.pumpWidget(buildPager(onNext: () => nextCount++));

      await tester.timedDrag(
        find.byType(ChapterPager),
        const Offset(-120, 0),
        const Duration(milliseconds: 800),
      );
      expect(nextCount, 0);
      expect(fired, isEmpty);

      await tester.pumpAndSettle();
      expect(nextCount, 1);
      expect(fired, <String>['selection']);
    });

    testWidgets('dragging towards a missing neighbour moves nothing and stays silent', (
      tester,
    ) async {
      setViewport(tester);
      var prevCount = 0;
      // No onNextChapter: chapter 6 would be the last chapter.
      await tester.pumpWidget(buildPager(onPrevious: () => prevCount++));
      final controller = pageControllerOf(tester);
      final centerPixels = controller.position.viewportDimension;

      final gesture = await tester.startGesture(const Offset(200, 400));
      await gesture.moveBy(
        const Offset(-30, 0),
        timeStamp: const Duration(milliseconds: 100),
      );
      await gesture.moveBy(
        const Offset(-60, 0),
        timeStamp: const Duration(milliseconds: 150),
      );
      await tester.pump();
      expect(controller.position.pixels, closeTo(centerPixels, 0.01));

      await gesture.up(timeStamp: const Duration(milliseconds: 160));
      await tester.pumpAndSettle();
      expect(controller.position.pixels, closeTo(centerPixels, 0.01));
      expect(fired, isEmpty);

      await tester.fling(
        find.byType(ChapterPager),
        const Offset(-200, 0),
        1200,
      );
      await tester.pumpAndSettle();
      expect(controller.position.pixels, closeTo(centerPixels, 0.01));
      expect(fired, isEmpty);
      expect(prevCount, 0);

      // The available direction keeps working.
      await tester.fling(
        find.byType(ChapterPager),
        const Offset(200, 0),
        1200,
      );
      await tester.pumpAndSettle();
      expect(prevCount, 1);
      expect(fired, <String>['selection']);
    });

    testWidgets('scrollEnabled false keeps the pager still and silent', (
      tester,
    ) async {
      setViewport(tester);
      var nextCount = 0;
      await tester.pumpWidget(
        buildPager(scrollEnabled: false, onNext: () => nextCount++),
      );
      final controller = pageControllerOf(tester);
      final centerPixels = controller.position.viewportDimension;

      await tester.fling(
        find.byType(ChapterPager),
        const Offset(-200, 0),
        1200,
      );
      await tester.pumpAndSettle();

      expect(controller.position.pixels, closeTo(centerPixels, 0.01));
      expect(nextCount, 0);
      expect(fired, isEmpty);
    });

    testWidgets('reduced motion turns the chapter on release without moving pages', (
      tester,
    ) async {
      setViewport(tester);
      var nextCount = 0;
      var prevCount = 0;
      await tester.pumpWidget(
        buildPager(
          reduceMotion: true,
          onPrevious: () => prevCount++,
          onNext: () => nextCount++,
        ),
      );
      expect(find.byType(PageView), findsNothing);
      final resting = tester.getTopLeft(find.byKey(const Key('page_current')));

      final gesture = await tester.startGesture(const Offset(200, 400));
      await gesture.moveBy(
        const Offset(-60, 0),
        timeStamp: const Duration(milliseconds: 100),
      );
      await gesture.moveBy(
        const Offset(-60, 0),
        timeStamp: const Duration(milliseconds: 160),
      );
      await tester.pump();
      expect(tester.getTopLeft(find.byKey(const Key('page_current'))), resting);
      expect(nextCount, 0);

      await gesture.up(timeStamp: const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(nextCount, 1);
      expect(prevCount, 0);
      expect(fired, <String>['selection']);

      // A slow short drag stays below the threshold and does nothing.
      await tester.timedDrag(
        find.byType(ChapterPager),
        const Offset(30, 0),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();
      expect(prevCount, 0);
      expect(fired, <String>['selection']);

      await tester.fling(
        find.byType(ChapterPager),
        const Offset(200, 0),
        1000,
      );
      await tester.pumpAndSettle();
      expect(prevCount, 1);
      expect(fired, <String>['selection', 'selection']);
    });
  });

  group('ReaderScreen chapter navigation', () {
    testWidgets(
      'dragging shows the cached neighbour preview and a fling commits one chapter',
      (tester) async {
        setViewport(tester);
        var nextTaps = 0;
        var prevTaps = 0;
        final peeked = <int>[];
        await tester.pumpWidget(
          MaterialApp(
            home: ReaderScreen(
              book: matthew,
              chapter: 6,
              verses: const <Verse>[
                Verse(
                  bookId: 40,
                  chapter: 6,
                  verse: 33,
                  text: 'Синтетический стих 33.',
                ),
              ],
              onPreviousChapter: () => prevTaps++,
              onNextChapter: () => nextTaps++,
              peekChapterVerses: (chapter) {
                peeked.add(chapter);
                return chapter == 7
                    ? const <Verse>[
                        Verse(
                          bookId: 40,
                          chapter: 7,
                          verse: 1,
                          text: 'Глава семь.',
                        ),
                      ]
                    : null;
              },
            ),
          ),
        );

        final gesture = await tester.startGesture(const Offset(200, 420));
        await gesture.moveBy(
          const Offset(-30, 0),
          timeStamp: const Duration(milliseconds: 100),
        );
        await gesture.moveBy(
          const Offset(-30, 0),
          timeStamp: const Duration(milliseconds: 300),
        );
        await tester.pump();

        expect(find.byKey(const Key('chapter_preview_7')), findsOneWidget);
        expect(find.byKey(const Key('reader_preview_header_7')), findsOneWidget);
        expect(find.textContaining('Глава семь.'), findsOneWidget);
        // The current chapter keeps its own keys without duplicates.
        expect(find.byKey(const Key('reader_large_header')), findsOneWidget);
        expect(find.byKey(const Key('verse_tile_33')), findsOneWidget);
        expect(peeked, contains(7));

        // Below the threshold: release springs back without turning.
        await gesture.up(timeStamp: const Duration(milliseconds: 320));
        await tester.pumpAndSettle();
        expect(nextTaps, 0);
        expect(prevTaps, 0);
        expect(fired, isEmpty);
        expect(find.byKey(const Key('chapter_preview_7')), findsNothing);

        await tester.fling(find.byType(ReaderScreen), const Offset(-150, 0), 900);
        await tester.pumpAndSettle();
        expect(nextTaps, 1);
        expect(prevTaps, 0);
        expect(fired, <String>['selection']);
        expect(find.byKey(const Key('verse_tile_33')), findsOneWidget);
      },
    );

    testWidgets('jumping to a verse fades the highlight in on defaultEffects', (
      tester,
    ) async {
      setViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: const <Verse>[
              Verse(
                bookId: 40,
                chapter: 6,
                verse: 33,
                text: 'Синтетический стих 33.',
              ),
            ],
            highlightedVerse: 33,
            highlightDuration: const Duration(milliseconds: 300),
          ),
        ),
      );
      final accent = Theme.of(
        tester.element(find.byKey(const Key('verse_tile_33'))),
      ).colorScheme.secondaryContainer;
      final animated = tester.widget<AnimatedContainer>(
        find
            .ancestor(
              of: find.byKey(const Key('verse_tile_33')),
              matching: find.byType(AnimatedContainer),
            )
            .first,
      );
      expect(animated.duration, AppMotion.defaultEffectsDuration);
      expect(animated.curve, AppMotion.defaultEffectsCurve);

      // First frame: plain verse background before the post-frame activation.
      expect(verseBackground(tester, 33), Colors.transparent);

      // Activation starts the fade-in from transparent.
      await tester.pump();
      expect(verseBackground(tester, 33), Colors.transparent);

      await tester.pump(const Duration(milliseconds: 100));
      final midwayIn = verseBackground(tester, 33);
      expect(midwayIn, isNot(Colors.transparent));
      expect(midwayIn, isNot(accent));

      await tester.pump(const Duration(milliseconds: 120));
      expect(verseBackground(tester, 33), accent);

      // Hold for the rest of highlightDuration, then fade out again.
      await tester.pump(const Duration(milliseconds: 50));
      expect(verseBackground(tester, 33), accent);
      await tester.pump(const Duration(milliseconds: 60));
      expect(verseBackground(tester, 33), accent);

      await tester.pump(const Duration(milliseconds: 100));
      final midwayOut = verseBackground(tester, 33);
      expect(midwayOut, isNot(Colors.transparent));
      expect(midwayOut, isNot(accent));

      await tester.pump(const Duration(milliseconds: 150));
      expect(verseBackground(tester, 33), Colors.transparent);
    });

    testWidgets('reduced motion commits the swipe without moving pages', (
      tester,
    ) async {
      setViewport(tester);
      var nextTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(disableAnimations: true),
                child: ReaderScreen(
                  book: matthew,
                  chapter: 6,
                  verses: const <Verse>[
                    Verse(
                      bookId: 40,
                      chapter: 6,
                      verse: 33,
                      text: 'Синтетический стих 33.',
                    ),
                  ],
                  onNextChapter: () => nextTaps++,
                ),
              );
            },
          ),
        ),
      );
      expect(find.byType(PageView), findsNothing);
      final resting = tester.getTopLeft(find.byKey(const Key('verse_tile_33')));

      await tester.fling(find.byType(ReaderScreen), const Offset(-150, 0), 900);
      await tester.pumpAndSettle();

      expect(nextTaps, 1);
      expect(fired, <String>['selection']);
      expect(
        tester.getTopLeft(find.byKey(const Key('verse_tile_33'))),
        resting,
      );
    });

    testWidgets('chapter preview does not overflow at 360 dp and text scale 2.0', (
      tester,
    ) async {
      setViewport(tester, size: const Size(360, 640));
      var nextTaps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2.0)),
                child: ReaderScreen(
                  book: matthew,
                  chapter: 6,
                  verses: const <Verse>[
                    Verse(
                      bookId: 40,
                      chapter: 6,
                      verse: 33,
                      text:
                          'Синтетический длинный стих тридцать три для проверки переноса строк.',
                    ),
                  ],
                  settings: const AppSettings(fontSize: 20.0, lineHeight: 1.6),
                  onNextChapter: () => nextTaps++,
                  peekChapterVerses: (chapter) => const <Verse>[
                    Verse(
                      bookId: 40,
                      chapter: 7,
                      verse: 1,
                      text:
                          'Соседняя глава с длинным стихом для проверки переноса строк на узком экране.',
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
      expect(tester.takeException(), isNull);

      final gesture = await tester.startGesture(const Offset(180, 320));
      await gesture.moveBy(
        const Offset(-30, 0),
        timeStamp: const Duration(milliseconds: 100),
      );
      await gesture.moveBy(
        const Offset(-30, 0),
        timeStamp: const Duration(milliseconds: 300),
      );
      await tester.pump();
      expect(find.byKey(const Key('chapter_preview_7')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await gesture.up(timeStamp: const Duration(milliseconds: 320));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(nextTaps, 0);
      expect(find.byKey(const Key('chapter_preview_7')), findsNothing);
    });
  });

  group('BibleReaderPage chapter swipe', () {
    late Database db;
    late BibleRepository repository;
    late List<Book> allBooks;

    setUp(() async {
      db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      repository = BibleRepository(db);
      await repository.loadBooksFromAssets();
      allBooks = await repository.getAllBooks();
      await db.transaction((txn) async {
        for (final entry in const <int, String>{
          5: 'Стих пятой главы.',
          6: 'Стих шестой главы.',
          7: 'Стих седьмой главы.',
        }.entries) {
          await txn.insert(
            BibleDatabase.versesTable,
            Verse(
              bookId: 40,
              chapter: entry.key,
              verse: 1,
              text: entry.value,
            ).toMap(),
          );
        }
      });
    });

    tearDown(() async {
      await db.close();
    });

    Future<void> flushFfiAndSettle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    testWidgets('swiping left and right loads the neighbouring chapters', (
      tester,
    ) async {
      setViewport(tester);
      final matthewBook = allBooks.firstWhere((b) => b.id == 40);

      await tester.pumpWidget(
        MaterialApp(
          home: BibleReaderPage(
            repository: repository,
            book: matthewBook,
            initialChapter: 6,
          ),
        ),
      );
      await flushFfiAndSettle(tester);
      expect(find.text('Матфея 6'), findsOneWidget);
      expect(find.textContaining('Стих шестой главы.'), findsOneWidget);

      await tester.fling(find.byType(ReaderScreen), const Offset(-150, 0), 900);
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);
      expect(find.text('Матфея 7'), findsOneWidget);
      expect(find.textContaining('Стих седьмой главы.'), findsOneWidget);
      expect(find.textContaining('Стих шестой главы.'), findsNothing);
      expect(fired, <String>['selection']);

      await tester.fling(find.byType(ReaderScreen), const Offset(150, 0), 900);
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);
      expect(find.text('Матфея 6'), findsOneWidget);
      expect(find.textContaining('Стих шестой главы.'), findsOneWidget);
      expect(find.textContaining('Стих седьмой главы.'), findsNothing);
      expect(fired, <String>['selection', 'selection']);
    });
  });
}
