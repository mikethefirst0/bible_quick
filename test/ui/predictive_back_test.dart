import 'dart:io';

import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/app_page_transition.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Sends a predictive back platform message to the engine binding.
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

Future<void> _startGesture(WidgetTester tester, {double progress = 0.0}) =>
    _sendBackEvent(tester, 'startBackGesture', <String, Object?>{
      'touchOffset': <double>[5.0, 300.0],
      'progress': progress,
      'swipeEdge': 0,
    });

Future<void> _updateGesture(WidgetTester tester, {double progress = 0.65}) =>
    _sendBackEvent(
      tester,
      'updateBackGestureProgress',
      <String, Object?>{
        'touchOffset': <double>[140.0, 300.0],
        'progress': progress,
        'swipeEdge': 0,
      },
    );

Finder _fadeAncestorOf(Finder finder) => find.ancestor(
  of: finder,
  matching: find.byKey(AppPageTransition.fadeKey),
);

Finder _slideAncestorOf(Finder finder) => find.ancestor(
  of: finder,
  matching: find.byKey(AppPageTransition.slideKey),
);

double _pageOpacity(WidgetTester tester, Finder content) => tester
    .widget<Opacity>(_fadeAncestorOf(content).first)
    .opacity;

double _pageDy(WidgetTester tester, Finder content) => tester
    .widget<Transform>(_slideAncestorOf(content).first)
    .transform
    .entry(1, 3);

Future<GlobalKey<NavigatorState>> _pumpHome(WidgetTester tester) async {
  final key = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: key,
      theme: AppTheme.lightTheme(),
      home: const Scaffold(body: Center(child: Text('home'))),
    ),
  );
  return key;
}

