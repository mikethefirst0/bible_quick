import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/widgets/paper_pattern_background.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const String _patternAsset = 'assets/branding/bg_pattern.png';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

int _paeth(int a, int b, int c) {
  final p = a + b - c;
  final pa = (p - a).abs();
  final pb = (p - b).abs();
  final pc = (p - c).abs();
  if (pa <= pb && pa <= pc) {
    return a;
  }
  if (pb <= pc) {
    return b;
  }
  return c;
}

/// Decodes the RGB pixels of the 8-bit truecolour (non-interlaced) wave PNG
/// without any image package, so the contrast test measures the real asset.
({int width, int height, Uint8List rgb}) _decodeRgbPng(Uint8List bytes) {
  const signature = <int>[137, 80, 78, 71, 13, 10, 26, 10];
  for (var i = 0; i < signature.length; i++) {
    if (bytes[i] != signature[i]) {
      throw StateError('Not a PNG');
    }
  }
  final data = ByteData.sublistView(bytes);
  var offset = 8;
  var width = 0;
  var height = 0;
  final idat = BytesBuilder(copy: false);
  while (offset + 8 <= bytes.length) {
    final length = data.getUint32(offset);
    final type = String.fromCharCodes(bytes, offset + 4, offset + 8);
    if (type == 'IHDR') {
      width = data.getUint32(offset + 8);
      height = data.getUint32(offset + 12);
      final bitDepth = bytes[offset + 16];
      final colorType = bytes[offset + 17];
      final interlace = bytes[offset + 20];
      if (bitDepth != 8 || colorType != 2 || interlace != 0) {
        throw StateError(
          'Unsupported PNG: depth=$bitDepth color=$colorType interlace=$interlace',
        );
      }
    } else if (type == 'IDAT') {
      idat.add(bytes.sublist(offset + 8, offset + 8 + length));
    } else if (type == 'IEND') {
      break;
    }
    offset += 12 + length;
  }
  if (width == 0 || height == 0) {
    throw StateError('PNG has no IHDR');
  }
  final raw = ZLibCodec().decode(idat.takeBytes());
  final stride = width * 3;
  final rgb = Uint8List(stride * height);
  var src = 0;
  for (var y = 0; y < height; y++) {
    final filter = raw[src++];
    final row = y * stride;
    for (var x = 0; x < stride; x++) {
      final value = raw[src + x];
      final a = x >= 3 ? rgb[row + x - 3] : 0;
      final b = y > 0 ? rgb[row - stride + x] : 0;
      final c = (y > 0 && x >= 3) ? rgb[row - stride + x - 3] : 0;
      rgb[row + x] = switch (filter) {
        0 => value,
        1 => (value + a) & 0xFF,
        2 => (value + b) & 0xFF,
        3 => (value + ((a + b) >> 1)) & 0xFF,
        4 => (value + _paeth(a, b, c)) & 0xFF,
        _ => throw StateError('Unknown PNG filter $filter'),
      };
    }
    src += stride;
  }
  return (width: width, height: height, rgb: rgb);
}

/// Blends the wave pixels over [page] at [opacity] and returns the darkest and
/// lightest resulting page tones — the worst case for dark and light text.
({Color darkest, Color lightest}) _worstCasePage(
  Uint8List rgb,
  Color page,
  double opacity,
) {
  var minLum = double.infinity;
  var maxLum = -1.0;
  var darkest = page;
  var lightest = page;
  for (var i = 0; i + 2 < rgb.length; i += 6) {
    final r = (rgb[i] / 255) * opacity + page.r * (1 - opacity);
    final g = (rgb[i + 1] / 255) * opacity + page.g * (1 - opacity);
    final b = (rgb[i + 2] / 255) * opacity + page.b * (1 - opacity);
    final blended = Color.from(alpha: 1, red: r, green: g, blue: b);
    final lum = blended.computeLuminance();
    if (lum < minLum) {
      minLum = lum;
      darkest = blended;
    }
    if (lum > maxLum) {
      maxLum = lum;
      lightest = blended;
    }
  }
  return (darkest: darkest, lightest: lightest);
}

double _worstContrast(Color fg, ({Color darkest, Color lightest}) bg) =>
    math.min(_contrast(fg, bg.darkest), _contrast(fg, bg.lightest));

