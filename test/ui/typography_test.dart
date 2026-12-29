import 'dart:io';

import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/heading.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/reader_screen.dart';
import 'package:bib_go/ui/tabular_figures.dart';
import 'package:bib_go/ui/typography.dart';
import 'package:bib_go/ui/widgets/reader_chrome.dart';
import 'package:bib_go/ui/widgets/record_formatted_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

bool _hasTabularFigures(TextStyle? style) =>
    style?.fontFeatures?.any((feature) => feature.feature == 'tnum') ?? false;

Iterable<TextStyle?> _spanStyles(InlineSpan span) sync* {
  final style = span.style;
  if (style != null) yield style;
  if (span is TextSpan) {
    for (final child in span.children ?? const <InlineSpan>[]) {
      yield* _spanStyles(child);
    }
  }
}

bool _containsSequence(List<int> haystack, List<int> needle) {
  if (needle.isEmpty || needle.length > haystack.length) return false;
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var matches = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        matches = false;
        break;
      }
    }
    if (matches) return true;
  }
  return false;
}

String _firstRichTextFamily(WidgetTester tester, Finder finder) {
  final rich = find.descendant(of: finder, matching: find.byType(RichText));
  expect(rich, findsWidgets);
  return tester.widget<RichText>(rich.first).text.style?.fontFamily ?? '';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const fontPins = <String, int>{
    'assets/fonts/ptserif/PT_Serif-Regular.ttf': 359048,
    'assets/fonts/ptserif/PT_Serif-Bold.ttf': 339996,
    'assets/fonts/ptserif/PT_Serif-Italic.ttf': 375356,
    'assets/fonts/ptserif/PT_Serif-BoldItalic.ttf': 337580,
  };
  const fontSpecs = <String, ({int weight, bool italic})>{
    'assets/fonts/ptserif/PT_Serif-Regular.ttf': (weight: 400, italic: false),
    'assets/fonts/ptserif/PT_Serif-Bold.ttf': (weight: 700, italic: false),
    'assets/fonts/ptserif/PT_Serif-Italic.ttf': (weight: 400, italic: true),
    'assets/fonts/ptserif/PT_Serif-BoldItalic.ttf': (weight: 700, italic: true),
  };
  const oflPath = 'assets/fonts/ptserif/OFL.txt';
  const oflPin = 4434;

  final scaleRoles = <String, TextStyle>{
    'displayLarge': AppTypography.displayLarge,
    'displayMedium': AppTypography.displayMedium,
    'displaySmall': AppTypography.displaySmall,
    'headlineLarge': AppTypography.headlineLarge,
    'headlineMedium': AppTypography.headlineMedium,
    'headlineSmall': AppTypography.headlineSmall,
    'titleLarge': AppTypography.titleLarge,
    'titleMedium': AppTypography.titleMedium,
    'titleSmall': AppTypography.titleSmall,
    'bodyLarge': AppTypography.bodyLarge,
    'bodyMedium': AppTypography.bodyMedium,
    'bodySmall': AppTypography.bodySmall,
    'labelLarge': AppTypography.labelLarge,
    'labelMedium': AppTypography.labelMedium,
    'labelSmall': AppTypography.labelSmall,
  };
  const expectedSizes = <String, double>{
    'displayLarge': 57,
    'displayMedium': 45,
    'displaySmall': 36,
    'headlineLarge': 32,
    'headlineMedium': 28,
    'headlineSmall': 24,
    'titleLarge': 22,
    'titleMedium': 16,
    'titleSmall': 14,
    'bodyLarge': 16,
    'bodyMedium': 14,
    'bodySmall': 12,
    'labelLarge': 14,
    'labelMedium': 12,
    'labelSmall': 11,
  };

  Map<String, TextStyle?> themeRoles(TextTheme textTheme) =>
      <String, TextStyle?>{
        'displayLarge': textTheme.displayLarge,
        'displayMedium': textTheme.displayMedium,
        'displaySmall': textTheme.displaySmall,
        'headlineLarge': textTheme.headlineLarge,
        'headlineMedium': textTheme.headlineMedium,
        'headlineSmall': textTheme.headlineSmall,
        'titleLarge': textTheme.titleLarge,
        'titleMedium': textTheme.titleMedium,
        'titleSmall': textTheme.titleSmall,
        'bodyLarge': textTheme.bodyLarge,
        'bodyMedium': textTheme.bodyMedium,
        'bodySmall': textTheme.bodySmall,
        'labelLarge': textTheme.labelLarge,
        'labelMedium': textTheme.labelMedium,
        'labelSmall': textTheme.labelSmall,
      };

  group('PT Serif asset pins', () {
    test('bundled font files exist with pinned sizes and family name', () {
      final familyNameUtf16be = 'PT Serif'.codeUnits
          .expand((unit) => <int>[(unit >> 8) & 0xFF, unit & 0xFF])
          .toList();
      for (final entry in fontPins.entries) {
        final file = File(entry.key);
        expect(file.existsSync(), isTrue, reason: 'missing ${entry.key}');
        final bytes = file.readAsBytesSync();
        expect(bytes.length, entry.value, reason: 'size of ${entry.key}');
        expect(bytes.sublist(0, 4), <int>[
          0x00,
          0x01,
          0x00,
          0x00,
        ], reason: '${entry.key} is not a TrueType font');
        expect(
          _containsSequence(bytes, familyNameUtf16be),
          isTrue,
          reason: '${entry.key} does not carry the PT Serif name table',
        );
      }
    });

    test('OFL license text is bundled next to the fonts', () {
      final file = File(oflPath);
      expect(file.existsSync(), isTrue);
      final bytes = file.readAsBytesSync();
      expect(bytes.length, oflPin);
      final text = file.readAsStringSync();
      expect(text, contains('SIL OPEN FONT LICENSE'));
      expect(text, contains('ParaType'));
      expect(text, contains('Version 1.1'));
    });

    test('pubspec declares the pinned family, weights, styles and license', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('family: PT Serif'));
      expect(pubspec, contains(oflPath));
      for (final spec in fontSpecs.entries) {
        final index = pubspec.indexOf(spec.key);
        expect(index, isNot(-1), reason: 'asset ${spec.key} is not declared');
        final tail = pubspec.substring(index + spec.key.length);
        final next = tail.indexOf('- asset:');
        final block = next == -1 ? tail : tail.substring(0, next);
        expect(
          block,
          contains('weight: ${spec.value.weight}'),
          reason: 'weight of ${spec.key}',
        );
        if (spec.value.italic) {
          expect(block, contains('style: italic'), reason: spec.key);
        } else {
          expect(block, isNot(contains('style: italic')), reason: spec.key);
        }
      }
      expect(pubspec, isNot(contains('https://fonts.gstatic.com')));
    });
  });

  group('AppTypography scale', () {
    test('defines one sans scale for all 15 Material roles', () {
      expect(scaleRoles.length, 15);
      for (final entry in scaleRoles.entries) {
        final role = entry.key;
        final style = entry.value;
        expect(style.fontFamily, AppTypography.sansFamily, reason: role);
        expect(style.fontSize, expectedSizes[role], reason: role);
        expect(style.height, isNotNull, reason: role);
        expect(style.fontWeight, isNotNull, reason: role);
        expect(style.letterSpacing, isNotNull, reason: role);
        expect(style.color, isNull, reason: '$role is tinted by the theme');
        expect(
          style.leadingDistribution,
          TextLeadingDistribution.even,
          reason: role,
        );
      }
      expect(AppTypography.sansFamily, 'Roboto');
      expect(AppTypography.serifFamily, 'PT Serif');
      expect(AppTypography.appBarTitleBase.fontFamily, 'Roboto');
      expect(AppTypography.appBarTitleBase.fontSize, 20);
      expect(AppTypography.appBarTitleBase.fontWeight, FontWeight.w600);
      expect(AppTypography.appBarTitleBase.letterSpacing, 0.2);
    });

    test('sizes descend along every scale chain', () {
      double size(String role) => scaleRoles[role]!.fontSize!;
      expect(size('displayLarge'), greaterThan(size('displayMedium')));
      expect(size('displayMedium'), greaterThan(size('displaySmall')));
      expect(size('displaySmall'), greaterThan(size('headlineLarge')));
      expect(size('headlineLarge'), greaterThan(size('headlineMedium')));
      expect(size('headlineMedium'), greaterThan(size('headlineSmall')));
      expect(size('headlineSmall'), greaterThan(size('titleLarge')));
      expect(size('titleLarge'), greaterThan(size('titleMedium')));
      expect(size('titleMedium'), greaterThan(size('titleSmall')));
      expect(size('bodyLarge'), greaterThan(size('bodyMedium')));
      expect(size('bodyMedium'), greaterThan(size('bodySmall')));
      expect(size('labelLarge'), greaterThan(size('labelMedium')));
      expect(size('labelMedium'), greaterThan(size('labelSmall')));
      expect(size('titleSmall'), greaterThanOrEqualTo(size('bodySmall')));
      expect(size('bodyMedium'), greaterThanOrEqualTo(size('labelLarge')));
    });

    test('helpers map reading families and tabular references', () {
      expect(
        AppTypography.readingFamily(ReaderFontFamily.serif),
        AppTypography.serifFamily,
      );
      expect(
        AppTypography.readingFamily(ReaderFontFamily.roboto),
        AppTypography.sansFamily,
      );

      final verse = AppTypography.verse(
        family: ReaderFontFamily.serif,
        fontSize: 20,
        lineHeight: 1.6,
        color: const Color(0xFF112233),
      );
      expect(verse.fontFamily, 'PT Serif');
      expect(verse.fontSize, 20);
      expect(verse.height, 1.6);
      expect(verse.color, const Color(0xFF112233));
      expect(verse.fontWeight, FontWeight.w400);
      expect(verse.leadingDistribution, TextLeadingDistribution.even);

      final robotoVerse = AppTypography.verse(
        family: ReaderFontFamily.roboto,
        fontSize: 18,
        lineHeight: 1.5,
      );
      expect(robotoVerse.fontFamily, 'Roboto');

      final defaultScripture = AppTypography.scripture(
        base: AppTypography.bodyMedium,
        fontWeight: FontWeight.w700,
      );
      expect(defaultScripture.fontFamily, 'PT Serif');
      expect(defaultScripture.fontWeight, FontWeight.w700);
      expect(defaultScripture.fontSize, AppTypography.bodyMedium.fontSize);
      expect(defaultScripture.color, isNull);

      final customScripture = AppTypography.scripture(
        family: ReaderFontFamily.roboto,
        fontSize: 15,
        height: 1.35,
        color: const Color(0xFF445566),
        fontStyle: FontStyle.italic,
      );
      expect(customScripture.fontFamily, 'Roboto');
      expect(customScripture.fontSize, 15);
      expect(customScripture.height, 1.35);
      expect(customScripture.color, const Color(0xFF445566));
      expect(customScripture.fontStyle, FontStyle.italic);

      final reference = AppTypography.reference(AppTypography.titleSmall);
      expect(_hasTabularFigures(reference), isTrue);
      expect(reference.fontFamily, AppTypography.sansFamily);
      expect(reference.fontSize, AppTypography.titleSmall.fontSize);
      expect(_hasTabularFigures(AppTypography.reference(null)), isTrue);

      const existing = FontFeature('ss01');
      final preserved = const TextStyle(
        fontFeatures: <FontFeature>[existing],
      ).withTabularFigures!;
      expect(_hasTabularFigures(preserved), isTrue);
      expect(preserved.fontFeatures, contains(existing));
    });

    test('textTheme tints every role with scheme.onSurface', () {
      for (final brightness in Brightness.values) {
        final scheme = ColorScheme.fromSeed(
          seedColor: const Color(0xFF7A4E2D),
          brightness: brightness,
        );
        final roles = themeRoles(AppTypography.textTheme(scheme));
        expect(roles.keys.toSet(), scaleRoles.keys.toSet());
        for (final entry in roles.entries) {
          final style = entry.value;
          expect(style, isNotNull, reason: entry.key);
          expect(
            style!.fontFamily,
            AppTypography.sansFamily,
            reason: entry.key,
          );
          expect(style.color, scheme.onSurface, reason: entry.key);
          expect(
            style.fontSize,
            scaleRoles[entry.key]!.fontSize,
            reason: entry.key,
          );
        }
        final appBarTitle = AppTypography.appBarTitle(scheme.onSurface);
        expect(appBarTitle.color, scheme.onSurface);
        expect(appBarTitle.fontFamily, AppTypography.sansFamily);
      }
    });
  });

  group('AppTheme wiring', () {
    final themes = <String, ThemeData>{
      'light': AppTheme.lightTheme(),
      'dark': AppTheme.darkTheme(),
      'amoled': AppTheme.amoledTheme(),
      'goldLight': AppTheme.goldLightTheme(),
      'goldDark': AppTheme.goldDarkTheme(),
      'silverLight': AppTheme.silverLightTheme(),
      'silverDark': AppTheme.silverDarkTheme(),
      'dynamicLight': AppTheme.fromDynamicScheme(
        ColorScheme.fromSeed(seedColor: const Color(0xFF1F6F78)),
      ),
      'dynamicDark': AppTheme.fromDynamicScheme(
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF1F6F78),
          brightness: Brightness.dark,
        ),
      ),
    };

    test('every theme exposes the single sans scale and tabular app bar', () {
      for (final entry in themes.entries) {
        final theme = entry.value;
        expect(theme.textTheme.bodyMedium?.fontFamily, 'Roboto');
        final roles = themeRoles(theme.textTheme);
        for (final role in scaleRoles.entries) {
          final style = roles[role.key];
          expect(style, isNotNull, reason: '${entry.key}/${role.key}');
          expect(
            style!.fontFamily,
            AppTypography.sansFamily,
            reason: '${entry.key}/${role.key}',
          );
          expect(
            style.fontSize,
            role.value.fontSize,
            reason: '${entry.key}/${role.key}',
          );
          expect(
            style.height,
            role.value.height,
            reason: '${entry.key}/${role.key}',
          );
          expect(
            style.fontWeight,
            role.value.fontWeight,
            reason: '${entry.key}/${role.key}',
          );
          expect(
            style.letterSpacing,
            role.value.letterSpacing,
            reason: '${entry.key}/${role.key}',
          );
          expect(
            style.color,
            theme.colorScheme.onSurface,
            reason: '${entry.key}/${role.key}',
          );
        }
        final titleStyle = theme.appBarTheme.titleTextStyle;
        expect(titleStyle, isNotNull, reason: entry.key);
        expect(titleStyle!.fontFamily, AppTypography.sansFamily);
        expect(titleStyle.fontSize, AppTypography.appBarTitleBase.fontSize);
        expect(titleStyle.fontWeight, AppTypography.appBarTitleBase.fontWeight);
        expect(
          titleStyle.letterSpacing,
          AppTypography.appBarTitleBase.letterSpacing,
        );
        expect(titleStyle.color, theme.colorScheme.onSurface);
      }
    });

    testWidgets('UI text inherits Roboto from the theme', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: Scaffold(
            appBar: AppBar(title: const Text('Поиск')),
            body: const Center(child: Text('Интерфейс')),
          ),
        ),
      );
      expect(_firstRichTextFamily(tester, find.text('Поиск')), 'Roboto');
      expect(_firstRichTextFamily(tester, find.text('Интерфейс')), 'Roboto');
      final appBarParagraph = tester.widget<RichText>(
        find.descendant(
          of: find.text('Поиск'),
          matching: find.byType(RichText),
        ),
      );
      expect(appBarParagraph.text.style?.fontWeight, FontWeight.w600);
      expect(appBarParagraph.text.style?.fontSize, 20);
    });
  });

  group('AppSettings typeface preference', () {
    test('default reading typeface is the bundled serif', () {
      expect(AppSettings.defaultFontFamily, ReaderFontFamily.serif);
      expect(const AppSettings().fontFamily, ReaderFontFamily.serif);
      expect(
        AppSettings.fromKeyValueMap(const <String, String>{}).fontFamily,
        ReaderFontFamily.serif,
      );
      expect(
        AppSettings.fromKeyValueMap(const <String, String>{
          'font_family': 'roboto',
        }).fontFamily,
        ReaderFontFamily.roboto,
      );
      expect(
        AppSettings.fromKeyValueMap(const <String, String>{
          'font_family': 'serif',
        }).fontFamily,
        ReaderFontFamily.serif,
      );
      expect(const AppSettings().toKeyValueMap()['font_family'], 'serif');
    });
  });

  group('Scripture and reference widgets', () {
    const matthew = Book(
      id: 40,
      code: 'МФ',
      name: 'Матфея',
      chapters: 28,
      abbr: 'Мф',
    );
    const matthewVerses = <Verse>[
      Verse(bookId: 40, chapter: 6, verse: 33, text: 'Синтетический стих 33.'),
    ];
    const headings = <Heading>[
      Heading(
        bookId: 40,
        chapter: 6,
        afterVerse: 33,
        order: 0,
        kind: HeadingKind.section,
        text: 'Раздел',
      ),
      Heading(
        bookId: 40,
        chapter: 6,
        afterVerse: 33,
        order: 1,
        kind: HeadingKind.superscription,
        text: 'Надпись',
      ),
      Heading(
        bookId: 40,
        chapter: 6,
        afterVerse: 33,
        order: 2,
        kind: HeadingKind.note,
        text: 'Примечание',
      ),
    ];

    void setViewport(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    }

    testWidgets('ReaderScreen renders default Scripture in PT Serif', (
      tester,
    ) async {
      setViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: const ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: matthewVerses,
            headings: headings,
          ),
        ),
      );
      await tester.pump();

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
              style?.fontSize == 18 &&
              style?.height == 1.5,
        ),
        isTrue,
      );

      final numberFinder = find.byKey(const Key('verse_number_33'));
      final numberText = tester.widget<Text>(numberFinder);
      expect(_hasTabularFigures(numberText.style), isTrue);
      expect(_firstRichTextFamily(tester, numberFinder), 'Roboto');

      for (final heading in headings) {
        final key = Key(
          'chapter_heading_${heading.kind.name}_${heading.afterVerse}_'
          '${heading.order}',
        );
        final text = find.descendant(
          of: find.byKey(key),
          matching: find.text(heading.text),
        );
        expect(text, findsOneWidget);
        expect(tester.widget<Text>(text).style?.fontFamily, 'PT Serif');
      }

      final collapsingTitle = find.descendant(
        of: find.byType(ReaderCollapsingTitle),
        matching: find.byType(Text),
      );
      expect(collapsingTitle, findsOneWidget);
      expect(
        _hasTabularFigures(tester.widget<Text>(collapsingTitle).style),
        isTrue,
      );
      expect(_firstRichTextFamily(tester, collapsingTitle), 'Roboto');
      expect(tester.takeException(), isNull);
    });

    testWidgets('ReaderScreen honors the Roboto reading preference', (
      tester,
    ) async {
      setViewport(tester);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: const ReaderScreen(
            book: matthew,
            chapter: 6,
            verses: matthewVerses,
            headings: headings,
            settings: AppSettings(fontFamily: ReaderFontFamily.roboto),
          ),
        ),
      );
      await tester.pump();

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
              style?.fontFamily == 'Roboto' &&
              style?.fontSize == 18 &&
              style?.height == 1.5,
        ),
        isTrue,
      );
      expect(styles.any((style) => style?.fontFamily == 'PT Serif'), isFalse);
      final sectionHeading = find.descendant(
        of: find.byKey(const Key('chapter_heading_section_33_0')),
        matching: find.text('Раздел'),
      );
      expect(tester.widget<Text>(sectionHeading).style?.fontFamily, 'Roboto');
    });

    testWidgets('RecordFormattedText gives references tabular sans digits', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: Scaffold(
            body: RecordFormattedText(
              text: 'См. Мф 6:33',
              books: const <Book>[matthew],
              onOpenReference: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();

      final link = find.byKey(const Key('scripture_reference_40_6_33_0'));
      expect(link, findsOneWidget);
      final linkText = find.descendant(of: link, matching: find.byType(Text));
      expect(linkText, findsOneWidget);
      final style = tester.widget<Text>(linkText).style;
      expect(_hasTabularFigures(style), isTrue);
      expect(_firstRichTextFamily(tester, link), 'Roboto');
    });
  });
}
