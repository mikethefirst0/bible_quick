import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show BoxHeightStyle;

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const Key _displayKey = Key('input_display_text');
const Key _clearKey = Key('clear_input_button');
const Key _pasteKey = Key('paste_reference_button');
const Key _gridKey = Key('input_mode_toggle_button');

double _contrastRatio(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double lighter = math.max(la, lb);
  final double darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  late List<Book> books;

  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  Map<String, ThemeData> themes() => <String, ThemeData>{
    'goldLight': AppTheme.goldLightTheme(),
    'goldDark': AppTheme.goldDarkTheme(),
    'sepia': AppTheme.sepiaTheme(),
    'amoled': AppTheme.amoledTheme(),
    'light': AppTheme.lightTheme(),
    'dark': AppTheme.darkTheme(),
  };

  Future<void> pumpHome(
    WidgetTester tester, {
    ThemeData? theme,
    Size size = const Size(386, 835),
    double textScale = 1.0,
    bool withActions = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    if (textScale != 1.0) {
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
    }
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.goldLightTheme(),
        home: QuickInputScreen(
          books: books,
          onOpenReference: withActions ? (_) {} : null,
          onToggleBookGrid: withActions ? () {} : null,
        ),
      ),
    );
    await tester.pump();
    // Let the staggered entrance settle so geometry is measured at rest.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  Finder card() => find
      .ancestor(of: find.byKey(_displayKey), matching: find.byType(Card))
      .first;

  /// Largest effective font size among the paragraphs on the home screen,
  /// including styles inherited through [DefaultTextStyle].
  double largestRenderedFontSize(WidgetTester tester) {
    final Iterable<RenderParagraph> paragraphs = tester
        .renderObjectList<RenderParagraph>(
          find.descendant(
            of: find.byType(QuickInputScreen),
            matching: find.byType(RichText),
          ),
        );
    double largest = 0;
    for (final RenderParagraph paragraph in paragraphs) {
      final double? size = paragraph.text.style?.fontSize;
      if (size == null) continue;
      largest = math.max(largest, paragraph.textScaler.scale(size));
    }
    return largest;
  }

  double titleBaselineY(WidgetTester tester) {
    final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
      find.byKey(_displayKey),
    );
    final double baseline = paragraph.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    return paragraph.localToGlobal(Offset(0, baseline)).dy;
  }

  /// Line boxes of the title paragraph, one per laid-out line.
  List<TextBox> titleLineBoxes(WidgetTester tester) {
    final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
      find.byKey(_displayKey),
    );
    final int length = paragraph.text.toPlainText().length;
    return paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: length),
      boxHeightStyle: BoxHeightStyle.max,
    );
  }

  /// Vertical centre of the title's first line, in global coordinates.
  ///
  /// G3 centres the trailing actions on the title line instead of sitting them
  /// on its alphabetic baseline, which looked low next to the CJK-like glyph
  /// metrics of Cyrillic text.
  double titleFirstLineCenterY(WidgetTester tester) {
    final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
      find.byKey(_displayKey),
    );
    final TextBox first = titleLineBoxes(tester).first;
    final double localCenter = (first.top + first.bottom) / 2;
    return paragraph.localToGlobal(Offset(0, localCenter)).dy;
  }

  double iconCenterY(WidgetTester tester, Key buttonKey, IconData icon) {
    final Finder iconFinder = find.descendant(
      of: find.byKey(buttonKey),
      matching: find.byIcon(icon),
    );
    expect(iconFinder, findsOneWidget);
    return tester.getCenter(iconFinder).dy;
  }

  testWidgets('E2: placeholder is smaller than the home titles and muted', (
    tester,
  ) async {
    await pumpHome(tester);

    final theme = Theme.of(tester.element(find.byKey(_displayKey)));
    final placeholder = tester.widget<Text>(find.byKey(_displayKey));

    expect(placeholder.data, 'Код книги');
    expect(placeholder.style?.fontSize, theme.textTheme.titleMedium?.fontSize);
    expect(placeholder.style?.fontWeight, FontWeight.w500);
    expect(placeholder.style?.color, theme.colorScheme.onSurfaceVariant);

    // Keypad letters (titleLarge) are the home screen's largest text; the
    // placeholder must stay below them instead of competing for the hero role.
    final double placeholderSize = placeholder.style!.fontSize!;
    final double largestTextSize = largestRenderedFontSize(tester);
    expect(
      placeholderSize,
      lessThan(theme.textTheme.titleLarge!.fontSize!),
      reason: 'The placeholder must stay below the keypad letters',
    );
    expect(
      placeholderSize,
      lessThan(largestTextSize),
      reason: 'The placeholder must not be the largest text on the screen',
    );
  });

  testWidgets('E2: typed value is large, bold, tabular and accent-coloured', (
    tester,
  ) async {
    await pumpHome(tester);

    final theme = Theme.of(tester.element(find.byKey(_displayKey)));
    final placeholder = tester.widget<Text>(find.byKey(_displayKey));

    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('code_key_Ф')));
    await tester.pump();

    final value = tester.widget<Text>(find.byKey(_displayKey));
    expect(value.data!.toLowerCase(), 'матфея');
    expect(value.style?.fontSize, theme.textTheme.displaySmall?.fontSize);
    expect(value.style?.fontWeight, FontWeight.w700);
    expect(value.style?.color, theme.colorScheme.primary);
    expect(
      value.style!.fontSize!,
      greaterThan(placeholder.style!.fontSize!),
    );
    expect(
      value.style!.fontFeatures,
      contains(const FontFeature.tabularFigures()),
    );

    final double largestTextSize = largestRenderedFontSize(tester);
    expect(
      value.style!.fontSize!,
      largestTextSize,
      reason: 'The typed reference is the hero text of the screen',
    );
  });

  testWidgets('E2: accent value keeps 4.5:1 contrast on the raised card', (
    tester,
  ) async {
    for (final MapEntry<String, ThemeData> entry in themes().entries) {
      final ThemeData theme = entry.value;
      final AppSurfaces surfaces =
          theme.extension<AppSurfaces>() ?? AppSurfaces.fromScheme(theme.colorScheme);
      final double ratio = _contrastRatio(theme.colorScheme.primary, surfaces.raised);
      expect(
        ratio,
        greaterThanOrEqualTo(4.5),
        reason: '${entry.key}: primary on raised is $ratio',
      );
    }
  });

  testWidgets('G3: clipboard and grid icons centre on the title line', (
    tester,
  ) async {
    await pumpHome(tester);

    final double baseline = titleBaselineY(tester);
    final double lineCenter = titleFirstLineCenterY(tester);
    final double pasteCenter = iconCenterY(
      tester,
      _pasteKey,
      Icons.content_paste_go_rounded,
    );
    final double gridCenter = iconCenterY(
      tester,
      _gridKey,
      Icons.apps_rounded,
    );

    expect(pasteCenter, moreOrLessEquals(lineCenter, epsilon: 0.5));
    expect(gridCenter, moreOrLessEquals(lineCenter, epsilon: 0.5));
    // Centred, not riding the alphabetic baseline (which sat the icons low).
    expect((lineCenter - baseline).abs(), greaterThan(0.5));

    // The actions live on the title line, to the right of the placeholder.
    final Rect titleRect = tester.getRect(find.byKey(_displayKey));
    final Rect pasteRect = tester.getRect(find.byKey(_pasteKey));
    final Rect gridRect = tester.getRect(find.byKey(_gridKey));
    expect(pasteRect.left, greaterThanOrEqualTo(titleRect.right));
    expect(gridRect.left, greaterThanOrEqualTo(pasteRect.right));
    expect(pasteCenter, greaterThan(titleRect.top));
    expect(pasteCenter, lessThan(titleRect.bottom));

    // Touch targets stay at least 48 dp even though they ride the title row.
    expect(pasteRect.width, greaterThanOrEqualTo(48));
    expect(pasteRect.height, greaterThanOrEqualTo(48));
    expect(gridRect.width, greaterThanOrEqualTo(48));
    expect(gridRect.height, greaterThanOrEqualTo(48));
  });

  testWidgets('G3: clear icon replaces the idle actions and centres on the line', (
    tester,
  ) async {
    await pumpHome(tester);

    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('code_key_Ф')));
    await tester.pump();

    expect(find.byKey(_clearKey), findsOneWidget);
    expect(find.byKey(_pasteKey), findsNothing);
    expect(find.byKey(_gridKey), findsNothing);

    final double lineCenter = titleFirstLineCenterY(tester);
    final double clearCenter = iconCenterY(
      tester,
      _clearKey,
      Icons.close_rounded,
    );
    expect(clearCenter, moreOrLessEquals(lineCenter, epsilon: 0.5));
  });

  testWidgets('E2: hero card sits one level above the page surface', (
    tester,
  ) async {
    for (final MapEntry<String, ThemeData> entry in themes().entries) {
      final ThemeData theme = entry.value;
      final AppSurfaces surfaces =
          theme.extension<AppSurfaces>() ?? AppSurfaces.fromScheme(theme.colorScheme);

      await pumpHome(tester, theme: theme);
      final Card inputCard = tester.widget<Card>(card());

      expect(inputCard.color, surfaces.raised, reason: entry.key);
      expect(inputCard.elevation, AppElevation.raised, reason: entry.key);
      expect(
        inputCard.surfaceTintColor,
        AppPalette.transparent,
        reason: '${entry.key}: tonal surface must not be tinted by elevation',
      );
      expect(
        inputCard.color,
        isNot(surfaces.base),
        reason: '${entry.key}: the hero card lifts off the page',
      );
    }

    // AMOLED keeps its own raised tone (#121212), not the grey container tone.
    final ThemeData amoled = AppTheme.amoledTheme();
    final AppSurfaces amoledSurfaces = amoled.extension<AppSurfaces>()!;
    expect(amoledSurfaces.raised, AppPalette.amoledRaised);
    expect(
      amoledSurfaces.raised,
      isNot(amoled.colorScheme.surfaceContainerHighest),
    );
  });

  testWidgets('G3: 360 dp phone at 2x scale wraps the title under the icons', (
    tester,
  ) async {
    await pumpHome(tester, size: const Size(360, 640), textScale: 2.0);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('code_key_Ф')));
    await tester.pump();
    expect(tester.takeException(), isNull);

    final Rect titleRect = tester.getRect(find.byKey(_displayKey));
    final Rect cardRect = tester.getRect(card());
    expect(cardRect.width, lessThanOrEqualTo(360));
    expect(titleRect.height, greaterThan(0));

    // Even when the reference wraps, the clear action stays centred on the
    // first line instead of floating between the lines.
    expect(titleLineBoxes(tester).length, greaterThanOrEqualTo(2));
    final double lineCenter = titleFirstLineCenterY(tester);
    final double clearCenter = iconCenterY(
      tester,
      _clearKey,
      Icons.close_rounded,
    );
    expect(clearCenter, moreOrLessEquals(lineCenter, epsilon: 0.5));
  });

  testWidgets('E2: card without trailing actions keeps title padding', (
    tester,
  ) async {
    await pumpHome(tester, withActions: false);

    final Card inputCard = tester.widget<Card>(card());
    final AppSurfaces surfaces = AppSurfaces.of(
      tester.element(find.byKey(_displayKey)),
    );
    expect(inputCard.color, surfaces.raised);
    expect(find.byKey(_pasteKey), findsNothing);
    expect(find.byKey(_gridKey), findsNothing);

    final Rect cardRect = tester.getRect(card());
    final Rect titleRect = tester.getRect(find.byKey(_displayKey));
    expect(cardRect.right - titleRect.right, greaterThanOrEqualTo(AppSpacing.md));
    expect(tester.takeException(), isNull);
  });
}
