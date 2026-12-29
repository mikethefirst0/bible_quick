import 'dart:io';
import 'dart:math' as math;

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/data/epub_importer.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/domain/models/verse_highlight.dart';
import 'package:bib_go/ui/about_screen.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/bookmarks_screen.dart';
import 'package:bib_go/ui/import_epub_screen.dart';
import 'package:bib_go/ui/memorization/memorization_hub_screen.dart';
import 'package:bib_go/ui/qr_transfer_screen.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/search_screen.dart';
import 'package:bib_go/ui/settings_sheet.dart';
import 'package:bib_go/ui/verse_highlights_notifier.dart';
import 'package:bib_go/ui/verse_list_notifier.dart';
import 'package:bib_go/ui/verse_list_screen.dart';
import 'package:bib_go/ui/widgets/key_preview.dart';
import 'package:bib_go/ui/widgets/loading_state.dart';
import 'package:bib_go/ui/widgets/verse_highlight_sheet.dart';
import 'package:bib_go/ui/widgets/verse_note_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// True for dark tonal paper/panel tones (page, card, field, accent container).
bool _isDarkSurface(Color? color) =>
    color != null && color.computeLuminance() < 0.12;

Map<String, ThemeData> _darkThemes() => <String, ThemeData>{
  'dark': AppTheme.darkTheme(),
  'goldDark': AppTheme.goldDarkTheme(),
  'amoled': AppTheme.amoledTheme(),
  'silverDark': AppTheme.silverDarkTheme(),
  'dynamicDark': AppTheme.fromDynamicScheme(
    ColorScheme.fromSeed(
      seedColor: const Color(0xFF3F51B5),
      brightness: Brightness.dark,
    ),
  ),
};

