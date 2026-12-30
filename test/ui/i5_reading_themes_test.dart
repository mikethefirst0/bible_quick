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

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<
  ({Database db, BibleRepository repository, AppSettingsNotifier notifier})
>
_openSettingsSheet(
  WidgetTester tester, {
  Size size = const Size(412, 915),
  double textScale = 1.0,
}) async {
  _setViewport(tester, size);
  final db = (await tester.runAsync(
    () => BibleDatabase.openInMemory(factory: databaseFactoryFfi),
  ))!;
  final repository = BibleRepository(db);
  final notifier = AppSettingsNotifier(repository);
  await tester.runAsync(() => notifier.load());
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.goldLightTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: FilledButton(
              key: const Key('open_i5_settings'),
              onPressed: () => showReaderSettingsSheet(context, notifier),
              child: const Text('Настройки'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open_i5_settings')));
  await tester.pumpAndSettle();
  return (db: db, repository: repository, notifier: notifier);
}

Future<void> _closeSettings(
  WidgetTester tester,
  Database db,
  AppSettingsNotifier notifier,
) async {
  notifier.dispose();
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.runAsync(() => db.close());
}

Future<void> _waitForStored(
  WidgetTester tester,
  AppSettingsNotifier notifier,
  BibleRepository repository,
) async {
  for (var i = 0; i < 120; i++) {
    final stored = await tester.runAsync(() => repository.loadSettings());
    if (stored == notifier.value) {
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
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
    Verse(bookId: 40, chapter: 6, verse: 33, text: 'Синтетический стих 33.'),
    Verse(bookId: 40, chapter: 6, verse: 34, text: 'Синтетический стих 34.'),
  ];

  test('calm reading themes are built from tokens and meet AA contrast', () {
    final themes = <String, (ReaderThemeTokens, ThemeData)>{
      'linen': (ReaderThemeTokens.linen, AppTheme.linenTheme()),
      'stone': (ReaderThemeTokens.stone, AppTheme.stoneTheme()),
      'nightInk': (ReaderThemeTokens.nightInk, AppTheme.nightInkTheme()),
      'forest': (ReaderThemeTokens.forest, AppTheme.forestTheme()),
    };

    for (final entry in themes.entries) {
      final tokens = entry.value.$1;
      final theme = entry.value.$2;
      final scheme = theme.colorScheme;
      final surfaces = theme.extension<AppSurfaces>()!;

      expect(scheme.brightness, tokens.brightness, reason: entry.key);
      expect(scheme.surface, tokens.base, reason: entry.key);
      expect(scheme.onSurface, tokens.text, reason: entry.key);
      expect(scheme.onSurfaceVariant, tokens.textSecondary, reason: entry.key);
      expect(scheme.primary, tokens.accent, reason: entry.key);
      expect(scheme.onPrimary, tokens.onAccent, reason: entry.key);
      expect(
        scheme.primaryContainer,
        tokens.accentContainer,
        reason: entry.key,
      );
      expect(
        scheme.onPrimaryContainer,
        tokens.onAccentContainer,
        reason: entry.key,
      );
      expect(
        scheme.secondaryContainer,
        tokens.highlightContainer,
        reason: entry.key,
      );
      expect(
        scheme.onSecondaryContainer,
        tokens.onHighlightContainer,
        reason: entry.key,
      );
      expect(scheme.surfaceContainer, tokens.panel, reason: entry.key);
      expect(scheme.outline, tokens.outline, reason: entry.key);
      expect(scheme.outlineVariant, tokens.outlineVariant, reason: entry.key);

      expect(surfaces.base, tokens.base, reason: entry.key);
      expect(surfaces.raised, tokens.raised, reason: entry.key);
      expect(surfaces.control, tokens.control, reason: entry.key);

      for (final bg in <String, Color>{
        'base': tokens.base,
        'raised': tokens.raised,
        'control': tokens.control,
      }.entries) {
        expect(
          _contrast(tokens.text, bg.value),
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key} text on ${bg.key}',
        );
        expect(
          _contrast(tokens.textSecondary, bg.value),
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key} secondary text on ${bg.key}',
        );
        expect(
          _contrast(tokens.accent, bg.value),
          greaterThanOrEqualTo(4.5),
          reason: '${entry.key} accent on ${bg.key}',
        );
      }
      expect(
        _contrast(tokens.onAccent, tokens.accent),
        greaterThanOrEqualTo(4.5),
        reason: '${entry.key} on accent',
      );
      expect(
        _contrast(tokens.onAccentContainer, tokens.accentContainer),
        greaterThanOrEqualTo(4.5),
        reason: '${entry.key} on accent container',
      );
      expect(
        _contrast(tokens.onHighlightContainer, tokens.highlightContainer),
        greaterThanOrEqualTo(4.5),
        reason: '${entry.key} on highlight container',
      );
    }
  });

  test('resolveReaderTheme maps every calm theme to its tokens', () {
    final base = AppTheme.goldLightTheme();
    final expected = <ReaderThemeMode, ThemeData Function()>{
      ReaderThemeMode.linen: AppTheme.linenTheme,
      ReaderThemeMode.stone: AppTheme.stoneTheme,
      ReaderThemeMode.nightInk: AppTheme.nightInkTheme,
      ReaderThemeMode.forest: AppTheme.forestTheme,
    };
    for (final entry in expected.entries) {
      final resolved = AppTheme.resolveReaderTheme(entry.key, base);
      final reference = entry.value();
      expect(resolved.colorScheme.surface, reference.colorScheme.surface);
      expect(resolved.colorScheme.onSurface, reference.colorScheme.onSurface);
      expect(resolved.colorScheme.primary, reference.colorScheme.primary);
    }
  });

  testWidgets('reader renders each calm theme with serif verse at AA', (
    tester,
  ) async {
    _setViewport(tester, const Size(412, 915));
    const calmModes = <ReaderThemeMode>[
      ReaderThemeMode.linen,
      ReaderThemeMode.stone,
      ReaderThemeMode.nightInk,
      ReaderThemeMode.forest,
    ];
    for (final mode in calmModes) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: verses,
            settings: AppSettings(readerTheme: mode),
          ),
        ),
      );
      await tester.pump();

      final expected = AppTheme.resolveReaderTheme(
        mode,
        AppTheme.goldLightTheme(),
      );
      final scheme = expected.colorScheme;
      expect(
        Theme.of(tester.element(find.byKey(const Key('verse_tile_33'))))
            .colorScheme
            .surface,
        scheme.surface,
        reason: mode.name,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('verse_number_33')))
            .style!
            .color,
        scheme.primary,
        reason: mode.name,
      );

      final richTexts = tester.widgetList<RichText>(
        find.descendant(
          of: find.byKey(const Key('verse_tile_33')),
          matching: find.byType(RichText),
        ),
      );
      final styles = richTexts.expand((rich) => _spanStyles(rich.text));
      expect(
        styles.any(
          (style) =>
              style?.fontFamily == AppTypography.serifFamily &&
              style?.color == scheme.onSurface,
        ),
        isTrue,
        reason: '${mode.name} verse uses serif text in onSurface',
      );
      expect(
        _contrast(scheme.onSurface, scheme.surface),
        greaterThanOrEqualTo(4.5),
        reason: mode.name,
      );
      expect(tester.takeException(), isNull, reason: mode.name);
    }
  });

  testWidgets('reader calm themes fit 360 dp at text scale 2.0', (
    tester,
  ) async {
    _setViewport(tester, const Size(360, 640));
    for (final mode in <ReaderThemeMode>[
      ReaderThemeMode.linen,
      ReaderThemeMode.stone,
      ReaderThemeMode.nightInk,
      ReaderThemeMode.forest,
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
          home: ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: verses,
            settings: AppSettings(readerTheme: mode),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: mode.name);
      expect(find.byKey(const Key('verse_number_33')), findsOneWidget);
    }
  });

  testWidgets('theme picker shows a token preview swatch for every mode', (
    tester,
  ) async {
    final harness = await _openSettingsSheet(tester);
    final appTheme = AppTheme.goldLightTheme();
    for (final mode in ReaderThemeMode.values) {
      final expected = AppTheme.resolveReaderTheme(mode, appTheme);
      expect(
        find.byKey(Key('settings_reader_theme_${mode.name}')),
        findsOneWidget,
        reason: mode.name,
      );
      final swatchFinder = find.byKey(
        Key('settings_reader_theme_swatch_${mode.name}'),
      );
      expect(swatchFinder, findsOneWidget, reason: mode.name);
      final swatch = tester.widget<Container>(swatchFinder);
      final decoration = swatch.decoration! as BoxDecoration;
      expect(
        decoration.color,
        expected.colorScheme.surface,
        reason: '${mode.name} base',
      );
      expect(
        tester.getSize(swatchFinder),
        const Size(AppSpacing.xl, AppSpacing.xl),
        reason: mode.name,
      );

      final accentFinder = find.byKey(
        Key('settings_reader_theme_swatch_accent_${mode.name}'),
      );
      expect(accentFinder, findsOneWidget, reason: mode.name);
      final accent = tester.widget<Container>(accentFinder);
      expect(
        (accent.decoration! as BoxDecoration).color,
        expected.colorScheme.primary,
        reason: '${mode.name} accent',
      );

      final glyph = tester.widget<Text>(
        find.byKey(Key('settings_reader_theme_swatch_glyph_${mode.name}')),
      );
      expect(
        glyph.style?.color,
        expected.colorScheme.onSurface,
        reason: '${mode.name} glyph',
      );
      expect(glyph.style?.fontFamily, AppTypography.serifFamily);
    }

    for (final label in <String>['Лён', 'Камень', 'Ночные чернила', 'Лес']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(tester.takeException(), isNull);
    await _closeSettings(tester, harness.db, harness.notifier);
  });

  testWidgets('tapping calm themes selects and persists them', (tester) async {
    final harness = await _openSettingsSheet(tester);
    for (final mode in <ReaderThemeMode>[
      ReaderThemeMode.forest,
      ReaderThemeMode.nightInk,
      ReaderThemeMode.stone,
      ReaderThemeMode.linen,
    ]) {
      final chipFinder = find.byKey(Key('settings_reader_theme_${mode.name}'));
      await tester.ensureVisible(chipFinder);
      await tester.pumpAndSettle();
      await tester.tap(chipFinder);
      await tester.pumpAndSettle();
      await _waitForStored(tester, harness.notifier, harness.repository);

      expect(harness.notifier.value.readerTheme, mode, reason: mode.name);
      final stored = await tester.runAsync(
        () => harness.repository.loadSettings(),
      );
      expect(stored?.readerTheme, mode, reason: '${mode.name} persisted');
      expect(
        tester.widget<ChoiceChip>(chipFinder).selected,
        isTrue,
        reason: mode.name,
      );
      expect(tester.takeException(), isNull, reason: mode.name);
    }
    await _closeSettings(tester, harness.db, harness.notifier);
  });

  testWidgets('theme picker with swatches fits 360 dp at text scale 2.0', (
    tester,
  ) async {
    final harness = await _openSettingsSheet(
      tester,
      size: const Size(360, 640),
      textScale: 2.0,
    );
    expect(tester.takeException(), isNull);
    for (final mode in ReaderThemeMode.values) {
      final chipFinder = find.byKey(Key('settings_reader_theme_${mode.name}'));
      await tester.ensureVisible(chipFinder);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: mode.name);
      expect(
        find.byKey(Key('settings_reader_theme_swatch_${mode.name}')),
        findsOneWidget,
        reason: mode.name,
      );
    }
    final forestChip = find.byKey(const Key('settings_reader_theme_forest'));
    await tester.ensureVisible(forestChip);
    await tester.pumpAndSettle();
    await tester.tap(forestChip);
    await tester.pumpAndSettle();
    await _waitForStored(tester, harness.notifier, harness.repository);
    expect(harness.notifier.value.readerTheme, ReaderThemeMode.forest);
    expect(tester.takeException(), isNull);
    await _closeSettings(tester, harness.db, harness.notifier);
  });
}
