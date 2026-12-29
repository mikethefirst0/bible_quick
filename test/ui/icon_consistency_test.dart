import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

typedef _Rgba = ({int r, int g, int b, int a});

class _Png {
  _Png(this.width, this.height, this._bytes);

  final int width;
  final int height;
  final Uint8List _bytes;

  _Rgba pixel(int x, int y) {
    final i = (y * width + x) * 4;
    return (r: _bytes[i], g: _bytes[i + 1], b: _bytes[i + 2], a: _bytes[i + 3]);
  }

  int count(bool Function(_Rgba p) test, {int step = 2}) {
    var found = 0;
    for (var y = 0; y < height; y += step) {
      for (var x = 0; x < width; x += step) {
        if (test(pixel(x, y))) found++;
      }
    }
    return found;
  }

  double maxVisibleRadius({int alphaThreshold = 10, int step = 2}) {
    final cx = (width - 1) / 2;
    final cy = (height - 1) / 2;
    var maxRadius = 0.0;
    for (var y = 0; y < height; y += step) {
      for (var x = 0; x < width; x += step) {
        if (pixel(x, y).a <= alphaThreshold) continue;
        final dx = x - cx;
        final dy = y - cy;
        final radius = math.sqrt(dx * dx + dy * dy);
        if (radius > maxRadius) maxRadius = radius;
      }
    }
    return maxRadius;
  }
}

