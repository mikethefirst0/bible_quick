import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:bib_go/ui/app_theme.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

Map<String, ThemeData> _allThemes() {
  return <String, ThemeData>{
    'light': AppTheme.lightTheme(),
    'dark': AppTheme.darkTheme(),
    'amoled': AppTheme.amoledTheme(),
    'goldLight': AppTheme.goldLightTheme(),
    'goldDark': AppTheme.goldDarkTheme(),
    'sepia': AppTheme.sepiaTheme(),
    'linen': AppTheme.linenTheme(),
    'stone': AppTheme.stoneTheme(),
    'nightInk': AppTheme.nightInkTheme(),
    'forest': AppTheme.forestTheme(),
    'silverLight': AppTheme.silverLightTheme(),
    'silverDark': AppTheme.silverDarkTheme(),
  };
}

/// Replaces comments with spaces while keeping newlines so line numbers stay
/// stable. String literals are kept so hardcoded colors inside them still show.
String _stripComments(String src) {
  final out = StringBuffer();
  var i = 0;
  final n = src.length;
  while (i < n) {
    final ch = src[i];
    final next = i + 1 < n ? src[i + 1] : '';
    if (ch == '/' && next == '/') {
      while (i < n && src[i] != '\n') {
        out.write(' ');
        i++;
      }
      continue;
    }
    if (ch == '/' && next == '*') {
      out.write('  ');
      i += 2;
      while (i < n && !(src[i] == '*' && i + 1 < n && src[i + 1] == '/')) {
        out.write(src[i] == '\n' ? '\n' : ' ');
        i++;
      }
      if (i < n) {
        out.write('  ');
        i += 2;
      }
      continue;
    }
    if (ch == "'" || ch == '"') {
      final triple = i + 2 < n && src[i + 1] == ch && src[i + 2] == ch;
      final quote = triple ? ch * 3 : ch;
      out.write(quote);
      i += quote.length;
      while (i < n) {
        if (src.startsWith(quote, i)) {
          out.write(quote);
          i += quote.length;
          break;
        }
        if (!triple && src[i] == '\\' && i + 1 < n) {
          out.write(src.substring(i, i + 2));
          i += 2;
          continue;
        }
        out.write(src[i]);
        i++;
      }
      continue;
    }
    out.write(ch);
    i++;
  }
  return out.toString();
}