Map<String, ThemeData> _allThemes() => <String, ThemeData>{
  ..._darkThemes(),
  'light': AppTheme.lightTheme(),
  'goldLight': AppTheme.goldLightTheme(),
  'sepia': AppTheme.sepiaTheme(),
  'silverLight': AppTheme.silverLightTheme(),
  'dynamicLight': AppTheme.fromDynamicScheme(
    ColorScheme.fromSeed(seedColor: const Color(0xFF3F51B5)),
  ),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late List<Book> allBooks;
  late Database db;
  late BibleRepository repository;

  const matthew = Book(
    id: 40,
    code: 'МФ',
    name: 'Матфея',
    chapters: 28,
    abbr: 'Мф',
  );
  const verses = <Verse>[
    Verse(bookId: 40, chapter: 6, verse: 32, text: 'Синтетический стих 32.'),
    Verse(bookId: 40, chapter: 6, verse: 33, text: 'Синтетический стих 33.'),
    Verse(bookId: 40, chapter: 6, verse: 34, text: 'Синтетический стих 34.'),
  ];

  setUpAll(() {
    allBooks = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
    await repository.loadBooksFromAssets();
    await db.transaction((txn) async {
      for (final verse in verses) {
        await txn.insert(BibleDatabase.versesTable, verse.toMap());
      }
    });
  });

  tearDown(() async {
    await db.close();
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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

  /// A dark screen must paint its page tone and never surface a pale slab.
  void expectDarkPage(WidgetTester tester, ThemeData theme, String reason) {
    final surfaces = theme.extension<AppSurfaces>()!;
    final materials = tester
        .widgetList<Material>(find.byType(Material))
        .map((material) => material.color)
        .whereType<Color>()
        .toList();
    expect(
      materials.any((color) => color == surfaces.base),
      isTrue,
      reason: '$reason: page tone ${surfaces.base} expected somewhere',
    );
    for (final color in materials) {
      // Translucent state layers (disabled fills, ripples, tonal scrims) let
      // the dark page show through, so only opaque slabs can read as pale.
      if (color.a < 0.35) {
        continue;
      }
      expect(
        color.computeLuminance(),
        lessThan(0.8),
        reason: '$reason: pale material $color',
      );
    }
    for (final card in tester.widgetList<Card>(find.byType(Card))) {
      final cardColor =
          card.color ??
          theme.cardTheme.color ??
          theme.colorScheme.surfaceContainerLow;
      expect(
        _isDarkSurface(cardColor),
        isTrue,
        reason: '$reason: card colour $cardColor',
      );
    }
  }

  group('D8 dark palettes', () {
    test('every dark theme builds from dark tonal surfaces, never beige', () {
      for (final entry in _darkThemes().entries) {
        final name = entry.key;
        final theme = entry.value;
        final scheme = theme.colorScheme;
        final surfaces = theme.extension<AppSurfaces>()!;
        expect(theme.brightness, Brightness.dark, reason: name);
        expect(scheme.surface, surfaces.base, reason: name);
        for (final tone in <String, Color>{
          'base': surfaces.base,
          'raised': surfaces.raised,
          'control': surfaces.control,
        }.entries) {
          expect(
            tone.value.computeLuminance(),
            lessThan(0.05),
            reason: '$name ${tone.key} must stay deep',
          );
        }
        expect(
          surfaces.base.computeLuminance(),
          lessThan(surfaces.raised.computeLuminance()),
          reason: '$name raised lifts off the page',
        );
        expect(
          surfaces.raised.computeLuminance(),
          lessThan(surfaces.control.computeLuminance()),
          reason: '$name control sits above cards',
        );
        expect(theme.scaffoldBackgroundColor, surfaces.base, reason: name);
        expect(theme.appBarTheme.backgroundColor, surfaces.base, reason: name);
        expect(theme.cardTheme.color, surfaces.raised, reason: name);
        expect(
          theme.inputDecorationTheme.fillColor,
          surfaces.control,
          reason: name,
        );
        expect(
          theme.bottomSheetTheme.backgroundColor,
          surfaces.raised,
          reason: name,
        );
        expect(theme.dialogTheme.backgroundColor, surfaces.control, reason: name);
        expect(theme.popupMenuTheme.color, surfaces.raised, reason: name);
        expect(
          theme.dialogTheme.surfaceTintColor,
          AppPalette.transparent,
          reason: name,
        );
        for (final bg in <Color>[
          surfaces.base,
          surfaces.raised,
          surfaces.control,
        ]) {
          for (final fg in <Color>[
            scheme.onSurface,
            scheme.onSurfaceVariant,
            scheme.primary,
          ]) {
            expect(
              _contrast(fg, bg),
              greaterThanOrEqualTo(4.5),
              reason: '$name text/accent contrast',
            );
          }
        }
      }
    });

    test('dark overlays use tonal surfaces instead of the pale inverse', () {
      for (final entry in _darkThemes().entries) {
        final name = entry.key;
        final theme = entry.value;
        final scheme = theme.colorScheme;
        final surfaces = theme.extension<AppSurfaces>()!;

        // M3's default inverse surface is pale even in dark themes; D8 keeps
        // it out of snackbars and tooltips.
        expect(
          scheme.inverseSurface.computeLuminance(),
          greaterThan(0.5),
          reason: '$name keeps the M3 inverse only as a fallback',
        );
        expect(
          theme.snackBarTheme.backgroundColor,
          surfaces.control,
          reason: name,
        );
        expect(
          theme.snackBarTheme.contentTextStyle?.color,
          scheme.onSurface,
          reason: name,
        );
        expect(theme.snackBarTheme.actionTextColor, scheme.primary, reason: name);
        expect(
          _contrast(
            theme.snackBarTheme.contentTextStyle!.color!,
            theme.snackBarTheme.backgroundColor!,
          ),
          greaterThanOrEqualTo(4.5),
          reason: name,
        );
        expect(
          _contrast(
            theme.snackBarTheme.actionTextColor!,
            theme.snackBarTheme.backgroundColor!,
          ),
          greaterThanOrEqualTo(4.5),
          reason: name,
        );

        final decoration =
            theme.tooltipTheme.decoration! as BoxDecoration;
        expect(decoration.color, surfaces.control, reason: name);
        expect(
          (decoration.border! as Border).top.color,
          scheme.outlineVariant,
          reason: name,
        );
        expect(
          theme.tooltipTheme.textStyle?.color,
          scheme.onSurface,
          reason: name,
        );
        expect(
          _contrast(
            theme.tooltipTheme.textStyle!.color!,
            decoration.color!,
          ),
          greaterThanOrEqualTo(4.5),
          reason: name,
        );
      }
    });

    test('light themes keep their ink pill overlays', () {
      for (final name in <String>['light', 'goldLight', 'sepia', 'silverLight']) {
        final theme = _allThemes()[name]!;
        expect(theme.brightness, Brightness.light, reason: name);
        expect(theme.snackBarTheme.backgroundColor, isNull, reason: name);
        expect(theme.snackBarTheme.actionTextColor, isNull, reason: name);
        expect(theme.snackBarTheme.contentTextStyle, isNull, reason: name);
        expect(theme.tooltipTheme.decoration, isNull, reason: name);
      }
    });

    test('skeleton shimmer always has a visible glint tone', () {
      for (final entry in _allThemes().entries) {
        final scheme = entry.value.colorScheme;
        final (base, glint) = skeletonShimmerTones(scheme);
        expect(base, scheme.surfaceContainerHighest, reason: entry.key);
        expect(glint, isNot(base), reason: '${entry.key}: glint must differ');
        expect(
          (glint.computeLuminance() - base.computeLuminance()).abs(),
          greaterThan(0.005),
          reason: '${entry.key}: glint must be perceptible',
        );
      }
      // Gold and sepia reuse the raised tone for Low and Highest; the fallback
      // to the control tone fixes the invisible sweep.
      expect(
        skeletonShimmerTones(AppTheme.goldDarkTheme().colorScheme).$2,
        AppPalette.umberControl,
      );
      expect(
        skeletonShimmerTones(AppTheme.goldLightTheme().colorScheme).$2,
        AppPalette.paperControl,
      );
    });

    test('highlight tints and reader dark swap with brightness', () {
      for (final color in HighlightColor.values) {
        final dark = resolveHighlightDisplayColor(color, Brightness.dark);
        final light = resolveHighlightDisplayColor(color, Brightness.light);
        expect(dark, isNot(light), reason: color.name);
      }
      expect(
        resolveHighlightDisplayColor(HighlightColor.yellow, Brightness.dark),
        AppPalette.highlightYellowDark,
      );
      expect(
        resolveHighlightDisplayColor(HighlightColor.yellow, Brightness.light),
        AppPalette.highlightYellowLight,
      );
    });
  });

  group('D8 dark screens', () {
    testWidgets('QuickInputScreen drops the paper pattern in dark themes', (
      tester,
    ) async {
      setPhoneViewport(tester);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: QuickInputScreen(
            books: allBooks,
            backgroundAssetPath: 'assets/branding/bg_pattern.png',
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);

      for (final entry in _darkThemes().entries) {
        final theme = entry.value;
        final surfaces = theme.extension<AppSurfaces>()!;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: QuickInputScreen(
              books: allBooks,
              backgroundAssetPath: 'assets/branding/bg_pattern.png',
            ),
          ),
        );
        await tester.pump();
        // MaterialApp cross-fades ThemeData; let the dark theme settle.
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump();
        expect(
          find.byType(Image),
          findsNothing,
          reason: '${entry.key}: no pale paper pattern in dark',
        );
        expectDarkPage(tester, theme, '${entry.key} QuickInputScreen');
        final inputCard = tester.widgetList<Card>(find.byType(Card)).first;
        expect(inputCard.color, surfaces.raised, reason: entry.key);
        expect(
          inputCard.elevation,
          AppElevation.raised,
          reason: '${entry.key}: hero card sits one level above the page',
        );
        expect(
          inputCard.surfaceTintColor,
          AppPalette.transparent,
          reason: entry.key,
        );
        expect(_isDarkSurface(inputCard.color), isTrue, reason: entry.key);
        expect(
          Theme.of(
            tester.element(find.byType(QuickInputScreen)),
          ).scaffoldBackgroundColor,
          surfaces.base,
          reason: entry.key,
        );
        expect(tester.takeException(), isNull, reason: entry.key);
      }
    });

    testWidgets('QuickInputScreen desktop workspace stays dark', (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final theme = AppTheme.goldDarkTheme();

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: QuickInputScreen(
            books: allBooks,
            backgroundAssetPath: 'assets/branding/bg_pattern.png',
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(Image), findsNothing);
      expectDarkPage(tester, theme, 'goldDark desktop');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Reader renders umber pages, text and ink accent in the dark', (
      tester,
    ) async {
      setPhoneViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldDarkTheme(),
          home: const ReaderScreen(book: matthew, chapter: 6, verses: verses),
        ),
      );
      await tester.pump();

      final tileContext = tester.element(find.byKey(const Key('verse_tile_33')));
      final theme = Theme.of(tileContext);
      expect(theme.scaffoldBackgroundColor, AppPalette.umberBase);
      expect(theme.colorScheme.surface, AppPalette.umberBase);
      expect(theme.colorScheme.onSurface, AppPalette.umberText);
      expect(theme.colorScheme.primary, AppPalette.inkDark);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('verse_number_33')))
            .style!
            .color,
        AppPalette.inkDark,
      );
      expectDarkPage(tester, theme, 'goldDark Reader');
      expect(tester.takeException(), isNull);
    });

    testWidgets('SnackBar, dialog and Tooltip use dark tonal surfaces', (
      tester,
    ) async {
      setPhoneViewport(tester);
      for (final name in <String>['goldDark', 'amoled']) {
        final theme = _darkThemes()[name]!;
        final surfaces = theme.extension<AppSurfaces>()!;
        final scheme = theme.colorScheme;

        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      FilledButton(
                        key: const Key('show_snack'),
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text('Сохранено'),
                              action: SnackBarAction(
                                label: 'Отмена',
                                onPressed: () {},
                              ),
                            ),
                          );
                        },
                        child: const Text('Snack'),
                      ),
                      FilledButton(
                        key: const Key('show_note'),
                        onPressed: () => showVerseNoteDialog(
                          context,
                          referenceTitle: 'Мф 6:33',
                        ),
                        child: const Text('Note'),
                      ),
                      Tooltip(
                        message: 'Подсказка',
                        triggerMode: TooltipTriggerMode.tap,
                        child: const ColoredBox(
                          key: Key('tooltip_target'),
                          color: Color(0xFF888888),
                          child: SizedBox(width: 48, height: 48),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('show_snack')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        final snackMaterial = tester.widget<Material>(
          find
              .descendant(
                of: find.byType(SnackBar),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(snackMaterial.color, surfaces.control, reason: name);
        final snackStyles = tester
            .widgetList<DefaultTextStyle>(
              find.descendant(
                of: find.byType(SnackBar),
                matching: find.byType(DefaultTextStyle),
              ),
            )
            .map((style) => style.style.color)
            .toList();
        expect(snackStyles, contains(scheme.onSurface), reason: name);
        ScaffoldMessenger.of(
          tester.element(find.byType(Scaffold)),
        ).removeCurrentSnackBar();
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('show_note')));
        await tester.pumpAndSettle();
        final dialogMaterial = tester.widget<Material>(
          find
              .descendant(
                of: find.byType(Dialog),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(dialogMaterial.color, surfaces.control, reason: name);
        await tester.tap(find.byKey(const Key('verse_note_cancel_button')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('tooltip_target')));
        await tester.pumpAndSettle();
        final tooltipBox = find.byWidgetPredicate(
          (widget) =>
              widget is DecoratedBox &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).color == surfaces.control,
        );
        expect(tooltipBox, findsWidgets, reason: name);
        final tooltipText = tester.widget<Text>(find.text('Подсказка'));
        expect(tooltipText.style?.color, scheme.onSurface, reason: name);
        // Dismiss the tooltip and let any auto-hide timer expire.
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('key preview bubble follows the dark and light palettes', (
      tester,
    ) async {
      setPhoneViewport(tester);

      Future<void> expectBubble(ThemeData theme) async {
        final scheme = theme.colorScheme;
        final isDark = theme.brightness == Brightness.dark;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Center(
                child: KeyPreview(
                  label: 'А',
                  child: const ColoredBox(
                    key: Key('key_target'),
                    color: Color(0xFF888888),
                    child: SizedBox(width: 64, height: 48),
                  ),
                ),
              ),
            ),
          ),
        );
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('key_target'))),
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();
        final bubble = tester.widget<Material>(
          find.byKey(const Key('key_preview_bubble')),
        );
        expect(
          bubble.color,
          isDark ? scheme.surfaceContainerHigh : scheme.inverseSurface,
        );
        expect(_isDarkSurface(bubble.color), isTrue);
        final label = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('key_preview_bubble')),
            matching: find.text('А'),
          ),
        );
        expect(
          label.style?.color,
          isDark ? scheme.onSurface : scheme.onInverseSurface,
        );
        if (isDark) {
          final shape = bubble.shape! as RoundedRectangleBorder;
          expect((shape.side.color), scheme.outlineVariant);
          expect(shape.borderRadius, AppRadii.largeAll);
        } else {
          expect(bubble.shape, isNull);
          expect(bubble.borderRadius, AppRadii.largeAll);
        }
        await gesture.up();
        await tester.pump();
        expect(find.byKey(const Key('key_preview_bubble')), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      }

      await expectBubble(AppTheme.goldDarkTheme());
      await expectBubble(AppTheme.amoledTheme());
      await expectBubble(AppTheme.goldLightTheme());
    });

    testWidgets('About, QR transfer and verse list screens use dark pages', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final theme = AppTheme.goldDarkTheme();

      await tester.pumpWidget(
        MaterialApp(theme: theme, home: const AboutScreen()),
      );
      await tester.pump();
      expectDarkPage(tester, theme, 'AboutScreen');
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(theme: theme, home: const QrTransferScreen()),
      );
      await tester.pump();
      expectDarkPage(tester, theme, 'QrTransferScreen');
      expect(tester.takeException(), isNull);

      final listNotifier = VerseListNotifier(repository);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: VerseListScreen(
            notifier: listNotifier,
            resolve: (_) => null,
            readerBuilder: (context, target, key) => SizedBox(key: key),
          ),
        ),
      );
      await flushFfiAndSettle(tester);
      expectDarkPage(tester, theme, 'VerseListScreen');
      expect(find.byKey(const Key('verse_list_empty')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      listNotifier.dispose();
    });

    testWidgets('bookmarks, search, trainer and import stay on dark surfaces', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final theme = AppTheme.goldDarkTheme();
      final scheme = theme.colorScheme;

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: BookmarksScreen(repository: repository, books: allBooks),
        ),
      );
      await flushFfiAndSettle(tester);
      expectDarkPage(tester, theme, 'BookmarksScreen');
      expect(
        theme.extension<AppSurfaces>()!.control,
        scheme.surfaceContainerHigh,
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: SearchScreen(
            repository: repository,
            books: allBooks,
            debounceDuration: Duration.zero,
          ),
        ),
      );
      await flushFfiAndSettle(tester);
      expectDarkPage(tester, theme, 'SearchScreen');
      expect(theme.inputDecorationTheme.fillColor, AppPalette.umberControl);
      expect(find.byKey(const Key('search_input_field')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: MemorizationHubScreen(
            repository: repository,
            books: allBooks,
          ),
        ),
      );
      await flushFfiAndSettle(tester);
      expectDarkPage(tester, theme, 'MemorizationHubScreen');
      expect(find.byKey(const Key('memory_summary_card')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: ImportEpubScreen(
            importer: EpubImporter(db),
            onImportCompleted: (_) {},
          ),
        ),
      );
      await flushFfiAndSettle(tester);
      expectDarkPage(tester, theme, 'ImportEpubScreen');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('settings and highlight sheets open on the dark raised tone', (
      tester,
    ) async {
      setPhoneViewport(tester);
      final theme = AppTheme.goldDarkTheme();
      final notifier = AppSettingsNotifier(repository);
      addTearDown(notifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('open_settings'),
                  onPressed: () => showReaderSettingsSheet(context, notifier),
                  child: const Text('Настройки'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_settings')));
      await tester.pumpAndSettle();
      expectDarkSheet(tester, theme, 'settings sheet');
      expect(find.text('Настройки чтения и ввода'), findsOneWidget);
      Navigator.of(
        tester.element(find.text('Настройки чтения и ввода')),
      ).pop();
      await tester.pumpAndSettle();

      final highlights = VerseHighlightsNotifier(repository);
      addTearDown(highlights.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('open_highlights'),
                  onPressed: () => showVerseHighlightSheet(
                    context,
                    referenceTitle: 'Мф 6:33',
                    verse: verses[1],
                    highlightsNotifier: highlights,
                  ),
                  child: const Text('Выделение'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_highlights')));
      await tester.pumpAndSettle();
      expectDarkSheet(tester, theme, 'highlight sheet');
      expect(find.byKey(const Key('highlight_apply_button')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}

/// A modal sheet must paint its Material with the dark raised surface.
void expectDarkSheet(WidgetTester tester, ThemeData theme, String reason) {
  final surfaces = theme.extension<AppSurfaces>()!;
  final sheetMaterials = tester
      .widgetList<Material>(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Material),
        ),
      )
      .map((material) => material.color)
      .toList();
  expect(
    sheetMaterials,
    contains(surfaces.raised),
    reason: '$reason: raised tone ${surfaces.raised} expected',
  );
  for (final color in sheetMaterials.whereType<Color>()) {
    // Disabled fills and state layers are translucent over the raised tone.
    if (color.a < 0.35) {
      continue;
    }
    expect(
      color.computeLuminance(),
      lessThan(0.8),
      reason: '$reason: pale sheet material $color',
    );
  }
}
