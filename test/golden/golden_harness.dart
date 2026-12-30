import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// Logical viewport sizes for the key-screen goldens.
///
/// Phone: a compact 360 x 800 dp Android phone (the smallest width the app
/// targets). Tablet: 800 x 1280 dp portrait — past the 700 dp tablet
/// breakpoint, so home uses the two-pane tablet layout, and below the 860 dp
/// desktop workspace rail. Landscape: 800 x 360 dp — a phone turned on its
/// side, wide enough for the same two-pane home and the 612 dp reading
/// measure. Goldens are captured at devicePixelRatio 1.0, so the PNG size
/// equals these logical sizes.
const Size kGoldenPhoneSize = Size(360, 800);
const Size kGoldenTabletSize = Size(800, 1280);
const Size kGoldenLandscapeSize = Size(800, 360);

const List<String> _robotoFiles = <String>[
  'roboto-regular.ttf',
  'roboto-medium.ttf',
  'roboto-bold.ttf',
  'roboto-italic.ttf',
  'roboto-bolditalic.ttf',
];

bool _goldenFontsLoaded = false;

/// Loads the real text fonts into the test engine so goldens show the app's
/// actual type instead of the blocky default test font:
///
/// * `Roboto` (UI sans) and `MaterialIcons` from the Flutter SDK cache
///   (`bin/cache/artifacts/material_fonts`);
/// * `PT Serif` (bundled OFL reading serif) from `assets/fonts/ptserif`.
///
/// Call once from `setUpAll`. No new dependencies are needed.
Future<void> loadGoldenFonts() async {
  if (_goldenFontsLoaded) {
    return;
  }
  final Directory? sdkFonts = _sdkMaterialFontsDir();
  if (sdkFonts == null) {
    throw StateError(
      'Golden fonts: Flutter SDK material_fonts directory was not found. '
      'Run tests with a complete Flutter SDK cache (or set FLUTTER_ROOT).',
    );
  }
  final List<File> roboto = <File>[
    for (final String name in _robotoFiles) File(p.join(sdkFonts.path, name)),
  ].where((file) => file.existsSync()).toList(growable: false);
  if (roboto.isEmpty) {
    throw StateError('Golden fonts: Roboto is missing in ${sdkFonts.path}.');
  }
  await _loadFamily('Roboto', roboto);
  await _loadFamily('MaterialIcons', <File>[
    File(p.join(sdkFonts.path, 'materialicons-regular.otf')),
  ]);
  await _loadFamily('PT Serif', <File>[
    File(p.join('assets', 'fonts', 'ptserif', 'PT_Serif-Regular.ttf')),
    File(p.join('assets', 'fonts', 'ptserif', 'PT_Serif-Bold.ttf')),
    File(p.join('assets', 'fonts', 'ptserif', 'PT_Serif-Italic.ttf')),
    File(p.join('assets', 'fonts', 'ptserif', 'PT_Serif-BoldItalic.ttf')),
  ]);
  _goldenFontsLoaded = true;
}

Future<void> _loadFamily(String family, List<File> files) async {
  final FontLoader loader = FontLoader(family);
  var added = 0;
  for (final File file in files) {
    if (!file.existsSync()) {
      continue;
    }
    final Uint8List bytes = await file.readAsBytes();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
    added++;
  }
  if (added == 0) {
    throw StateError('Golden fonts: no files found for family "$family".');
  }
  await loader.load();
}

/// Locates `<flutter>/bin/cache/artifacts/material_fonts` from FLUTTER_ROOT or
/// by walking up from the `flutter_tester` executable
/// (`<sdk>/bin/cache/artifacts/engine/<platform>/flutter_tester`).
Directory? _sdkMaterialFontsDir() {
  final List<String> candidates = <String>[];
  final String? root = Platform.environment['FLUTTER_ROOT'];
  if (root != null && root.isNotEmpty) {
    candidates.add(p.join(root, 'bin', 'cache', 'artifacts', 'material_fonts'));
  }
  Directory dir = File(Platform.resolvedExecutable).parent;
  for (var depth = 0; depth < 8; depth++) {
    candidates.add(p.join(dir.path, 'bin', 'cache', 'artifacts', 'material_fonts'));
    final Directory parent = dir.parent;
    if (parent.path == dir.path) {
      break;
    }
    dir = parent;
  }
  for (final String candidate in candidates) {
    final Directory fonts = Directory(candidate);
    if (fonts.existsSync()) {
      return fonts;
    }
  }
  return null;
}