Future<void> _pushScopedPage(
  WidgetTester tester,
  GlobalKey<NavigatorState> key, {
  required bool canPop,
  required List<bool> popResults,
}) async {
  key.currentState!.push(
    MaterialPageRoute<void>(
      builder: (_) => PopScope<Object?>(
        canPop: canPop,
        onPopInvokedWithResult: (didPop, _) => popResults.add(didPop),
        child: const Scaffold(body: Center(child: Text('guarded'))),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('predictive back opt-in', () {
    test('AndroidManifest enables the back invoked callback', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      final application = RegExp(
        r'<application\b[^>]*>',
        dotAll: true,
      ).firstMatch(manifest);
      expect(application, isNotNull);
      expect(
        application!.group(0),
        contains('android:enableOnBackInvokedCallback="true"'),
      );
    });

    test('lib uses PopScope and no deprecated WillPopScope', () {
      final buildContextUses = <String>[];
      final violations = <String>[];
      final dir = Directory('lib');
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) {
          continue;
        }
        final path = entity.path.replaceAll('\\', '/');
        final source = entity.readAsStringSync();
        if (source.contains('WillPopScope') || source.contains('onWillPop')) {
          violations.add(path);
        }
        if (source.contains('PopScope(')) {
          buildContextUses.add(path);
        }
      }
      expect(violations, isEmpty);
      expect(buildContextUses, contains('lib/ui/quick_input_screen.dart'));
      // The record editor now lives in its own widget and owns system back.
      expect(
        buildContextUses,
        contains('lib/ui/widgets/bible_record_editor.dart'),
      );
    });
  });

  group('theme wiring', () {
    test('every theme uses a PredictiveBackPageTransitionsBuilder on Android', () {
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
        final android =
            entry.value.pageTransitionsTheme.builders[TargetPlatform.android];
        expect(
          android,
          isA<PredictiveBackPageTransitionsBuilder>(),
          reason: entry.key,
        );
        expect(
          android,
          isA<AppPageTransitionsBuilder>(),
          reason: entry.key,
        );
        expect(
          android!.transitionDuration,
          AppMotion.pageTransitionDuration,
          reason: entry.key,
        );
        expect(
          android.reverseTransitionDuration,
          AppMotion.pageReverseTransitionDuration,
          reason: entry.key,
        );
      }
    });
  });

  group('PopScope and predictive back gestures', () {
    testWidgets(
      'PopScope(canPop: false) disables the preview and handles back without popping',
      (tester) async {
        final key = await _pumpHome(tester);
        final popResults = <bool>[];
        await _pushScopedPage(
          tester,
          key,
          canPop: false,
          popResults: popResults,
        );
        final page = find.text('guarded');

        await _startGesture(tester);
        await _updateGesture(tester);
        expect(_pageOpacity(tester, page), 1.0);
        expect(_pageDy(tester, page), 0.0);

        await _sendBackEvent(tester, 'commitBackGesture');
        await tester.pumpAndSettle();
        expect(popResults, <bool>[false]);
        expect(find.text('guarded'), findsOneWidget);
      },
    );

    testWidgets('PopScope(canPop: true) previews the gesture and pops on commit', (
      tester,
    ) async {
      final key = await _pumpHome(tester);
      final popResults = <bool>[];
      await _pushScopedPage(
        tester,
        key,
        canPop: true,
        popResults: popResults,
      );
      final page = find.text('guarded');

      await _startGesture(tester);
      expect(_pageOpacity(tester, page), 1.0);
      expect(_pageDy(tester, page), 0.0);

      await _updateGesture(tester);
      expect(find.text('guarded'), findsOneWidget);
      final midDy = _pageDy(tester, page);
      expect(midDy, greaterThan(0.0));
      expect(midDy, lessThan(AppPageTransitionsBuilder.slideUpDistance));
      final midOpacity = _pageOpacity(tester, page);
      expect(midOpacity, greaterThan(0.0));
      expect(midOpacity, lessThan(1.0));

      await _sendBackEvent(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
      expect(popResults, <bool>[true]);
      expect(find.text('guarded'), findsNothing);
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('system back button events do not drive the page transition', (
      tester,
    ) async {
      final key = await _pumpHome(tester);
      final popResults = <bool>[];
      await _pushScopedPage(tester, key, canPop: true, popResults: popResults);
      final page = find.text('guarded');

      // A button back event has no touch offset (Android reports [0, 0]).
      await _sendBackEvent(tester, 'startBackGesture', <String, Object?>{
        'touchOffset': <double>[0.0, 0.0],
        'progress': 0.0,
        'swipeEdge': 0,
      });
      expect(_pageOpacity(tester, page), 1.0);
      expect(_pageDy(tester, page), 0.0);

      await _sendBackEvent(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(find.text('guarded'), findsOneWidget);
      expect(popResults, isEmpty);
    });

    testWidgets(
      'QuickInputScreen grid back blocks predictive back until selection is cleared',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        final List<Book> books = parseBooksCsv(
          File('assets/books.csv').readAsStringSync(),
        );
        final key = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: key,
            theme: AppTheme.lightTheme(),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    key: const Key('open_grid'),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => QuickInputScreen(
                          books: books,
                          bookGridInput: true,
                          onOpenReference: (_) {},
                        ),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const Key('open_grid')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('book_grid_keypad')), findsOneWidget);

        // Picking a book makes the screen intercept back to return to books.
        await tester.tap(find.byKey(const Key('book_grid_tile_1')));
        await tester.pumpAndSettle();
        final chapterGrid = find.byKey(const Key('chapter_grid_keypad'));
        expect(chapterGrid, findsOneWidget);

        await _startGesture(tester);
        await _updateGesture(tester);
        expect(_pageOpacity(tester, chapterGrid), 1.0);
        expect(_pageDy(tester, chapterGrid), 0.0);

        // Commit is handled by PopScope: clears the selection, stays on screen.
        await _sendBackEvent(tester, 'commitBackGesture');
        await tester.pumpAndSettle();
        final bookGrid = find.byKey(const Key('book_grid_keypad'));
        expect(bookGrid, findsOneWidget);
        expect(find.byKey(const Key('chapter_grid_keypad')), findsNothing);
        expect(
          tester.widget<Text>(find.byKey(const Key('input_display_text'))).data,
          'Книга',
        );

        // With no selection the route pops with a predictive preview.
        await _startGesture(tester);
        await _updateGesture(tester);
        expect(_pageDy(tester, bookGrid), greaterThan(0.0));
        expect(_pageOpacity(tester, bookGrid), lessThan(1.0));

        await _sendBackEvent(tester, 'commitBackGesture');
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('book_grid_keypad')), findsNothing);
        expect(find.byKey(const Key('open_grid')), findsOneWidget);
      },
    );
  });
}