void main() {
  group('D1 palette and tonal surfaces', () {
    test('light parchment theme uses the single ink accent', () {
      final scheme = AppTheme.goldLightTheme().colorScheme;
      expect(AppPalette.ink, const Color(0xFF7A2E1E));
      expect(scheme.primary, AppPalette.ink);
      expect(scheme.onPrimary, AppPalette.onInk);
      expect(scheme.primaryContainer, AppPalette.inkContainer);
      expect(scheme.onPrimaryContainer, AppPalette.onInkContainer);
      expect(scheme.surface, AppPalette.paperBase);
      expect(scheme.onSurface, AppPalette.paperText);
      expect(scheme.onSurfaceVariant, AppPalette.paperTextSecondary);
    });

    test('dark umber theme uses the warm ink accent', () {
      final scheme = AppTheme.goldDarkTheme().colorScheme;
      expect(AppPalette.inkDark, const Color(0xFFE7A392));
      expect(scheme.primary, AppPalette.inkDark);
      expect(scheme.onPrimary, AppPalette.onInkDark);
      expect(scheme.primaryContainer, AppPalette.inkContainerDark);
      expect(scheme.onPrimaryContainer, AppPalette.onInkContainerDark);
      expect(scheme.surface, AppPalette.umberBase);
      expect(scheme.onSurface, AppPalette.umberText);
      expect(scheme.onSurfaceVariant, AppPalette.umberTextSecondary);
    });

    test('every theme exposes three distinct tonal surface levels', () {
      final themes = _allThemes();
      for (final entry in themes.entries) {
        final surfaces = entry.value.extension<AppSurfaces>();
        expect(surfaces, isNotNull, reason: entry.key);
        expect(
          surfaces!.base,
          entry.value.colorScheme.surface,
          reason: entry.key,
        );
        expect(surfaces.raised, isNot(surfaces.base), reason: entry.key);
        expect(surfaces.control, isNot(surfaces.raised), reason: entry.key);
        expect(surfaces.control, isNot(surfaces.base), reason: entry.key);
        expect(
          entry.value.scaffoldBackgroundColor,
          surfaces.base,
          reason: entry.key,
        );
        expect(entry.value.cardTheme.color, surfaces.raised, reason: entry.key);
        expect(
          entry.value.inputDecorationTheme.fillColor,
          surfaces.control,
          reason: entry.key,
        );
      }
    });

    test('gold and AMOLED surfaces map to the named palette slots', () {
      final light = AppTheme.goldLightTheme().extension<AppSurfaces>()!;
      expect(light.base, AppPalette.paperBase);
      expect(light.raised, AppPalette.paperRaised);
      expect(light.control, AppPalette.paperControl);

      final dark = AppTheme.goldDarkTheme().extension<AppSurfaces>()!;
      expect(dark.base, AppPalette.umberBase);
      expect(dark.raised, AppPalette.umberRaised);
      expect(dark.control, AppPalette.umberControl);

      final amoled = AppTheme.amoledTheme().extension<AppSurfaces>()!;
      expect(amoled.base, AppPalette.amoledBlack);
      expect(amoled.raised, AppPalette.amoledRaised);
      expect(amoled.control, AppPalette.amoledControl);
    });

    test('AppSurfaces lerps between worlds and copies fields', () {
      const a = AppSurfaces(
        base: AppPalette.paperBase,
        raised: AppPalette.paperRaised,
        control: AppPalette.paperControl,
      );
      const b = AppSurfaces(
        base: AppPalette.umberBase,
        raised: AppPalette.umberRaised,
        control: AppPalette.umberControl,
      );
      expect(a.lerp(b, 0).base, a.base);
      expect(a.lerp(b, 1).control, b.control);
      final mid = a.lerp(b, 0.5);
      expect(mid.base, isNot(a.base));
      expect(
        a.copyWith(control: AppPalette.paperPanel).control,
        AppPalette.paperPanel,
      );
    });

    testWidgets('AppSurfaces.of reads the theme extension', (tester) async {
      late AppSurfaces resolved;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          home: Builder(
            builder: (context) {
              resolved = AppSurfaces.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(resolved.base, AppPalette.paperBase);
      expect(resolved.raised, AppPalette.paperRaised);
      expect(resolved.control, AppPalette.paperControl);
    });
  });

  group('D1 contrast >= 4.5', () {
    test('text and accent pairs meet AA on base, raised and control', () {
      final themes = _allThemes();
      themes['dynamic'] = AppTheme.fromDynamicScheme(
        ColorScheme.fromSeed(seedColor: const Color(0xFF3F51B5)),
      );
      for (final entry in themes.entries) {
        final scheme = entry.value.colorScheme;
        final surfaces = entry.value.extension<AppSurfaces>()!;
        final name = entry.key;
        final backgrounds = <String, Color>{
          'base': surfaces.base,
          'raised': surfaces.raised,
          'control': surfaces.control,
        };
        for (final bg in backgrounds.entries) {
          expect(
            _contrast(scheme.onSurface, bg.value),
            greaterThanOrEqualTo(4.5),
            reason: '$name onSurface on ${bg.key}',
          );
          expect(
            _contrast(scheme.onSurfaceVariant, bg.value),
            greaterThanOrEqualTo(4.5),
            reason: '$name onSurfaceVariant on ${bg.key}',
          );
          expect(
            _contrast(scheme.primary, bg.value),
            greaterThanOrEqualTo(4.5),
            reason: '$name primary on ${bg.key}',
          );
        }
        expect(
          _contrast(scheme.onPrimary, scheme.primary),
          greaterThanOrEqualTo(4.5),
          reason: '$name onPrimary',
        );
        expect(
          _contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
          greaterThanOrEqualTo(4.5),
          reason: '$name primaryContainer',
        );
        expect(
          _contrast(scheme.onSecondaryContainer, scheme.secondaryContainer),
          greaterThanOrEqualTo(4.5),
          reason: '$name secondaryContainer',
        );
        expect(
          _contrast(scheme.onTertiaryContainer, scheme.tertiaryContainer),
          greaterThanOrEqualTo(4.5),
          reason: '$name tertiaryContainer',
        );
        expect(
          _contrast(scheme.onError, scheme.error),
          greaterThanOrEqualTo(4.5),
          reason: '$name error',
        );
      }
    });

    test('highlight swatches stay legible under the selected check mark', () {
      for (final swatch in <Color>[
        AppPalette.highlightYellowSwatch,
        AppPalette.highlightGreenSwatch,
        AppPalette.highlightBlueSwatch,
        AppPalette.highlightPinkSwatch,
        AppPalette.highlightPurpleSwatch,
      ]) {
        final check = swatch.computeLuminance() > 0.45
            ? AppPalette.onLightMetal
            : AppPalette.white;
        expect(_contrast(check, swatch), greaterThanOrEqualTo(3.0));
      }
    });
  });

  group('D1 spacing and elevation scales', () {
    test('spacing scale is a strict 4/8 ladder', () {
      const steps = <double>[
        AppSpacing.xs,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.xxl,
        AppSpacing.xxxl,
      ];
      for (var i = 0; i < steps.length; i++) {
        expect(steps[i] % 4, 0, reason: 'step $i');
        if (i > 0) {
          expect(steps[i], greaterThan(steps[i - 1]), reason: 'step $i');
        }
      }
      expect(AppSpacing.xs, 4);
      expect(AppSpacing.sm, 8);
      expect(AppSpacing.page, const EdgeInsets.symmetric(horizontal: 16));
      expect(AppSpacing.card, const EdgeInsets.all(16));
      expect(AppSpacing.sheet, const EdgeInsets.fromLTRB(20, 4, 20, 24));
      expect(AppSpacing.reader(10), const EdgeInsets.fromLTRB(16, 8, 16, 18));
    });

    test('elevation scale is ordered and wired into the theme', () {
      expect(AppElevation.flat, 0);
      expect(AppElevation.raised, lessThan(AppElevation.overlay));
      expect(AppElevation.overlay, lessThan(AppElevation.modal));
      for (final entry in _allThemes().entries) {
        final theme = entry.value;
        expect(
          theme.appBarTheme.scrolledUnderElevation,
          AppElevation.flat,
          reason: entry.key,
        );
        expect(theme.cardTheme.elevation, AppElevation.flat, reason: entry.key);
        expect(
          theme.bottomSheetTheme.elevation,
          AppElevation.flat,
          reason: entry.key,
        );
        expect(
          theme.bottomSheetTheme.modalElevation,
          AppElevation.flat,
          reason: entry.key,
        );
        expect(
          theme.dialogTheme.elevation,
          AppElevation.modal,
          reason: entry.key,
        );
        expect(
          theme.snackBarTheme.elevation,
          AppElevation.raised,
          reason: entry.key,
        );
      }
    });
  });

  group('D1 source guard', () {
    test('no hardcoded colors or off-grid EdgeInsets in lib/ui', () {
      final dir = Directory('lib/ui');
      expect(dir.existsSync(), isTrue);
      final offenders = <String>[];
      final edgeRe = RegExp(r'EdgeInsets\.(all|only|symmetric|fromLTRB)\(');
      final numberRe = RegExp(r'(?<![\w.$])(\d+(?:\.\d+)?)(?![\w.])');
      final files = dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .where((f) => !f.path.endsWith('app_theme.dart'))
          .toList();
      expect(files, isNotEmpty);
      for (final file in files) {
        final code = _stripComments(file.readAsStringSync());
        final path = file.path.replaceAll('\\', '/');
        final lines = code.split('\n');
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.contains('Colors.') || line.contains('Color(0x')) {
            offenders.add('$path:${i + 1} hardcoded color');
          }
        }
        var from = 0;
        while (true) {
          final m = edgeRe.firstMatch(code.substring(from));
          if (m == null) {
            break;
          }
          final open = from + m.end - 1;
          var depth = 1;
          var i = open + 1;
          while (i < code.length && depth > 0) {
            final ch = code[i];
            if (ch == '(') {
              depth++;
            } else if (ch == ')') {
              depth--;
            }
            i++;
          }
          final inner = code.substring(open + 1, i - 1);
          for (final numMatch in numberRe.allMatches(inner)) {
            final value = double.parse(numMatch.group(0)!);
            if (value != 0) {
              final absPos = open + 1 + numMatch.start;
              final lineNo =
                  '\n'.allMatches(code.substring(0, absPos)).length + 1;
              offenders.add(
                '$path:$lineNo EdgeInsets literal ${numMatch.group(0)}',
              );
            }
          }
          from = i;
        }
      }
      expect(offenders, isEmpty, reason: offenders.join(', '));
    });
  });
}
