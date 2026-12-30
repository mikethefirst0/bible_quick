import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/search_screen.dart';
import 'package:bib_go/ui/system_ui.dart';
import 'package:bib_go/ui/widgets/book_codes_sheet.dart';
import 'package:bib_go/ui/widgets/verse_note_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late List<Book> allBooks;

  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  Map<String, ThemeData> allThemes() => <String, ThemeData>{
    'light': AppTheme.lightTheme(),
    'dark': AppTheme.darkTheme(),
    'amoled': AppTheme.amoledTheme(),
    'goldLight': AppTheme.goldLightTheme(),
    'goldDark': AppTheme.goldDarkTheme(),
    'silverLight': AppTheme.silverLightTheme(),
    'silverDark': AppTheme.silverDarkTheme(),
    'dynamic': AppTheme.fromDynamicScheme(
      ColorScheme.fromSeed(seedColor: Colors.indigo),
    ),
  };

  /// Simulates a 360 dp wide edge-to-edge phone with status (24 dp) and
  /// navigation (48 dp) bar insets; [keyboard] emulates an open IME.
  void setEdgeToEdgePhone(
    WidgetTester tester, {
    double width = 360,
    double height = 640,
    double top = 24,
    double bottom = 48,
    double keyboard = 0,
  }) {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewPadding = FakeViewPadding(top: top, bottom: bottom);
    tester.view.padding = FakeViewPadding(
      top: top,
      bottom: keyboard > 0 ? 0 : bottom,
    );
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
  }

  Widget app(Widget home, {ThemeData? theme, double? textScale}) => MaterialApp(
    theme: theme ?? AppTheme.lightTheme(),
    builder: (context, child) {
      final scaled = textScale == null
          ? child
          : MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child ?? const SizedBox.shrink(),
            );
      return AppSystemUi.wrap(context, scaled);
    },
    home: home,
  );

  group('AppSystemUi', () {
    test('light overlay style uses transparent bars and dark icons', () {
      final style = AppSystemUi.overlayStyleFor(Brightness.light);
      expect(style.statusBarColor, Colors.transparent);
      expect(style.systemNavigationBarColor, Colors.transparent);
      expect(style.systemNavigationBarDividerColor, Colors.transparent);
      expect(style.statusBarIconBrightness, Brightness.dark);
      expect(style.systemNavigationBarIconBrightness, Brightness.dark);
      expect(style.statusBarBrightness, Brightness.light);
      expect(style.systemStatusBarContrastEnforced, isFalse);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
    });

    test('dark overlay style uses transparent bars and light icons', () {
      final style = AppSystemUi.overlayStyleFor(Brightness.dark);
      expect(style.statusBarColor, Colors.transparent);
      expect(style.systemNavigationBarColor, Colors.transparent);
      expect(style.systemNavigationBarDividerColor, Colors.transparent);
      expect(style.statusBarIconBrightness, Brightness.light);
      expect(style.systemNavigationBarIconBrightness, Brightness.light);
      expect(style.statusBarBrightness, Brightness.dark);
      expect(style.systemStatusBarContrastEnforced, isFalse);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
    });

    test('every app theme uses the matching AppBar overlay style', () {
      final themes = allThemes();
      expect(themes, hasLength(8));
      for (final entry in themes.entries) {
        final theme = entry.value;
        final style = theme.appBarTheme.systemOverlayStyle;
        expect(
          style,
          AppSystemUi.overlayStyleFor(theme.brightness),
          reason: entry.key,
        );
        expect(style!.statusBarColor, Colors.transparent, reason: entry.key);
        expect(
          style.systemNavigationBarColor,
          Colors.transparent,
          reason: entry.key,
        );
        expect(
          style.statusBarIconBrightness,
          theme.brightness == Brightness.dark
              ? Brightness.light
              : Brightness.dark,
          reason: entry.key,
        );
      }
    });

    testWidgets('enableEdgeToEdge requests SystemUiMode.edgeToEdge', (
      tester,
    ) async {
      final calls = <MethodCall>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        calls.add(call);
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await AppSystemUi.enableEdgeToEdge();

      final modeCall = calls.firstWhere(
        (call) => call.method == 'SystemChrome.setEnabledSystemUIMode',
      );
      expect(modeCall.arguments, 'SystemUiMode.edgeToEdge');
    });

    testWidgets('root AnnotatedRegion follows the active theme brightness', (
      tester,
    ) async {
      for (final theme in [AppTheme.lightTheme(), AppTheme.darkTheme()]) {
        await tester.pumpWidget(
          app(const Scaffold(body: SizedBox.shrink()), theme: theme),
        );
        await tester.pumpAndSettle();
        final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byKey(AppSystemUi.rootRegionKey),
        );
        expect(region.value, AppSystemUi.overlayStyleFor(theme.brightness));
      }
    });

    testWidgets('AppBar exposes the theme-matched overlay style', (
      tester,
    ) async {
      for (final theme in [AppTheme.lightTheme(), AppTheme.darkTheme()]) {
        await tester.pumpWidget(
          app(
            Scaffold(
              appBar: AppBar(title: const Text('Тест')),
              body: const SizedBox.shrink(),
            ),
            theme: theme,
          ),
        );
        await tester.pumpAndSettle();
        final expected = AppSystemUi.overlayStyleFor(theme.brightness);
        final styles = tester
            .widgetList<AnnotatedRegion<SystemUiOverlayStyle>>(
              find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
            )
            .map((region) => region.value)
            .toList();
        expect(styles, contains(expected));
      }
    });
  });

  group('edge-to-edge at 360 dp', () {
    testWidgets('tappable controls stay inside status and navigation insets', (
      tester,
    ) async {
      setEdgeToEdgePhone(tester);
      await tester.pumpWidget(app(QuickInputScreen(books: allBooks)));
      await tester.pump();
      expect(tester.takeException(), isNull);

      final scaffoldRect = tester.getRect(find.byType(QuickInputScreen));
      expect(scaffoldRect.top, 0.0);
      expect(scaffoldRect.bottom, 640.0);

      final appIcon = tester.getRect(find.byKey(const Key('app_bible_icon')));
      expect(appIcon.top, greaterThanOrEqualTo(24.0));

      final backspaceKey = tester.getRect(
        find.byKey(const Key('code_backspace_key')),
      );
      expect(backspaceKey.top, greaterThanOrEqualTo(24.0));
      expect(backspaceKey.bottom, lessThanOrEqualTo(640.0 - 48.0));
    });

    testWidgets(
      'reader scrolls under the navigation bar and keeps the last verse reachable',
      (tester) async {
        setEdgeToEdgePhone(tester);
        const book = Book(
          id: 40,
          code: 'МФ',
          name: 'Матфея',
          chapters: 28,
          abbr: 'Мф',
        );
        final verses = <Verse>[
          for (var v = 1; v <= 40; v++)
            Verse(
              bookId: 40,
              chapter: 6,
              verse: v,
              text:
                  'Синтетический стих номер $v для проверки прокрутки под системной панелью.',
            ),
        ];
        await tester.pumpWidget(
          app(ReaderScreen(book: book, chapter: 6, verses: verses)),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        final scrollFinder = find.byKey(const Key('reader_scroll_view'));
        expect(scrollFinder, findsOneWidget);
        final padding =
            tester
                    .widget<SliverPadding>(
                      find
                          .descendant(
                            of: scrollFinder,
                            matching: find.byType(SliverPadding),
                          )
                          .first,
                    )
                    .padding
                as EdgeInsets;
        // D1: reader gutter snapped to the 4/8 spacing grid (16 dp sides).
        expect(padding.left, 16.0);
        expect(padding.right, 16.0);
        expect(padding.bottom, 8.0 + 48.0);
        expect(tester.getRect(scrollFinder).bottom, 640.0);

        // F22: the chapter pager adds a horizontal Scrollable; target the
        // vertical chapter scroll view.
        final scrollableFinder = find
            .descendant(of: scrollFinder, matching: find.byType(Scrollable))
            .first;
        final scrollable = tester.state<ScrollableState>(scrollableFinder);
        // The lazy chapter list estimates its extent from built rows, so jump
        // to the end until the estimate settles on the real bottom.
        for (var attempt = 0; attempt < 12; attempt++) {
          scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
          await tester.pump();
          final atEnd =
              (scrollable.position.pixels - scrollable.position.maxScrollExtent)
                  .abs() <
              0.5;
          if (atEnd &&
              find.byKey(const Key('verse_tile_40')).evaluate().isNotEmpty) {
            break;
          }
        }

        final lastVerse = tester.getRect(
          find.byKey(const Key('verse_tile_40')),
        );
        expect(lastVerse.bottom, lessThanOrEqualTo(640.0 - 48.0 + 0.5));
      },
    );

    testWidgets('reader fits 360 dp at text scale 2.0 with insets', (
      tester,
    ) async {
      setEdgeToEdgePhone(tester);
      const book = Book(
        id: 40,
        code: 'МФ',
        name: 'Матфея',
        chapters: 28,
        abbr: 'Мф',
      );
      const verses = <Verse>[
        Verse(
          bookId: 40,
          chapter: 6,
          verse: 33,
          text: 'Синтетический стих 33.',
        ),
      ];
      await tester.pumpWidget(
        app(
          ReaderScreen(book: book, chapter: 6, verses: verses),
          textScale: 2.0,
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);

      final appBarTitle = tester.getRect(find.byType(AppBar));
      expect(appBarTitle.top, 0.0);
      final scroll = tester.getRect(
        find.byKey(const Key('reader_scroll_view')),
      );
      expect(scroll.bottom, 640.0);
    });

    testWidgets(
      'last book row in the codes sheet stays above the navigation bar',
      (tester) async {
        setEdgeToEdgePhone(tester);
        await tester.pumpWidget(
          app(
            Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    key: const Key('open_codes_sheet'),
                    onPressed: () =>
                        showBookCodesSheet(context, books: allBooks),
                    child: const Text('Коды'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('open_codes_sheet')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final closeButton = tester.getRect(
          find.byKey(const Key('close_codes_sheet_button')),
        );
        expect(closeButton.top, greaterThanOrEqualTo(24.0));

        final listFinder = find.byKey(const Key('book_codes_list'));
        final scrollable = tester.state<ScrollableState>(
          find
              .descendant(of: listFinder, matching: find.byType(Scrollable))
              .first,
        );
        scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
        await tester.pumpAndSettle();

        final lastRow = tester.getRect(
          find.byKey(const Key('book_code_row_66')),
        );
        expect(lastRow.bottom, lessThanOrEqualTo(640.0 - 48.0 + 0.5));
      },
    );
  });

  group('keyboard insets at 360 dp', () {
    late Database db;
    late BibleRepository repository;

    setUp(() async {
      db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
      repository = BibleRepository(db);
      await repository.loadBooksFromAssets();
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets('keyboard never covers the search input field', (tester) async {
      setEdgeToEdgePhone(tester, keyboard: 280);
      await tester.pumpWidget(
        app(
          SearchScreen(
            repository: repository,
            books: allBooks,
            debounceDuration: Duration.zero,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final title = tester.getRect(find.text('Поиск'));
      expect(title.top, greaterThanOrEqualTo(24.0));

      final field = tester.getRect(find.byKey(const Key('search_input_field')));
      expect(field.top, greaterThanOrEqualTo(24.0));
      expect(field.bottom, lessThanOrEqualTo(640.0 - 280.0));
    });

    testWidgets('keyboard never covers a dialog text input', (tester) async {
      setEdgeToEdgePhone(tester, keyboard: 280);
      await tester.pumpWidget(
        app(
          Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  key: const Key('open_note_dialog'),
                  onPressed: () => showVerseNoteDialog(
                    context,
                    referenceTitle: 'Матфея 6:33',
                  ),
                  child: const Text('Заметка'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_note_dialog')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final input = tester.getRect(find.byKey(const Key('verse_note_input')));
      expect(input.top, greaterThanOrEqualTo(24.0));
      expect(input.bottom, lessThanOrEqualTo(640.0 - 280.0));
    });
  });

  test('Android themes enable transparent edge-to-edge system bars', () {
    const expectedLightIcons = <String, bool>{
      'values': true,
      'values-v31': true,
      'values-night': false,
      'values-night-v31': false,
    };
    for (final entry in expectedLightIcons.entries) {
      final file = File('android/app/src/main/res/${entry.key}/styles.xml');
      expect(file.existsSync(), isTrue, reason: entry.key);
      final xml = file.readAsStringSync();
      for (final styleName in <String>['LaunchTheme', 'NormalTheme']) {
        final start = xml.indexOf('<style name="$styleName"');
        expect(
          start,
          greaterThanOrEqualTo(0),
          reason: '${entry.key}/$styleName',
        );
        final end = xml.indexOf('</style>', start);
        final block = xml.substring(start, end);
        expect(
          block,
          contains('android:windowDrawsSystemBarBackgrounds">true'),
          reason: '${entry.key}/$styleName',
        );
        expect(
          block,
          contains('android:statusBarColor">@android:color/transparent'),
          reason: '${entry.key}/$styleName',
        );
        expect(
          block,
          contains('android:navigationBarColor">@android:color/transparent'),
          reason: '${entry.key}/$styleName',
        );
        expect(
          block,
          contains('android:enforceStatusBarContrast">false'),
          reason: '${entry.key}/$styleName',
        );
        expect(
          block,
          contains('android:enforceNavigationBarContrast">false'),
          reason: '${entry.key}/$styleName',
        );
        expect(
          block,
          contains('android:windowLayoutInDisplayCutoutMode">shortEdges'),
          reason: '${entry.key}/$styleName',
        );
        expect(
          block,
          contains('android:windowLightStatusBar">${entry.value}'),
          reason: '${entry.key}/$styleName',
        );
        expect(
          block,
          contains('android:windowLightNavigationBar">${entry.value}'),
          reason: '${entry.key}/$styleName',
        );
      }
    }
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, isNot(contains('windowOptOutEdgeToEdgeEnforcement')));
  });
}
