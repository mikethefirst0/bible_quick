import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/widgets/empty_state_view.dart';
import 'package:bib_go/ui/widgets/metallic_shimmer.dart';
import 'package:bib_go/ui/widgets/reader_chrome.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    theme: AppTheme.lightTheme(),
    home: MediaQuery(
      data: const MediaQueryData(
        size: Size(360, 640),
        textScaler: TextScaler.linear(2),
      ),
      child: Scaffold(body: child),
    ),
  );
}

void _useNarrowViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('quiet chrome theme', () {
    test('uses the 4 dp radius scale', () {
      expect(AppRadii.small, 8);
      expect(AppRadii.medium, 12);
      expect(AppRadii.large, 16);
      expect(AppRadii.extraLarge, 20);
      expect(AppRadii.sheet, 28);
    });

    test('all themes keep flat app bars, tonal surfaces and one divider tone', () {
      final themes = <String, ThemeData>{
        'light': AppTheme.lightTheme(),
        'dark': AppTheme.darkTheme(),
        'amoled': AppTheme.amoledTheme(),
        'goldLight': AppTheme.goldLightTheme(),
        'goldDark': AppTheme.goldDarkTheme(),
        'silverLight': AppTheme.silverLightTheme(),
        'silverDark': AppTheme.silverDarkTheme(),
      };
      for (final entry in themes.entries) {
        final theme = entry.value;
        final scheme = theme.colorScheme;
        expect(theme.appBarTheme.scrolledUnderElevation, 0, reason: entry.key);
        expect(theme.appBarTheme.backgroundColor, isNotNull, reason: entry.key);
        expect(theme.cardTheme.elevation, 0, reason: entry.key);
        expect(theme.dividerTheme.color, scheme.outlineVariant, reason: entry.key);
        expect(
          theme.inputDecorationTheme.fillColor,
          scheme.surfaceContainerHigh,
          reason: entry.key,
        );

        final cardShape = theme.cardTheme.shape! as RoundedRectangleBorder;
        final cardRadius = cardShape.borderRadius as BorderRadius;
        expect(cardRadius.topLeft.x, AppRadii.large, reason: entry.key);
        expect(cardRadius.bottomRight.x, AppRadii.large, reason: entry.key);

        final chipShape = theme.chipTheme.shape! as RoundedRectangleBorder;
        final chipRadius = chipShape.borderRadius as BorderRadius;
        expect(chipRadius.topLeft.x, AppRadii.large, reason: entry.key);

        final sheetShape =
            theme.bottomSheetTheme.shape! as RoundedRectangleBorder;
        final sheetRadius = sheetShape.borderRadius as BorderRadius;
        expect(sheetRadius.topLeft.x, AppRadii.sheet, reason: entry.key);
        expect(sheetRadius.topRight.x, AppRadii.sheet, reason: entry.key);
        expect(sheetRadius.bottomLeft.x, 0, reason: entry.key);

        if (entry.key == 'amoled') {
          expect(theme.cardTheme.color, const Color(0xFF121212));
        } else {
          expect(
            theme.cardTheme.color,
            scheme.surfaceContainerLow,
            reason: entry.key,
          );
        }
      }
    });
  });

  group('quiet chrome widgets', () {
    testWidgets('reader header is normal case, neutral and fits 360 dp at 2x', (
      tester,
    ) async {
      _useNarrowViewport(tester);
      await tester.pumpWidget(
        _wrap(const ReaderLargeHeader(bookName: 'Бытие', chapter: 1)),
      );

      expect(find.byKey(const Key('reader_large_header')), findsOneWidget);
      expect(find.text('Бытие'), findsOneWidget);
      expect(find.text('БЫТИЕ'), findsNothing);
      final theme = Theme.of(
        tester.element(find.byKey(const Key('reader_large_header'))),
      );
      final bookText = tester.widget<Text>(find.text('Бытие'));
      expect(bookText.style?.color, theme.colorScheme.onSurfaceVariant);
      expect(bookText.style?.fontWeight, FontWeight.w600);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reader progress bar uses a 4 dp neutral track', (
      tester,
    ) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(ReaderProgressBar(controller: controller)),
      );

      final bar = tester.widget<SizedBox>(
        find.byKey(const Key('reader_progress_bar')),
      );
      expect(bar.height, 4);
      expect(
        ReaderProgressBar(controller: controller).preferredSize,
        const Size.fromHeight(4),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('empty state has a tonal circle without shimmer or halo', (
      tester,
    ) async {
      _useNarrowViewport(tester);
      await tester.pumpWidget(
        _wrap(
          const EmptyStateView(
            icon: Icons.search_off,
            title: 'Ничего не найдено',
            message: 'Попробуйте другую форму слова или уберите фильтр.',
          ),
        ),
      );

      expect(find.byType(MetallicShimmer), findsNothing);
      expect(find.byIcon(Icons.search_off), findsOneWidget);
      final theme = Theme.of(tester.element(find.byType(EmptyStateView)));
      final icon = tester.widget<Icon>(find.byIcon(Icons.search_off));
      expect(icon.color, theme.colorScheme.onSurfaceVariant);
      final circle = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(EmptyStateView),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = circle.decoration! as BoxDecoration;
      expect(decoration.gradient, isNull);
      expect(decoration.color, theme.colorScheme.surfaceContainerHigh);
      expect(decoration.shape, BoxShape.circle);
      expect(tester.takeException(), isNull);
    });
  });
}