/// Golden comparator that keeps pixel-for-pixel strictness for real changes
/// while tolerating tiny anti-aliasing noise between render hosts.
///
/// The goldens are generated on Windows and compared on Windows locally and on
/// Ubuntu in CI. Both hosts use the same Flutter engine + FreeType rendering,
/// but sub-pixel glyph edges can still differ slightly. A pixel counts as
/// differing only when one of its RGBA channels differs by more than
/// [channelTolerance]; the comparison fails when more than [maxDiffRatio] of
/// all pixels differ. An exact byte match short-circuits immediately.
class TolerantGoldenFileComparator extends LocalFileComparator {
  /// Creates a comparator rooted at [testFile].
  TolerantGoldenFileComparator(
    super.testFile, {
    this.channelTolerance = 24,
    this.maxDiffRatio = 0.002,
  });

  /// Per-channel delta (0-255) treated as anti-aliasing noise.
  final int channelTolerance;

  /// Largest allowed fraction of pixels differing beyond [channelTolerance].
  /// 0.2% of a 360 x 800 phone frame is ~576 px — enough for noise, far too
  /// small to hide a moved card, changed colour or broken layout.
  final double maxDiffRatio;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final List<int> goldenBytes = await getGoldenBytes(golden);
    if (listEquals<int>(goldenBytes, imageBytes)) {
      return true;
    }

    final ui.Codec testCodec = await ui.instantiateImageCodec(imageBytes);
    final ui.Image testImage = (await testCodec.getNextFrame()).image;
    testCodec.dispose();
    final ui.Codec masterCodec = await ui.instantiateImageCodec(
      Uint8List.fromList(goldenBytes),
    );
    final ui.Image masterImage = (await masterCodec.getNextFrame()).image;
    masterCodec.dispose();

    try {
      if (testImage.width != masterImage.width ||
          testImage.height != masterImage.height) {
        throw FlutterError(
          'Golden "$golden": image sizes do not match. '
          'Master: ${masterImage.width}x${masterImage.height}, '
          'test: ${testImage.width}x${testImage.height}.',
        );
      }

      final ByteData testData = (await testImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final ByteData masterData = (await masterImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      final Uint8List testBytes = testData.buffer.asUint8List(
        testData.offsetInBytes,
        testData.lengthInBytes,
      );
      final Uint8List masterBytes = masterData.buffer.asUint8List(
        masterData.offsetInBytes,
        masterData.lengthInBytes,
      );

      final int totalPixels = testImage.width * testImage.height;
      var noisyPixels = 0;
      var differingPixels = 0;
      for (var offset = 0; offset < testBytes.length; offset += 4) {
        if (testBytes[offset] == masterBytes[offset] &&
            testBytes[offset + 1] == masterBytes[offset + 1] &&
            testBytes[offset + 2] == masterBytes[offset + 2] &&
            testBytes[offset + 3] == masterBytes[offset + 3]) {
          continue;
        }
        final int maxDelta = math.max(
          math.max(
            (testBytes[offset] - masterBytes[offset]).abs(),
            (testBytes[offset + 1] - masterBytes[offset + 1]).abs(),
          ),
          math.max(
            (testBytes[offset + 2] - masterBytes[offset + 2]).abs(),
            (testBytes[offset + 3] - masterBytes[offset + 3]).abs(),
          ),
        );
        if (maxDelta <= channelTolerance) {
          noisyPixels++;
        } else {
          differingPixels++;
        }
      }

      final double differingRatio = differingPixels / totalPixels;
      if (differingRatio <= maxDiffRatio) {
        return true;
      }

      final String fileName = golden.pathSegments.last;
      final String stem = fileName.contains('.')
          ? fileName.substring(0, fileName.lastIndexOf('.'))
          : fileName;
      final File failureFile = File.fromUri(
        basedir.resolve('failures/${stem}_testImage.png'),
      );
      await failureFile.parent.create(recursive: true);
      await failureFile.writeAsBytes(imageBytes, flush: true);

      throw FlutterError(
        'Golden "$golden" does not match: '
        '${(differingRatio * 100).toStringAsFixed(2)}% of pixels '
        '($differingPixels / $totalPixels) differ by more than '
        '$channelTolerance per channel; allowed '
        '${(maxDiffRatio * 100).toStringAsFixed(2)}% '
        '(${(noisyPixels / totalPixels * 100).toStringAsFixed(2)}% within '
        'anti-aliasing noise). '
        'Actual image saved to ${failureFile.path}. '
        'If the change is intentional, run: '
        'flutter test --update-goldens test/golden',
      );
    } finally {
      testImage.dispose();
      masterImage.dispose();
    }
  }
}