Map<String, ThemeData> _lightThemes() => <String, ThemeData>{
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

  late List<Book> books;

  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  group('E6 background pattern', () {
    test('is subtle and dissolves before the content zone', () {
      expect(AppBackgroundPattern.opacity, greaterThan(0));
      expect(AppBackgroundPattern.opacity, lessThanOrEqualTo(0.18));
      expect(AppBackgroundPattern.fadeStart, greaterThan(0));
      expect(AppBackgroundPattern.fadeEnd, lessThanOrEqualTo(0.4));
      expect(
        AppBackgroundPattern.fadeEnd,
        greaterThan(AppBackgroundPattern.fadeStart),
      );

      final mask = AppBackgroundPattern.fadeMask;
      expect(mask.begin, Alignment.topCenter);
      expect(mask.end, Alignment.bottomCenter);
      expect(mask.stops, <double>[
        0.0,
        AppBackgroundPattern.fadeStart,
        AppBackgroundPattern.fadeEnd,
        1.0,
      ]);
      expect(mask.colors[0].a, 1.0);
      expect(mask.colors[1].a, 1.0);
      expect(mask.colors[2].a, 0.0);
      expect(mask.colors[3].a, 0.0);
    });

    test('worst-case wave pixels keep text and accent AA on every light page', () {
      final png = _decodeRgbPng(File(_patternAsset).readAsBytesSync());
      expect(png.width, 720);
      expect(png.height, 1280);

      for (final entry in _lightThemes().entries) {
        final scheme = entry.value.colorScheme;
        final page = entry.value.extension<AppSurfaces>()!.base;
        final worst = _worstCasePage(
          png.rgb,
          page,
          AppBackgroundPattern.opacity,
        );
        expect(
          worst.darkest.computeLuminance(),
          lessThan(worst.lightest.computeLuminance()),
          reason: '${entry.key}: the texture must actually vary the page',
        );

        for (final fg in <String, Color>{
          'onSurface': scheme.onSurface,
          'onSurfaceVariant': scheme.onSurfaceVariant,
          'primary': scheme.primary,
        }.entries) {
          expect(
            _worstContrast(fg.value, worst),
            greaterThanOrEqualTo(4.5),
            reason: '${entry.key}: ${fg.key} over the wave texture',
          );
        }

        // E6 is a real reduction: the same test against the old 0.35 sheet
        // gives strictly worse secondary-text contrast on every light page.
        final legacy = _worstCasePage(png.rgb, page, 0.35);
        expect(
          _worstContrast(scheme.onSurfaceVariant, worst),
          greaterThan(_worstContrast(scheme.onSurfaceVariant, legacy)),
          reason: '${entry.key}: new wave sheet is subtler than 0.35',
        );
      }
    });

    testWidgets(
      'renders as a masked, low-opacity, non-interactive decoration',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.goldLightTheme(),
            home: QuickInputScreen(
              books: books,
              backgroundAssetPath: _patternAsset,
            ),
          ),
        );
        await tester.pump();

        final layer = find.byKey(const Key('home_background_pattern'));
        expect(layer, findsOneWidget);
        expect(find.byType(PaperPatternBackground), findsOneWidget);
        expect(
          tester
              .widget<IgnorePointer>(
                find.descendant(
                  of: layer,
                  matching: find.byType(IgnorePointer),
                ),
              )
              .ignoring,
          isTrue,
        );
        final mask = tester.widget<ShaderMask>(
          find.descendant(of: layer, matching: find.byType(ShaderMask)),
        );
        expect(mask.blendMode, BlendMode.dstIn);
        expect(
          mask.shaderCallback(const Rect.fromLTWH(0, 0, 200, 400)),
          isNotNull,
        );
        expect(
          tester
              .widget<Opacity>(
                find.descendant(of: layer, matching: find.byType(Opacity)),
              )
              .opacity,
          AppBackgroundPattern.opacity,
        );
        final image = tester.widget<Image>(
          find.descendant(of: layer, matching: find.byType(Image)),
        );
        expect(image.fit, BoxFit.cover);
        expect(image.excludeFromSemantics, isTrue);

        // Dark themes keep the tonal page clean: no wave sheet at all.
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.goldDarkTheme(),
            home: QuickInputScreen(
              books: books,
              backgroundAssetPath: _patternAsset,
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump();
        expect(layer, findsNothing);
        expect(find.byType(Image), findsNothing);
      },
    );

    testWidgets('dissolves above the recent chips on the reference phone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: QuickInputScreen(
            books: books,
            backgroundAssetPath: _patternAsset,
            recentPassages: const <RecentPassage>[
              RecentPassage(bookId: 40, chapter: 6, verse: 33, openedAt: 2000),
              RecentPassage(bookId: 19, chapter: 19, verse: 1, openedAt: 1000),
            ],
            loadRecentVerseText: (RecentPassage passage) async =>
                'Кто ищет мудрости, тот находит её в тишине.',
            onOpenRecent: (RecentPassage passage) {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();

      final layerRect = tester.getRect(
        find.byKey(const Key('home_background_pattern')),
      );
      final fadeEndY =
          layerRect.top + layerRect.height * AppBackgroundPattern.fadeEnd;
      final chipsTop = tester
          .getRect(find.byKey(const Key('last_opened_button')))
          .top;
      expect(
        fadeEndY,
        lessThanOrEqualTo(chipsTop),
        reason:
            'the wave sheet must be fully gone before the recent chips row '
            '(fade ends at $fadeEndY, chips start at $chipsTop)',
      );
      // The idle top of the page still gets the texture.
      expect(
        fadeEndY,
        greaterThan(layerRect.top + layerRect.height * 0.2),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
