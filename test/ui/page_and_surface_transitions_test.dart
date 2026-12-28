import 'dart:io';

import 'package:bib_go/ui/app_page_transition.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/fast_page_route.dart';
import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/widgets/app_surface_motion.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _sendBackEvent(
  WidgetTester tester,
  String method, [
  Map<String, Object?>? arguments,
]) async {
  final ByteData message = const StandardMethodCodec().encodeMethodCall(
    MethodCall(method, arguments),
  );
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/backgesture',
    message,
    (ByteData? _) {},
  );
  await tester.pump();
}

Future<void> _pushPage(WidgetTester tester, GlobalKey<NavigatorState> key) async {
  key.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => const Scaffold(body: Center(child: Text('page'))),
    ),
  );
}

Future<void> _pumpApp(
  WidgetTester tester,
  GlobalKey<NavigatorState> key,
) async {
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: key,
      theme: AppTheme.lightTheme(),
      home: const Scaffold(body: Center(child: Text('home'))),
    ),
  );
}

Finder _pageFadeFinder(String text) => find.ancestor(
  of: find.text(text),
  matching: find.byKey(AppPageTransition.fadeKey),
);

Finder _pageSlideFinder(String text) => find.ancestor(
  of: find.text(text),
  matching: find.byKey(AppPageTransition.slideKey),
);

Opacity _pageFade(WidgetTester tester, String text) =>
    tester.widget<Opacity>(_pageFadeFinder(text));

Transform _pageSlide(WidgetTester tester, String text) =>
    tester.widget<Transform>(_pageSlideFinder(text));

