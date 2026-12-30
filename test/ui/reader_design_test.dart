import 'dart:math' as math;

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/settings_sheet.dart';
import 'package:bib_go/ui/typography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

bool _hasTabularFigures(TextStyle? style) =>
    style?.fontFeatures?.any((feature) => feature.feature == 'tnum') ?? false;

Iterable<TextStyle?> _spanStyles(InlineSpan span) sync* {
  final style = span.style;
  if (style != null) {
    yield style;
  }
  if (span is TextSpan) {
    for (final child in span.children ?? const <InlineSpan>[]) {
      yield* _spanStyles(child);
    }
  }
}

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
  const verses = <Verse>[
    Verse(bookId: 40, chapter: 6, verse: 32, text: 'Синтетический стих 32.'),
    Verse(bookId: 40, chapter: 6, verse: 33, text: 'Синтетический стих 33.'),
    Verse(bookId: 40, chapter: 6, verse: 34, text: 'Синтетический стих 34.'),
  ];

  void setViewport(WidgetTester tester, double width, double height) {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Iterable<TextStyle?> verseStyleOf(WidgetTester tester, int verse) {
    final richTexts = tester.widgetList<RichText>(
      find.descendant(
        of: find.byKey(Key('verse_tile_$verse')),
        matching: find.byType(RichText),
      ),
    );
    return richTexts.expand((rich) => _spanStyles(rich.text));
  }

  group('reading measure and typography', () {
    test('default reading settings are 18sp / 1.5 on the serif face', () {
      const settings = AppSettings();
      expect(settings.fontSize, 18);
      expect(settings.lineHeight, 1.5);
      expect(settings.readerTheme, ReaderThemeMode.auto);
      expect(settings.fontFamily, ReaderFontFamily.serif);

      final style = AppTypography.verse(
        family: settings.fontFamily,
        fontSize: settings.fontSize,
        lineHeight: settings.lineHeight,
      );
      expect(style.fontSize, 18);
      expect(style.height, 1.5);
      expect(style.fontFamily, AppTypography.serifFamily);
      expect(style.fontWeight, FontWeight.w400);
    });

    test('reading width keeps 60-70 characters and respects preferences', () {
      expect(AppTypography.readingMeasureEm, 34);
      expect(
        AppTypography.readingWidth(fontSize: 18, preferredWidth: 780),
        612,
      );
      expect(
        AppTypography.readingWidth(fontSize: 20, preferredWidth: 780),
        680,
      );
      expect(
        AppTypography.readingWidth(fontSize: 18, preferredWidth: 500),
        500,
      );
      expect(
        AppTypography.readingWidth(
          fontSize: 20,
          preferredWidth: 780,
          textScaler: const TextScaler.linear(1.5),
        ),
        780,
      );
      expect(
        AppTypography.readingWidth(
          fontSize: 18,
          preferredWidth: 1200,
          textScaler: const TextScaler.linear(1.5),
        ),
        918,
      );
    });

    testWidgets('ReaderScreen applies 18sp / 1.5 and caps the column width', (
      tester,
    ) async {
      setViewport(tester, 1400, 1000);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: const ReaderScreen(book: matthew, chapter: 6, verses: verses),
        ),
      );
      await tester.pump();

      final styles = verseStyleOf(tester, 33);
      expect(
        styles.any(
          (style) =>
              style?.fontSize == 18 &&
              style?.height == 1.5 &&
              style?.fontFamily == AppTypography.serifFamily,
        ),
        isTrue,
      );

      final tile = find.byKey(const Key('verse_tile_33'));
      expect(tester.getSize(tile).width, closeTo(612, 1.0));
      expect(tester.getCenter(tile).dx, closeTo(700.0, 2.0));
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: const ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: verses,
            settings: AppSettings(fontSize: 20, lineHeight: 1.5),
          ),
        ),
      );
      await tester.pump();
      expect(tester.getSize(tile).width, closeTo(680, 1.0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('verse numbers are accent superscripts with tabular digits', (
      tester,
    ) async {
      setViewport(tester, 412, 915);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: const ReaderScreen(book: matthew, chapter: 6, verses: verses),
        ),
      );
      await tester.pump();

      final scheme = AppTheme.goldLightTheme().colorScheme;
      final number = tester.widget<Text>(
        find.byKey(const Key('verse_number_33')),
      );
      final style = number.style!;
      expect(style.color, scheme.primary);
      expect(style.fontSize, closeTo(18 * 0.65, 0.001));
      expect(style.fontWeight, FontWeight.w700);
      expect(style.height, 1.0);
      expect(_hasTabularFigures(style), isTrue);

      final transform = tester.widget<Transform>(
        find
            .ancestor(
              of: find.byKey(const Key('verse_number_33')),
              matching: find.byType(Transform),
            )
            .first,
      );
      expect(transform.transform.storage[13], -3);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'chapter title uses the display style, book label stays quiet',
      (tester) async {
        setViewport(tester, 412, 915);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.goldLightTheme(),
            home: const ReaderScreen(book: matthew, chapter: 6, verses: verses),
          ),
        );
        await tester.pump();

        final header = find.byKey(const Key('reader_large_header'));
        final chapterText = tester.widget<Text>(
          find.descendant(of: header, matching: find.text('Глава 6')),
        );
        final chapterStyle = chapterText.style!;
        final scheme = AppTheme.goldLightTheme().colorScheme;
        expect(chapterStyle.fontSize, 36);
        expect(chapterStyle.fontWeight, FontWeight.w700);
        expect(chapterStyle.fontFamily, AppTypography.serifFamily);
        expect(chapterStyle.letterSpacing, -0.5);
        expect(chapterStyle.height, 1.12);
        expect(chapterStyle.color, scheme.onSurface);
        expect(_hasTabularFigures(chapterStyle), isTrue);

        final bookText = tester.widget<Text>(
          find.descendant(of: header, matching: find.text('Матфея')),
        );
        final bookStyle = bookText.style!;
        expect(bookStyle.fontSize, 14);
        expect(bookStyle.fontWeight, FontWeight.w600);
        expect(bookStyle.color, scheme.onSurfaceVariant);
      },
    );
  });

  group('reader themes', () {
    test('resolveReaderTheme maps modes and auto follows the app', () {
      final base = AppTheme.goldLightTheme();
      expect(
        identical(
          AppTheme.resolveReaderTheme(ReaderThemeMode.auto, base),
          base,
        ),
        isTrue,
      );

      final paper = AppTheme.resolveReaderTheme(ReaderThemeMode.paper, base);
      expect(paper.colorScheme.surface, AppPalette.paperBase);
      expect(paper.colorScheme.onSurface, AppPalette.paperText);
      expect(paper.colorScheme.primary, AppPalette.ink);

      final sepia = AppTheme.resolveReaderTheme(ReaderThemeMode.sepia, base);
      expect(sepia.colorScheme.surface, AppPalette.sepiaBase);
      expect(sepia.colorScheme.onSurface, AppPalette.sepiaText);
      expect(sepia.colorScheme.onSurfaceVariant, AppPalette.sepiaTextSecondary);
      expect(sepia.colorScheme.primary, AppPalette.sepiaAccent);
      expect(sepia.colorScheme.onPrimary, AppPalette.sepiaOnAccent);
      expect(sepia.extension<AppSurfaces>()!.base, AppPalette.sepiaBase);
      expect(sepia.extension<AppSurfaces>()!.raised, AppPalette.sepiaRaised);
      expect(sepia.extension<AppSurfaces>()!.control, AppPalette.sepiaControl);

      final dark = AppTheme.resolveReaderTheme(ReaderThemeMode.dark, base);
      expect(dark.colorScheme.surface, AppPalette.umberBase);
      expect(dark.colorScheme.onSurface, AppPalette.umberText);
      expect(dark.colorScheme.primary, AppPalette.inkDark);

      final linen = AppTheme.resolveReaderTheme(ReaderThemeMode.linen, base);
      expect(linen.colorScheme.surface, ReaderThemeTokens.linen.base);
      expect(linen.colorScheme.onSurface, ReaderThemeTokens.linen.text);
      expect(linen.colorScheme.primary, ReaderThemeTokens.linen.accent);

      final stone = AppTheme.resolveReaderTheme(ReaderThemeMode.stone, base);
      expect(stone.colorScheme.surface, ReaderThemeTokens.stone.base);
      expect(stone.colorScheme.onSurface, ReaderThemeTokens.stone.text);
      expect(stone.colorScheme.primary, ReaderThemeTokens.stone.accent);

      final nightInk = AppTheme.resolveReaderTheme(
        ReaderThemeMode.nightInk,
        base,
      );
      expect(nightInk.colorScheme.surface, ReaderThemeTokens.nightInk.base);
      expect(nightInk.colorScheme.onSurface, ReaderThemeTokens.nightInk.text);
      expect(nightInk.colorScheme.primary, ReaderThemeTokens.nightInk.accent);

      final forest = AppTheme.resolveReaderTheme(ReaderThemeMode.forest, base);
      expect(forest.colorScheme.surface, ReaderThemeTokens.forest.base);
      expect(forest.colorScheme.onSurface, ReaderThemeTokens.forest.text);
      expect(forest.colorScheme.primary, ReaderThemeTokens.forest.accent);
    });

    test('calm reading themes keep AA contrast on all reading surfaces', () {
      final themes = <String, ThemeData>{
        'paper': AppTheme.goldLightTheme(),
        'sepia': AppTheme.sepiaTheme(),
        'dark': AppTheme.goldDarkTheme(),
        'linen': AppTheme.linenTheme(),
        'stone': AppTheme.stoneTheme(),
        'nightInk': AppTheme.nightInkTheme(),
        'forest': AppTheme.forestTheme(),
      };
      for (final entry in themes.entries) {
        final scheme = entry.value.colorScheme;
        final surfaces = entry.value.extension<AppSurfaces>()!;
        final backgrounds = <String, Color>{
          'base': surfaces.base,
          'raised': surfaces.raised,
          'control': surfaces.control,
        };
        for (final bg in backgrounds.entries) {
          expect(
            _contrast(scheme.onSurface, bg.value),
            greaterThanOrEqualTo(4.5),
            reason: '${entry.key} onSurface on ${bg.key}',
          );
          expect(
            _contrast(scheme.onSurfaceVariant, bg.value),
            greaterThanOrEqualTo(4.5),
            reason: '${entry.key} onSurfaceVariant on ${bg.key}',
          );
          expect(
            _contrast(scheme.primary, bg.value),
            greaterThanOrEqualTo(4.5),
            reason: '${entry.key} primary on ${bg.key}',
          );
        }
        expect(
          _contrast(scheme.onPrimary, scheme.primary),
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key} onPrimary',
        );
      }
    });

    testWidgets('ReaderScreen renders the selected reading theme locally', (
      tester,
    ) async {
      setViewport(tester, 412, 915);

      Future<void> pumpWith(ReaderThemeMode mode) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.silverDarkTheme(),
            home: ReaderScreen(
              book: matthew,
              chapter: 6,
              verses: verses,
              settings: AppSettings(readerTheme: mode),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      }

      Color surfaceOf() =>
          Theme.of(tester.element(find.byKey(const Key('verse_tile_33'))))
              .colorScheme
              .surface;

      await pumpWith(ReaderThemeMode.paper);
      expect(surfaceOf(), AppPalette.paperBase);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('verse_number_33')))
            .style!
            .color,
        AppTheme.goldLightTheme().colorScheme.primary,
      );

      await pumpWith(ReaderThemeMode.sepia);
      expect(surfaceOf(), AppPalette.sepiaBase);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('verse_number_33')))
            .style!
            .color,
        AppPalette.sepiaAccent,
      );

      await pumpWith(ReaderThemeMode.dark);
      expect(surfaceOf(), AppPalette.umberBase);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('verse_number_33')))
            .style!
            .color,
        AppPalette.inkDark,
      );

      const calmModes = <ReaderThemeMode, ThemeData Function()>{
        ReaderThemeMode.linen: AppTheme.linenTheme,
        ReaderThemeMode.stone: AppTheme.stoneTheme,
        ReaderThemeMode.nightInk: AppTheme.nightInkTheme,
        ReaderThemeMode.forest: AppTheme.forestTheme,
      };
      for (final entry in calmModes.entries) {
        await pumpWith(entry.key);
        final expected = entry.value();
        expect(surfaceOf(), expected.colorScheme.surface);
        expect(
          tester
              .widget<Text>(find.byKey(const Key('verse_number_33')))
              .style!
              .color,
          expected.colorScheme.primary,
        );
      }

      await pumpWith(ReaderThemeMode.auto);
      expect(surfaceOf(), AppTheme.silverDarkTheme().colorScheme.surface);
    });

    testWidgets('sepia reader fits 360 dp at text scale 2.0', (tester) async {
      setViewport(tester, 360, 640);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
          home: const ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: verses,
            settings: AppSettings(readerTheme: ReaderThemeMode.sepia),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('verse_number_33')), findsOneWidget);
    });
  });

  group('reader theme persistence and settings', () {
    test('reader_theme round-trips through the settings map', () {
      for (final mode in ReaderThemeMode.values) {
        final settings = AppSettings(readerTheme: mode);
        final map = settings.toKeyValueMap();
        expect(map['reader_theme'], mode.name);
        expect(AppSettings.fromKeyValueMap(map).readerTheme, mode);
        expect(AppSettings.fromKeyValueMap(map), settings);
      }
      const defaults = AppSettings();
      expect(defaults.readerTheme, ReaderThemeMode.auto);
      expect(
        defaults.withDefaultReadingAppearance().readerTheme,
        ReaderThemeMode.auto,
      );
      expect(
        const AppSettings(readerTheme: ReaderThemeMode.dark)
            .withDefaultReadingAppearance()
            .readerTheme,
        ReaderThemeMode.auto,
      );
      final unknown = <String, String>{
        ...const AppSettings(readerTheme: ReaderThemeMode.sepia)
            .toKeyValueMap(),
        'reader_theme': 'unknown',
      };
      expect(
        AppSettings.fromKeyValueMap(unknown).readerTheme,
        ReaderThemeMode.auto,
      );
    });

    testWidgets('settings sheet exposes and persists the reading theme', (
      tester,
    ) async {
      setViewport(tester, 412, 915);
      final db = (await tester.runAsync(
        () => BibleDatabase.openInMemory(factory: databaseFactoryFfi),
      ))!;
      final repository = BibleRepository(db);
      final notifier = AppSettingsNotifier(repository);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('open_sheet'),
                  onPressed: () => showReaderSettingsSheet(context, notifier),
                  child: const Text('Настройки'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_sheet')));
      await tester.pumpAndSettle();

      expect(find.text('Тема чтения'), findsOneWidget);
      for (final mode in ReaderThemeMode.values) {
        expect(
          find.byKey(Key('settings_reader_theme_${mode.name}')),
          findsOneWidget,
        );
      }

      final sepiaChip = find.byKey(const Key('settings_reader_theme_sepia'));
      await tester.ensureVisible(sepiaChip);
      await tester.pumpAndSettle();
      await tester.tap(sepiaChip);
      await tester.pumpAndSettle();

      for (var i = 0; i < 120; i++) {
        final stored = await tester.runAsync(() => repository.loadSettings());
        if (stored == notifier.value) {
          break;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      }

      expect(notifier.value.readerTheme, ReaderThemeMode.sepia);
      final loaded = await tester.runAsync(() => repository.loadSettings());
      expect(loaded?.readerTheme, ReaderThemeMode.sepia);

      Navigator.of(tester.element(sepiaChip)).pop();
      await tester.pumpAndSettle();
      notifier.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => db.close());
    });
  });
}