Future<_Png> _decodePng(String path) async {
  final bytes = File(path).readAsBytesSync();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final png = _Png(
    image.width,
    image.height,
    data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  image.dispose();
  codec.dispose();
  return png;
}

void _expectUmber(_Rgba p, String reason) {
  expect(p.a, inInclusiveRange(250, 255), reason: '$reason alpha');
  expect(p.r, inInclusiveRange(12, 75), reason: '$reason red');
  expect(p.g, lessThan(p.r), reason: '$reason green');
  expect(p.b, lessThan(p.g), reason: '$reason blue');
  expect(p.b, lessThan(45), reason: '$reason not blue');
}

bool _isWarmPaper(_Rgba p) =>
    p.r >= 225 && p.g >= 210 && p.b >= 170 && p.r >= p.g && p.g >= p.b;

bool _isGold(_Rgba p) =>
    p.r >= 170 && p.g >= 120 && p.b <= 170 && (p.r - p.b) >= 50 && p.g > p.b;

Iterable<File> _dartFilesUnder(String path) =>
    Directory(path)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('D9: single rounded icon weight', () {
    test('every Icons.* reference in lib uses a rounded variant', () {
      final pattern = RegExp(r'\bIcons\.([a-zA-Z0-9_]+)');
      final offenders = <String>[];
      var total = 0;
      final files = _dartFilesUnder('lib').toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      for (final file in files) {
        final source = file.readAsStringSync();
        for (final match in pattern.allMatches(source)) {
          final name = match.group(1)!;
          if (name == 'adaptive') {
            offenders.add('${file.path}: Icons.adaptive is not allowed');
            continue;
          }
          total++;
          if (!name.endsWith('_rounded')) {
            final line =
                '\n'.allMatches(source.substring(0, match.start)).length + 1;
            offenders.add('${file.path}:$line Icons.$name');
          }
        }
      }
      expect(total, greaterThan(100), reason: 'expected icon usage in lib');
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });

    test('lib does not mix in Cupertino or outlined-style icons', () {
      final offenders = <String>[];
      for (final file in _dartFilesUnder('lib')) {
        final source = file.readAsStringSync();
        if (source.contains('CupertinoIcons')) {
          offenders.add('${file.path}: CupertinoIcons');
        }
        if (source.contains('Icons.adaptive')) {
          offenders.add('${file.path}: Icons.adaptive');
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });

    testWidgets('home app bar renders rounded icons', (tester) async {
      final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: QuickInputScreen(
            books: books,
            onOpenSearch: () {},
            onOpenNotebook: () {},
            onOpenSettings: () {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      IconData? iconUnder(Key key) {
        final finder = find.descendant(
          of: find.byKey(key),
          matching: find.byType(Icon),
        );
        if (finder.evaluate().isEmpty) return null;
        return tester.widget<Icon>(finder.first).icon;
      }

      expect(iconUnder(const Key('open_search_button')), Icons.search_rounded);
      expect(iconUnder(const Key('open_notebook_button')), Icons.edit_rounded);
      expect(iconUnder(const Key('app_more_menu')), Icons.more_vert_rounded);

      final appBarIcons = tester
          .widgetList<Icon>(
            find.descendant(
              of: find.byType(AppBar),
              matching: find.byType(Icon),
            ),
          )
          .map((icon) => icon.icon)
          .toList();
      expect(appBarIcons, isNotEmpty);
      for (final icon in appBarIcons) {
        expect(
          icon,
          isIn(<IconData?>{
            Icons.auto_stories_rounded,
            Icons.search_rounded,
            Icons.edit_rounded,
            Icons.more_vert_rounded,
          }),
        );
      }
    });
  });

  group('D9: refreshed launcher icon assets', () {
    test(
      'master app icon is an opaque umber 1024px emblem with paper and gold',
      () async {
        final png = await _decodePng('assets/branding/app_icon.png');
        expect(png.width, 1024);
        expect(png.height, 1024);

        _expectUmber(png.pixel(4, 4), 'top-left corner');
        _expectUmber(png.pixel(1019, 1019), 'bottom-right corner');
        _expectUmber(png.pixel(512, 10), 'top centre');

        final paper = png.pixel(300, 400);
        expect(paper.a, 255);
        expect(_isWarmPaper(paper), isTrue, reason: 'page paper $paper');
        final paperRight = png.pixel(620, 470);
        expect(
          _isWarmPaper(paperRight),
          isTrue,
          reason: 'right page $paperRight',
        );

        final ribbon = png.pixel(528, 656);
        expect(ribbon.a, 255);
        expect(_isGold(ribbon), isTrue, reason: 'gold ribbon $ribbon');

        final goldCount = png.count(_isGold);
        final paperCount = png.count(_isWarmPaper);
        expect(goldCount, greaterThan(2000), reason: 'gold pixels');
        expect(paperCount, greaterThan(8000), reason: 'paper pixels');
      },
    );

    test(
      'adaptive foreground is transparent outside and fits the safe circle',
      () async {
        final png = await _decodePng('assets/branding/app_icon_foreground.png');
        expect(png.width, 1024);
        expect(png.height, 1024);
        for (final corner in const [
          (0, 0),
          (1023, 0),
          (0, 1023),
          (1023, 1023),
        ]) {
          expect(png.pixel(corner.$1, corner.$2).a, 0, reason: '$corner');
        }
        expect(png.pixel(200, 500).a, 0, reason: 'outside emblem');
        expect(png.pixel(373, 464).a, 255);
        expect(_isWarmPaper(png.pixel(373, 464)), isTrue);
        expect(png.pixel(535, 636).a, 255);

        // Android adaptive icons keep the visible mask inside a 66/108 circle.
        final safeRadius = png.width * 0.66 / 2;
        expect(png.maxVisibleRadius(), lessThanOrEqualTo(safeRadius + 2));
      },
    );

    test('monochrome layer is a white silhouette on transparency', () async {
      final png = await _decodePng('assets/branding/app_icon_monochrome.png');
      expect(png.width, 1024);
      expect(png.height, 1024);
      expect(png.pixel(0, 0).a, 0);
      expect(png.pixel(900, 900).a, 0);

      final white = png.pixel(373, 464);
      expect(white.a, 255);
      expect((white.r, white.g, white.b), (255, 255, 255));
      final ribbon = png.pixel(535, 636);
      expect(ribbon.a, 255);
      expect((ribbon.r, ribbon.g, ribbon.b), (255, 255, 255));

      final opaque = png.count((p) => p.a == 255, step: 4);
      expect(opaque, greaterThan(5000));
      final tinted = png.count(
        (p) => p.a == 255 && (p.r < 250 || p.g < 250 || p.b < 250),
        step: 4,
      );
      expect(tinted, 0, reason: 'monochrome must stay white');
    });

    test(
      'Android launcher, adaptive and splash resources match the new art',
      () async {
        const mipmaps = <String, int>{
          'mipmap-mdpi': 48,
          'mipmap-hdpi': 72,
          'mipmap-xhdpi': 96,
          'mipmap-xxhdpi': 144,
          'mipmap-xxxhdpi': 192,
        };
        const drawables = <String, int>{
          'drawable-mdpi': 108,
          'drawable-hdpi': 162,
          'drawable-xhdpi': 216,
          'drawable-xxhdpi': 324,
          'drawable-xxxhdpi': 432,
        };
        const res = 'android/app/src/main/res';
        for (final entry in mipmaps.entries) {
          final png = await _decodePng('$res/${entry.key}/ic_launcher.png');
          expect(png.width, entry.value, reason: entry.key);
          expect(png.height, entry.value, reason: entry.key);
          _expectUmber(png.pixel(1, 1), '${entry.key} corner');
        }
        for (final entry in drawables.entries) {
          final fg = await _decodePng(
            '$res/${entry.key}/ic_launcher_foreground.png',
          );
          expect(fg.width, entry.value, reason: '${entry.key} foreground');
          expect(fg.pixel(0, 0).a, 0, reason: '${entry.key} foreground corner');
          final mono = await _decodePng(
            '$res/${entry.key}/ic_launcher_monochrome.png',
          );
          expect(mono.width, entry.value, reason: '${entry.key} monochrome');
          expect(
            mono.pixel(0, 0).a,
            0,
            reason: '${entry.key} monochrome corner',
          );
          expect(
            mono.pixel(entry.value ~/ 2, entry.value ~/ 2).a,
            255,
            reason: '${entry.key} monochrome centre',
          );
        }
        for (final variant in const ['drawable', 'drawable-night']) {
          final splash = await _decodePng(
            '$res/$variant-xxxhdpi/android12splash.png',
          );
          expect(splash.width, 1024, reason: variant);
        }
        final adaptive = File('$res/mipmap-anydpi-v26/ic_launcher.xml')
            .readAsStringSync();
        expect(adaptive, contains('@color/ic_launcher_background'));
        expect(adaptive, contains('@drawable/ic_launcher_foreground'));
        expect(adaptive, contains('@drawable/ic_launcher_monochrome'));
        expect(adaptive, contains('<monochrome>'));
        expect(adaptive, contains('android:inset="0%"'));
        final colors = File('$res/values/colors.xml').readAsStringSync();
        expect(colors, contains('#1C130C'));
        final adaptiveBg = RegExp(r'ic_launcher_background">#([0-9A-Fa-f]{6})<')
            .firstMatch(colors);
        expect(adaptiveBg?.group(1)?.toUpperCase(), '1C130C');
      },
    );

    test(
      'web icons, PWA manifest and theme color use the new branding',
      () async {
        const webIcons = <String, int>{
          'web/icons/Icon-192.png': 192,
          'web/icons/Icon-512.png': 512,
          'web/icons/Icon-maskable-192.png': 192,
          'web/icons/Icon-maskable-512.png': 512,
          'web/favicon.png': 64,
        };
        for (final entry in webIcons.entries) {
          final png = await _decodePng(entry.key);
          expect(png.width, entry.value, reason: entry.key);
          expect(png.height, entry.value, reason: entry.key);
          _expectUmber(png.pixel(1, 1), '${entry.key} corner');
        }
        final manifest = File('web/manifest.json').readAsStringSync();
        expect(manifest, contains('"theme_color": "#1C130C"'));
        final index = File('web/index.html').readAsStringSync();
        expect(index, contains('<meta name="theme-color" content="#1C130C">'));
      },
    );

    test('Windows icon carries a multi-size ICO with PNG frames', () {
      final bytes = File('windows/runner/resources/app_icon.ico')
          .readAsBytesSync();
      expect(bytes.length, greaterThan(1000));
      expect(bytes.sublist(0, 4), [0, 0, 1, 0]);
      final count = bytes[4] | (bytes[5] << 8);
      expect(count, 7);
      final sizes = <int>{};
      for (var i = 0; i < count; i++) {
        final entry = 6 + i * 16;
        final width = bytes[entry] == 0 ? 256 : bytes[entry];
        sizes.add(width);
      }
      expect(sizes, containsAll(<int>[16, 32, 48, 64, 128, 256]));
      // Frames are stored as PNG streams (magic at each image offset).
      final pngMagic = <int>[0x89, 0x50, 0x4E, 0x47];
      for (var i = 0; i < count; i++) {
        final entry = 6 + i * 16;
        final size =
            bytes[entry + 8] |
            (bytes[entry + 9] << 8) |
            (bytes[entry + 10] << 16) |
            (bytes[entry + 11] << 24);
        final offset =
            bytes[entry + 12] |
            (bytes[entry + 13] << 8) |
            (bytes[entry + 14] << 16) |
            (bytes[entry + 15] << 24);
        expect(bytes.sublist(offset, offset + 4), pngMagic);
        expect(size, greaterThan(0));
      }
    });

    test('generator configuration points at the new branding assets', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('image_path: assets/branding/app_icon.png'));
      expect(pubspec, contains('adaptive_icon_background: "#1C130C"'));
      expect(
        pubspec,
        contains(
          'adaptive_icon_foreground: assets/branding/app_icon_foreground.png',
        ),
      );
      expect(
        pubspec,
        contains(
          'adaptive_icon_monochrome: assets/branding/app_icon_monochrome.png',
        ),
      );
      expect(pubspec, contains('adaptive_icon_foreground_inset: 0'));
      expect(pubspec, contains('icon_background_color: "#1C130C"'));
      expect(
        pubspec,
        contains('image: assets/branding/app_icon_foreground.png'),
      );
      expect(File('tools/generate_app_icon.ps1').existsSync(), isTrue);
    });

    test('legacy indigo branding is gone from platform configs', () {
      final targets = <String>[
        'pubspec.yaml',
        'web/index.html',
        'web/manifest.json',
        'android/app/src/main/res/values/colors.xml',
        'android/app/src/main/res/values/widget_colors.xml',
        'android/app/src/main/res/values-night/widget_colors.xml',
      ];
      for (final path in targets) {
        final text = File(path).readAsStringSync().toUpperCase();
        expect(text.contains('1A237E'), isFalse, reason: path);
        expect(text.contains('303F9F'), isFalse, reason: path);
      }
    });
  });
}