double _dy(Transform transform) => transform.transform.entry(1, 3);
void main() {
  group('theme wiring', () {
    test('every AppTheme uses AppPageTransitionsBuilder on all platforms', () {
      final themes = <String, ThemeData>{
        'light': AppTheme.lightTheme(),
        'dark': AppTheme.darkTheme(),
        'amoled': AppTheme.amoledTheme(),
        'goldLight': AppTheme.goldLightTheme(),
        'goldDark': AppTheme.goldDarkTheme(),
        'silverLight': AppTheme.silverLightTheme(),
        'silverDark': AppTheme.silverDarkTheme(),
        'dynamic': AppTheme.fromDynamicScheme(
          ColorScheme.fromSeed(seedColor: Colors.teal),
        ),
      };
      for (final entry in themes.entries) {
        final builders = entry.value.pageTransitionsTheme.builders;
        for (final platform in TargetPlatform.values) {
          expect(
            builders[platform],
            isA<AppPageTransitionsBuilder>(),
            reason: '${entry.key} / $platform',
          );
        }
      }
      const builder = AppPageTransitionsBuilder();
      expect(builder.transitionDuration, AppMotion.pageTransitionDuration);
      expect(
        builder.reverseTransitionDuration,
        AppMotion.pageReverseTransitionDuration,
      );
      expect(AppPageTransitionsBuilder.slideUpDistance, 24);
    });

    test('FastPageRoute shares the app transition durations', () {
      final route = FastPageRoute<void>(builder: (_) => const SizedBox());
      expect(route.transitionDuration, AppMotion.pageTransitionDuration);
      expect(
        route.reverseTransitionDuration,
        AppMotion.pageReverseTransitionDuration,
      );
    });

    test('lib/ui uses AppMotion tokens and modal helpers only', () {
      final violations = <String>[];
      final dir = Directory('lib/ui');
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) {
          continue;
        }
        final path = entity.path.replaceAll('\\', '/');
        if (path.endsWith('lib/ui/motion.dart')) {
          continue;
        }
        final isModalHelpers = path.endsWith(
          'lib/ui/widgets/app_surface_motion.dart',
        );
        final lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.contains('Curves.')) {
            violations.add('$path:${i + 1}: ${line.trim()}');
          }
          if (!isModalHelpers &&
              (line.contains('showModalBottomSheet(') ||
                  line.contains('showDialog('))) {
            violations.add('$path:${i + 1}: ${line.trim()}');
          }
        }
      }
      expect(violations, isEmpty);
    });
  });

  group('page transitions', () {
    testWidgets('MaterialPageRoute fades in and slides up 24 dp', (
      tester,
    ) async {
      final key = GlobalKey<NavigatorState>();
      await _pumpApp(tester, key);

      await _pushPage(tester, key);
      await tester.pump();
      await tester.pump();
      expect(_pageFadeFinder('page'), findsOneWidget);
      expect(_pageSlideFinder('page'), findsOneWidget);
      expect(_pageFade(tester, 'page').opacity, 0.0);
      expect(
        _dy(_pageSlide(tester, 'page')),
        closeTo(AppPageTransitionsBuilder.slideUpDistance, 0.01),
      );

      await tester.pump(const Duration(milliseconds: 100));
      final midOpacity = _pageFade(tester, 'page').opacity;
      expect(midOpacity, greaterThan(0.0));
      expect(midOpacity, lessThan(1.0));
      final midDy = _dy(_pageSlide(tester, 'page'));
      expect(midDy, greaterThan(0.0));
      expect(midDy, lessThan(AppPageTransitionsBuilder.slideUpDistance));

      await tester.pumpAndSettle();
      expect(find.text('page'), findsOneWidget);
      expect(_pageFade(tester, 'page').opacity, 1.0);
      expect(_dy(_pageSlide(tester, 'page')), 0.0);

      key.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_pageFadeFinder('page'), findsOneWidget);
      expect(_pageSlideFinder('page'), findsOneWidget);
      expect(_pageFade(tester, 'page').opacity, lessThan(1.0));
      await tester.pumpAndSettle();
      expect(find.text('page'), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('FastPageRoute uses the shared AppPageTransition', (
      tester,
    ) async {
      final key = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: key, home: const Text('home')),
      );
      key.currentState!.push<void>(
        FastPageRoute<void>(builder: (_) => const Text('fast')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.ancestor(
          of: find.text('fast'),
          matching: find.byType(AppPageTransition),
        ),
        findsOneWidget,
      );
      expect(_pageFadeFinder('fast'), findsOneWidget);
      expect(_pageSlideFinder('fast'), findsOneWidget);
      expect(_pageFade(tester, 'fast').opacity, lessThan(1.0));
      await tester.pumpAndSettle();
      expect(_pageFade(tester, 'fast').opacity, 1.0);
      expect(_dy(_pageSlide(tester, 'fast')), 0.0);
      expect(find.text('fast'), findsOneWidget);
    });

    testWidgets('reduced motion turns the page transition into a fade', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final key = GlobalKey<NavigatorState>();
      await _pumpApp(tester, key);

      await _pushPage(tester, key);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3));
      expect(_pageFadeFinder('page'), findsOneWidget);
      expect(_dy(_pageSlide(tester, 'page')), 0.0);
      final opacity = _pageFade(tester, 'page').opacity;
      expect(opacity, greaterThan(0.0));
      expect(opacity, lessThan(1.0));

      await tester.pumpAndSettle();
      expect(_pageFade(tester, 'page').opacity, 1.0);
      expect(_dy(_pageSlide(tester, 'page')), 0.0);
      expect(find.text('page'), findsOneWidget);
    });

    testWidgets('predictive back drives the transition and pops on commit', (
      tester,
    ) async {
      final key = GlobalKey<NavigatorState>();
      await _pumpApp(tester, key);
      await _pushPage(tester, key);
      await tester.pumpAndSettle();
      expect(find.text('page'), findsOneWidget);

      await _sendBackEvent(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': <double>[5.0, 300.0],
        'progress': 0.0,
        'swipeEdge': 0,
      });
      // Finger at the edge: the page is still fully shown.
      expect(_dy(_pageSlide(tester, 'page')), 0.0);
      expect(_pageFade(tester, 'page').opacity, 1.0);

      await _sendBackEvent(
        tester,
        'updateBackGestureProgress',
        <String, Object?>{
          'touchOffset': <double>[140.0, 300.0],
          'progress': 0.65,
          'swipeEdge': 0,
        },
      );
      expect(find.text('page'), findsOneWidget);
      final midDy = _dy(_pageSlide(tester, 'page'));
      expect(midDy, greaterThan(0.0));
      expect(midDy, lessThan(AppPageTransitionsBuilder.slideUpDistance));
      final opacity = _pageFade(tester, 'page').opacity;
      expect(opacity, greaterThan(0.0));
      expect(opacity, lessThan(1.0));

      await _sendBackEvent(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      expect(find.text('page'), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('cancelled predictive back restores the page', (tester) async {
      final key = GlobalKey<NavigatorState>();
      await _pumpApp(tester, key);
      await _pushPage(tester, key);
      await tester.pumpAndSettle();

      await _sendBackEvent(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': <double>[5.0, 300.0],
        'progress': 0.0,
        'swipeEdge': 0,
      });
      await _sendBackEvent(
        tester,
        'updateBackGestureProgress',
        <String, Object?>{
          'touchOffset': <double>[90.0, 300.0],
          'progress': 0.7,
          'swipeEdge': 0,
        },
      );
      final midDy = _dy(_pageSlide(tester, 'page'));
      expect(midDy, greaterThan(0.0));
      expect(midDy, lessThan(AppPageTransitionsBuilder.slideUpDistance));

      await _sendBackEvent(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(find.text('page'), findsOneWidget);
      expect(_pageFade(tester, 'page').opacity, 1.0);
      expect(_dy(_pageSlide(tester, 'page')), 0.0);
    });
  });
  group('modal surfaces', () {
    testWidgets('AppSurfaceMotion scales from 0.96 and fades in', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Center(
            child: SizedBox(
              width: 300,
              height: 200,
              child: AppSurfaceMotion(
                child: ColoredBox(
                  key: Key('surface'),
                  color: Colors.amber,
                ),
              ),
            ),
          ),
        ),
      );
      final scaleFinder = find.byKey(AppSurfaceMotion.scaleKey);
      expect(scaleFinder, findsOneWidget);
      expect(
        tester.widget<Transform>(scaleFinder).transform.entry(0, 0),
        closeTo(AppSurfaceMotion.fromScale, 0.0001),
      );
      expect(
        tester.widget<Opacity>(find.byKey(AppSurfaceMotion.fadeKey)).opacity,
        0.0,
      );

      await tester.pump(const Duration(milliseconds: 100));
      final midScale = tester
          .widget<Transform>(scaleFinder)
          .transform
          .entry(0, 0);
      expect(midScale, greaterThan(AppSurfaceMotion.fromScale));
      expect(midScale, lessThan(1.0));
      final midOpacity = tester
          .widget<Opacity>(find.byKey(AppSurfaceMotion.fadeKey))
          .opacity;
      expect(midOpacity, greaterThan(0.0));
      expect(midOpacity, lessThan(1.0));

      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Transform>(find.byKey(AppSurfaceMotion.scaleKey))
            .transform
            .entry(0, 0),
        1.0,
      );
      expect(
        tester.widget<Opacity>(find.byKey(AppSurfaceMotion.fadeKey)).opacity,
        1.0,
      );
      expect(find.byKey(const Key('surface')), findsOneWidget);
    });

    testWidgets('AppSurfaceMotion fades only with reduced motion', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Center(
              child: SizedBox(
                width: 300,
                height: 200,
                child: AppSurfaceMotion(
                  child: ColoredBox(color: Colors.amber),
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        tester
            .widget<Transform>(find.byKey(AppSurfaceMotion.scaleKey))
            .transform
            .entry(0, 0),
        1.0,
      );
      expect(find.byKey(AppSurfaceMotion.fadeKey), findsOneWidget);
      await tester.pumpAndSettle();
      expect(
        tester.widget<Opacity>(find.byKey(AppSurfaceMotion.fadeKey)).opacity,
        1.0,
      );
    });

    testWidgets('showAppDialog scales and fades content, returns result', (
      tester,
    ) async {
      String? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const Key('open_dialog'),
                  onPressed: () async {
                    result = await showAppDialog<String>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        title: const Text('Dialog title'),
                        actions: <Widget>[
                          TextButton(
                            key: const Key('dialog_ok'),
                            onPressed: () =>
                                Navigator.of(dialogContext).pop('ok'),
                            child: const Text('OK'),
                          ),
                        ],
                      ),
                    );
                  },
                  child: const Text('Open dialog'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_dialog')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.byType(AppSurfaceMotion), findsOneWidget);
      final scaleFinder = find.byKey(AppSurfaceMotion.scaleKey);
      expect(scaleFinder, findsOneWidget);
      final scale = tester
          .widget<Transform>(scaleFinder)
          .transform
          .entry(0, 0);
      expect(scale, greaterThan(AppSurfaceMotion.fromScale));
      expect(scale, lessThan(1.0));
      final fade = tester
          .widget<Opacity>(find.byKey(AppSurfaceMotion.fadeKey))
          .opacity;
      expect(fade, greaterThan(0.0));
      expect(fade, lessThan(1.0));

      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Transform>(find.byKey(AppSurfaceMotion.scaleKey))
            .transform
            .entry(0, 0),
        1.0,
      );
      expect(
        tester.widget<Opacity>(find.byKey(AppSurfaceMotion.fadeKey)).opacity,
        1.0,
      );
      expect(find.text('Dialog title'), findsOneWidget);

      await tester.tap(find.byKey(const Key('dialog_ok')));
      await tester.pumpAndSettle();
      expect(result, 'ok');
      expect(find.text('Dialog title'), findsNothing);
    });

    testWidgets('showAppBottomSheet scales content and uses spatial timing', (
      tester,
    ) async {
      int? result;
      Duration? styleDuration;
      Duration? styleReverseDuration;
      Curve? styleCurve;
      Curve? styleReverseCurve;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const Key('open_sheet'),
                  onPressed: () async {
                    result = await showAppBottomSheet<int>(
                      context: context,
                      isScrollControlled: true,
                      showDragHandle: true,
                      builder: (sheetContext) {
                        final route =
                            ModalRoute.of(sheetContext)
                                as ModalBottomSheetRoute<int>;
                        styleDuration = route.sheetAnimationStyle?.duration;
                        styleReverseDuration =
                            route.sheetAnimationStyle?.reverseDuration;
                        styleCurve = route.sheetAnimationStyle?.curve;
                        styleReverseCurve =
                            route.sheetAnimationStyle?.reverseCurve;
                        return Padding(
                          padding: const EdgeInsets.all(24),
                          child: TextButton(
                            key: const Key('sheet_pick'),
                            onPressed: () =>
                                Navigator.of(sheetContext).pop(7),
                            child: const Text('Pick 7'),
                          ),
                        );
                      },
                    );
                  },
                  child: const Text('Open sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_sheet')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(AppSurfaceMotion), findsOneWidget);
      final scaleFinder = find.byKey(AppSurfaceMotion.scaleKey);
      expect(scaleFinder, findsOneWidget);
      final scale = tester
          .widget<Transform>(scaleFinder)
          .transform
          .entry(0, 0);
      expect(scale, greaterThan(AppSurfaceMotion.fromScale));
      expect(scale, lessThan(1.0));

      await tester.pumpAndSettle();
      expect(styleDuration, AppMotion.defaultSpatialDuration);
      expect(styleReverseDuration, AppMotion.fastSpatialDuration);
      expect(styleCurve, AppMotion.defaultSpatialCurve);
      expect(styleReverseCurve, AppMotion.fastSpatialCurve);
      expect(
        tester
            .widget<Transform>(find.byKey(AppSurfaceMotion.scaleKey))
            .transform
            .entry(0, 0),
        1.0,
      );
      expect(find.byKey(const Key('sheet_pick')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sheet_pick')));
      await tester.pumpAndSettle();
      expect(result, 7);
      expect(find.byKey(const Key('sheet_pick')), findsNothing);
    });

    testWidgets('reduced motion uses fade-only dialog and fast sheet timing', (
      tester,
    ) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      Duration? sheetDuration;
      Curve? sheetCurve;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    TextButton(
                      key: const Key('open_dialog'),
                      onPressed: () => showAppDialog<void>(
                        context: context,
                        builder: (_) => const AlertDialog(
                          title: Text('Reduced dialog'),
                        ),
                      ),
                      child: const Text('Open dialog'),
                    ),
                    TextButton(
                      key: const Key('open_sheet'),
                      onPressed: () => showAppBottomSheet<void>(
                        context: context,
                        builder: (sheetContext) {
                          final route =
                              ModalRoute.of(sheetContext)
                                  as ModalBottomSheetRoute<void>;
                          sheetDuration =
                              route.sheetAnimationStyle?.duration;
                          sheetCurve = route.sheetAnimationStyle?.curve;
                          return const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('Reduced sheet'),
                          );
                        },
                      ),
                      child: const Text('Open sheet'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_dialog')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2));
      expect(find.byType(AppSurfaceMotion), findsOneWidget);
      expect(
        tester
            .widget<Transform>(find.byKey(AppSurfaceMotion.scaleKey))
            .transform
            .entry(0, 0),
        1.0,
      );
      expect(find.byKey(AppSurfaceMotion.fadeKey), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Reduced dialog'), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Reduced dialog'), findsNothing);

      await tester.tap(find.byKey(const Key('open_sheet')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 2));
      expect(find.byKey(AppSurfaceMotion.scaleKey), findsOneWidget);
      expect(find.byKey(AppSurfaceMotion.fadeKey), findsOneWidget);
      await tester.pumpAndSettle();
      expect(sheetDuration, AppMotion.fastEffectsDuration);
      expect(sheetCurve, AppMotion.fastEffectsCurve);
      expect(find.text('Reduced sheet'), findsOneWidget);
    });
  });
}
