import 'dart:io';
import 'dart:math' as math;

import 'package:bib_go/domain/book_code_search.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/widgets/book_number_keypad.dart';
import 'package:bib_go/ui/widgets/expressive_press.dart';
import 'package:bib_go/ui/widgets/key_style.dart';
import 'package:bib_go/ui/widgets/letter_keypad.dart';
import 'package:bib_go/ui/widgets/numeric_keypad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Hosts a keypad inside a real MaterialApp overlay and an overridable
/// MediaQuery, so the key preview bubble and reduced motion can be tested.
class _KeypadHost extends StatelessWidget {
  const _KeypadHost({required this.reduceMotion, required this.builder});

  final bool reduceMotion;
  final Widget Function(
    BuildContext context,
    void Function(VoidCallback) rebuild,
  ) builder;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            // Leaves room above the keys so the preview bubble fits without
            // being clamped to the top edge.
            padding: const EdgeInsets.only(top: 240),
            child: StatefulBuilder(
              builder: (context, setState) =>
                  builder(context, (fn) => setState(fn)),
            ),
          ),
        ),
      ),
    );
  }
}

void main() {
  late List<Book> books;

  double contrast(Color a, Color b) {
    final la = a.computeLuminance();
    final lb = b.computeLuminance();
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  void setViewport(
    WidgetTester tester,
    Size size, {
    double textScale = 1.0,
  }) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
  }

  Future<InputController> pumpLetterKeypad(
    WidgetTester tester, {
    Size size = const Size(360, 800),
    double textScale = 1.0,
    bool reduceMotion = false,
    bool withClearAll = true,
    ThemeData? theme,
  }) async {
    setViewport(tester, size, textScale: textScale);
    final controller = InputController(books);
    final startLetters = controller.state.allowedCodeKeys;
    final letters = <String>[
      for (final l in BookCodeSearch.extractBookCodeLetters(books))
        if (startLetters.contains(l)) l,
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.goldLightTheme(),
        home: _KeypadHost(
          reduceMotion: reduceMotion,
          builder: (context, rebuild) {
            final state = controller.state;
            return LetterKeypad(
              state: state,
              letters: letters,
              onCharPressed: (c) => rebuild(() => controller.inputCodeChar(c)),
              onBackspace: () => rebuild(controller.backspace),
              onClearAll: withClearAll
                  ? () => rebuild(controller.clear)
                  : null,
              onConfirmBook: state.canConfirmBook
                  ? () => rebuild(controller.confirmBook)
                  : null,
            );
          },
        ),
      ),
    );
    await tester.pump();
    return controller;
  }

  Future<InputController> pumpNumericKeypad(
    WidgetTester tester, {
    Size size = const Size(360, 900),
    double textScale = 1.0,
    bool reduceMotion = false,
    ThemeData? theme,
    VoidCallback? onSubmit,
  }) async {
    setViewport(tester, size, textScale: textScale);
    final controller = InputController(books);
    // «МФ» selects Матфея (28 chapters) and opens chapter entry: digits 1 and
    // 2 are enabled, «:» and OK are not until a chapter is typed.
    controller.inputCodeChar('М');
    controller.inputCodeChar('Ф');
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.goldLightTheme(),
        home: _KeypadHost(
          reduceMotion: reduceMotion,
          builder: (context, rebuild) => NumericKeypad(
            state: controller.state,
            onDigitPressed: (d) => rebuild(() => controller.inputDigit(d)),
            onColonPressed: () => rebuild(controller.inputColon),
            onBackspace: () => rebuild(controller.backspace),
            onClearAll: () => rebuild(controller.clear),
            onSubmit: onSubmit ?? () {},
          ),
        ),
      ),
    );
    await tester.pump();
    return controller;
  }

  Finder pressOf(Finder target) =>
      find.ancestor(of: target, matching: find.byType(ExpressivePress)).first;

  AnimatedScale scaleOf(WidgetTester tester, Finder target) {
    return tester.widget<AnimatedScale>(
      find
          .descendant(of: pressOf(target), matching: find.byType(AnimatedScale))
          .first,
    );
  }

  AnimatedOpacity toneOf(WidgetTester tester, Finder target) {
    return tester.widget<AnimatedOpacity>(
      find
          .descendant(
            of: pressOf(target),
            matching: find.byType(AnimatedOpacity),
          )
          .first,
    );
  }

  FilledButton buttonOf(WidgetTester tester, Key key) =>
      tester.widget<FilledButton>(find.byKey(key));

  Color? resolveBg(FilledButton button, Set<WidgetState> states) =>
      button.style?.backgroundColor?.resolve(states);

  Color? resolveFg(FilledButton button, Set<WidgetState> states) =>
      button.style?.foregroundColor?.resolve(states);

  Finder bubble() => find.byKey(const Key('key_preview_bubble'));

  testWidgets(
    'letter key press applies scale and tone, disabled keys stay still, '
    'reduced motion keeps only the tone fade',
    (tester) async {
      await pumpLetterKeypad(tester);
      final keyA = find.byKey(const Key('code_key_А'));
      expect(
        tester.widget<ExpressivePress>(pressOf(keyA)).pressedTone,
        isNotNull,
      );
      expect(scaleOf(tester, keyA).scale, 1);
      expect(toneOf(tester, keyA).opacity, 0);
      expect(toneOf(tester, keyA).duration, AppMotion.fastEffectsDuration);
      expect(toneOf(tester, keyA).curve, AppMotion.fastEffectsCurve);

      final gesture = await tester.startGesture(tester.getCenter(keyA));
      await tester.pump();
      expect(scaleOf(tester, keyA).scale, ExpressivePress.keyScale);
      expect(toneOf(tester, keyA).opacity, 1);
      await gesture.cancel();
      await tester.pump();
      expect(scaleOf(tester, keyA).scale, 1);
      expect(toneOf(tester, keyA).opacity, 0);
      await tester.pump(AppMotion.fastSpatialDuration);

      // Idle backspace is disabled: no scale, no tone, no haptic.
      final backspace = find.byKey(const Key('code_backspace_key'));
      expect(tester.widget<ExpressivePress>(pressOf(backspace)).enabled, false);
      final disabled = await tester.startGesture(
        tester.getCenter(backspace),
      );
      await tester.pump();
      expect(scaleOf(tester, backspace).scale, 1);
      expect(toneOf(tester, backspace).opacity, 0);
      await disabled.up();
      await tester.pump();

      // Reduced motion drops the scale but keeps the short tone fade.
      await pumpLetterKeypad(tester, reduceMotion: true);
      final keyA2 = find.byKey(const Key('code_key_А'));
      final reduced = await tester.startGesture(tester.getCenter(keyA2));
      await tester.pump();
      expect(scaleOf(tester, keyA2).scale, 1);
      expect(toneOf(tester, keyA2).opacity, 1);
      expect(scaleOf(tester, keyA2).duration, AppMotion.fastEffectsDuration);
      expect(toneOf(tester, keyA2).duration, AppMotion.fastEffectsDuration);
      await reduced.cancel();
      await tester.pump();
      await tester.pump(AppMotion.fastEffectsDuration);
    },
  );

  testWidgets(
    'letter keypad digits 1-3 use the calm tonal step and tabular figures '
    'while letters stay neutral above the page',
    (tester) async {
      await pumpLetterKeypad(tester);
      final scheme = Theme.of(
        tester.element(find.byKey(const Key('code_key_1'))),
      ).colorScheme;
      final digit = buttonOf(tester, const Key('code_key_1'));
      final letter = buttonOf(tester, const Key('code_key_А'));

      expect(
        resolveBg(digit, <WidgetState>{}),
        scheme.surfaceContainerHigh,
      );
      expect(resolveFg(digit, <WidgetState>{}), scheme.onSurface);
      expect(
        resolveBg(digit, <WidgetState>{}),
        AppKeyStyle.secondaryBackground(scheme),
      );
      expect(
        resolveFg(digit, <WidgetState>{}),
        AppKeyStyle.secondaryForeground(scheme),
      );
      // The old saturated gilded fill must not come back on the keys.
      expect(resolveBg(digit, <WidgetState>{}), isNot(AppPalette.paperKeySecondary));
      expect(resolveBg(digit, <WidgetState>{}), isNot(scheme.primaryContainer));
      expect(resolveBg(digit, <WidgetState>{}), isNot(scheme.tertiaryContainer));
      expect(
        resolveBg(letter, <WidgetState>{}),
        AppSurfaces.fromScheme(scheme).raised,
      );
      expect(resolveFg(letter, <WidgetState>{}), scheme.onSurface);
      expect(
        resolveBg(digit, <WidgetState>{}),
        isNot(resolveBg(letter, <WidgetState>{})),
      );

      final digitStyle = digit.style!.textStyle!.resolve(<WidgetState>{})!;
      expect(digitStyle.fontFeatures, contains(const FontFeature.tabularFigures()));
      expect(digitStyle.fontWeight, FontWeight.w700);
      final letterStyle = letter.style!.textStyle!.resolve(<WidgetState>{})!;
      expect(letterStyle.fontFeatures ?? const <FontFeature>[], isEmpty);
      expect(letterStyle.fontWeight, FontWeight.w600);

      // No ripple on top of the scale and tone.
      for (final button in <FilledButton>[digit, letter]) {
        expect(button.style!.splashFactory, NoSplash.splashFactory);
        expect(
          button.style!.overlayColor!.resolve(<WidgetState>{
            WidgetState.pressed,
          }),
          AppPalette.transparent,
        );
      }
    },
  );

  testWidgets(
    'letter backspace stays in the tonal key family with a readable icon '
    'enabled or disabled',
    (tester) async {
      await pumpLetterKeypad(tester);
      final scheme = Theme.of(
        tester.element(find.byKey(const Key('code_backspace_key'))),
      ).colorScheme;
      final disabled = buttonOf(tester, const Key('code_backspace_key'));
      expect(disabled.onPressed, isNull);
      final offBg = resolveBg(disabled, <WidgetState>{WidgetState.disabled});
      final offFg = resolveFg(disabled, <WidgetState>{WidgetState.disabled});
      expect(offBg, AppKeyStyle.actionDisabledBackground(scheme));
      expect(offFg, AppKeyStyle.actionDisabledForeground(scheme));
      expect(offBg, AppKeyStyle.neutralBackground(scheme));
      expect(offFg, scheme.onSurfaceVariant);
      expect(contrast(offFg!, offBg!), greaterThanOrEqualTo(4.5));
      expect(offBg, isNot(AppKeyStyle.disabledBackground(scheme)));

      await tester.tap(find.byKey(const Key('code_key_М')));
      await tester.pump();
      final enabled = buttonOf(tester, const Key('code_backspace_key'));
      expect(enabled.onPressed, isNotNull);
      final onBg = resolveBg(enabled, <WidgetState>{});
      final onFg = resolveFg(enabled, <WidgetState>{});
      expect(onBg, AppKeyStyle.actionBackground(scheme));
      expect(onFg, AppKeyStyle.actionForeground(scheme));
      expect(onBg, scheme.surfaceContainerHigh);
      expect(onFg, scheme.onSurface);
      expect(contrast(onFg!, onBg!), greaterThanOrEqualTo(4.5));
      expect(onBg, isNot(scheme.primary));
    },
  );

  testWidgets(
    'numeric keypad keeps digits neutral, backspace in the tonal family, and '
    'OK as the metal action',
    (tester) async {
      final controller = await pumpNumericKeypad(tester);
      final scheme = Theme.of(
        tester.element(find.byKey(const Key('num_key_1'))),
      ).colorScheme;
      final digit = buttonOf(tester, const Key('num_key_1'));
      expect(
        resolveBg(digit, <WidgetState>{}),
        AppSurfaces.fromScheme(scheme).raised,
      );
      expect(resolveFg(digit, <WidgetState>{}), scheme.onSurface);
      expect(
        digit.style!.textStyle!.resolve(<WidgetState>{})!.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      expect(digit.style!.splashFactory, NoSplash.splashFactory);

      // «0» cannot start a chapter: disabled keys use the M3 disabled colors.
      final disabledDigit = buttonOf(tester, const Key('num_key_0'));
      expect(disabledDigit.onPressed, isNull);
      expect(
        resolveBg(disabledDigit, <WidgetState>{WidgetState.disabled}),
        AppKeyStyle.disabledBackground(scheme),
      );
      expect(
        resolveFg(disabledDigit, <WidgetState>{WidgetState.disabled}),
        AppKeyStyle.disabledForeground(scheme),
      );

      final backspace = buttonOf(tester, const Key('num_backspace_key'));
      final backspaceBg = resolveBg(backspace, <WidgetState>{});
      final backspaceFg = resolveFg(backspace, <WidgetState>{});
      expect(backspaceBg, scheme.surfaceContainerHigh);
      expect(backspaceFg, scheme.onSurface);
      expect(contrast(backspaceFg!, backspaceBg!), greaterThanOrEqualTo(4.5));
      expect(backspaceBg, isNot(scheme.primary));

      // OK is disabled until a chapter is typed, then wears the metal fill.
      expect(buttonOf(tester, const Key('num_open_key')).onPressed, isNull);
      await tester.tap(find.byKey(const Key('num_key_2')));
      await tester.pump();
      expect(controller.state.chapterInput, '2');
      final open = buttonOf(tester, const Key('num_open_key'));
      expect(open.onPressed, isNotNull);
      expect(
        open.style!.backgroundColor!.resolve(<WidgetState>{}),
        AppPalette.transparent,
      );
      expect(open.style!.splashFactory, NoSplash.splashFactory);
      final frame = find
          .ancestor(
            of: find.byKey(const Key('num_open_key')),
            matching: find.byType(AnimatedContainer),
          )
          .first;
      final decoration =
          tester.widget<AnimatedContainer>(frame).decoration as BoxDecoration?;
      expect(decoration?.gradient, isA<LinearGradient>());
    },
  );

  testWidgets('book number keypad shares neutral digits and tonal backspace', (
    tester,
  ) async {
    setViewport(tester, const Size(360, 800));
    final buffer = ValueNotifier<String>('');
    addTearDown(buffer.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.goldLightTheme(),
        home: Scaffold(
          body: ValueListenableBuilder<String>(
            valueListenable: buffer,
            builder: (context, value, _) => BookNumberKeypad(
              buffer: value,
              books: books,
              onDigit: (d) => buffer.value = '$value$d',
              onBackspace: () => buffer.value = value.isEmpty
                  ? ''
                  : value.substring(0, value.length - 1),
              onConfirm: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final scheme = Theme.of(
      tester.element(find.byKey(const Key('book_num_key_1'))),
    ).colorScheme;
    final digit = buttonOf(tester, const Key('book_num_key_1'));
    expect(
      resolveBg(digit, <WidgetState>{}),
      AppSurfaces.fromScheme(scheme).raised,
    );
    expect(resolveFg(digit, <WidgetState>{}), scheme.onSurface);
    expect(
      digit.style!.textStyle!.resolve(<WidgetState>{})!.fontFeatures,
      contains(const FontFeature.tabularFigures()),
    );

    final backspaceOff = buttonOf(tester, const Key('book_num_backspace'));
    expect(backspaceOff.onPressed, isNull);
    final offBg = resolveBg(
      backspaceOff,
      <WidgetState>{WidgetState.disabled},
    );
    final offFg = resolveFg(
      backspaceOff,
      <WidgetState>{WidgetState.disabled},
    );
    expect(offBg, AppKeyStyle.actionDisabledBackground(scheme));
    expect(offFg, AppKeyStyle.actionDisabledForeground(scheme));
    expect(contrast(offFg!, offBg!), greaterThanOrEqualTo(4.5));
    await tester.tap(find.byKey(const Key('book_num_key_1')));
    await tester.pump();
    final backspaceOn = buttonOf(tester, const Key('book_num_backspace'));
    expect(backspaceOn.onPressed, isNotNull);
    final onBg = resolveBg(backspaceOn, <WidgetState>{});
    final onFg = resolveFg(backspaceOn, <WidgetState>{});
    expect(onBg, scheme.surfaceContainerHigh);
    expect(onFg, scheme.onSurface);
    expect(contrast(onFg!, onBg!), greaterThanOrEqualTo(4.5));
  });

  testWidgets('holding a key shows a preview bubble and commits on release', (
    tester,
  ) async {
    final controller = await pumpLetterKeypad(tester);
    final key = find.byKey(const Key('code_key_М'));
    final keyRect = tester.getRect(key);

    final gesture = await tester.startGesture(keyRect.center);
    await tester.pump(
      AppMotion.keyPreviewDelay - const Duration(milliseconds: 50),
    );
    expect(bubble(), findsNothing, reason: 'preview waits for a short hold');

    await tester.pump(const Duration(milliseconds: 100));
    expect(bubble(), findsOneWidget);
    expect(
      find.descendant(of: bubble(), matching: find.text('М')),
      findsOneWidget,
    );
    expect(controller.state.bookCodePrefix, isEmpty);

    final bubbleRect = tester.getRect(bubble());
    expect(bubbleRect.bottom, lessThanOrEqualTo(keyRect.top));
    expect(bubbleRect.center.dx, closeTo(keyRect.center.dx, 1));
    expect(bubbleRect.height, 56);

    await gesture.up();
    await tester.pump();
    expect(bubble(), findsNothing);
    expect(controller.state.bookCodePrefix, 'М');
    await tester.pump(AppMotion.fastSpatialDuration);
  });

  testWidgets('backspace preview reads clear-all and long press clears all', (
    tester,
  ) async {
    final controller = await pumpLetterKeypad(tester);
    await tester.tap(find.byKey(const Key('code_key_М')));
    await tester.pump();
    expect(controller.state.bookCodePrefix, 'М');

    final backspace = find.byKey(const Key('code_backspace_key'));
    final gesture = await tester.startGesture(tester.getCenter(backspace));
    await tester.pump(
      AppMotion.keyPreviewDelay + const Duration(milliseconds: 20),
    );
    expect(bubble(), findsOneWidget);
    expect(
      find.descendant(of: bubble(), matching: find.text('Очистить всё')),
      findsOneWidget,
    );
    expect(controller.state.bookCodePrefix, 'М');

    // Keep holding: after 500 ms the long press clears everything, the key
    // becomes disabled and its preview disappears.
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump();
    expect(controller.state.bookCodePrefix, isEmpty);
    await gesture.up();
    await tester.pump();
    await tester.pump();
    expect(bubble(), findsNothing);
  });

  testWidgets('disabled keys never show a preview', (tester) async {
    await pumpLetterKeypad(tester);
    final backspace = find.byKey(const Key('code_backspace_key'));
    final gesture = await tester.startGesture(tester.getCenter(backspace));
    await tester.pump(
      AppMotion.keyPreviewDelay + const Duration(milliseconds: 100),
    );
    expect(bubble(), findsNothing);
    await gesture.up();
    await tester.pump();

    await pumpNumericKeypad(tester);
    final open = find.byKey(const Key('num_open_key'));
    final openGesture = await tester.startGesture(tester.getCenter(open));
    await tester.pump(
      AppMotion.keyPreviewDelay + const Duration(milliseconds: 100),
    );
    expect(bubble(), findsNothing);
    await openGesture.up();
    await tester.pump();
  });

  testWidgets('enabled OK key previews its label and submits on release', (
    tester,
  ) async {
    var submits = 0;
    await pumpNumericKeypad(tester, onSubmit: () => submits++);
    await tester.tap(find.byKey(const Key('num_key_2')));
    await tester.pump();
    final open = find.byKey(const Key('num_open_key'));
    final gesture = await tester.startGesture(tester.getCenter(open));
    await tester.pump(
      AppMotion.keyPreviewDelay + const Duration(milliseconds: 20),
    );
    expect(bubble(), findsOneWidget);
    expect(
      find.descendant(of: bubble(), matching: find.text('Открыть')),
      findsOneWidget,
    );
    expect(submits, 0);
    await gesture.up();
    await tester.pump();
    await tester.pump(AppMotion.fastSpatialDuration);
    expect(submits, 1);
    expect(bubble(), findsNothing);
  });

  testWidgets('every keypad key meets the 48 dp target at 320 and 360 dp', (
    tester,
  ) async {
    for (final size in const <Size>[Size(320, 700), Size(360, 800)]) {
      await pumpLetterKeypad(tester, size: size);
      final letterKeys = find.descendant(
        of: find.byType(LetterKeypad),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      );
      expect(letterKeys, findsWidgets);
      for (var i = 0; i < letterKeys.evaluate().length; i++) {
        final rect = tester.getRect(letterKeys.at(i));
        expect(rect.width, greaterThanOrEqualTo(48), reason: 'letter @ $size');
        expect(rect.height, greaterThanOrEqualTo(48), reason: 'letter @ $size');
      }

      await pumpNumericKeypad(tester, size: size);
      final numericKeys = find.descendant(
        of: find.byType(NumericKeypad),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      );
      expect(numericKeys, findsWidgets);
      for (var i = 0; i < numericKeys.evaluate().length; i++) {
        final rect = tester.getRect(numericKeys.at(i));
        expect(rect.width, greaterThanOrEqualTo(48), reason: 'numeric @ $size');
        expect(rect.height, greaterThanOrEqualTo(48), reason: 'numeric @ $size');
      }
    }
  });

  testWidgets('360 dp letter keypad renders at 2x text scale without overflow', (
    tester,
  ) async {
    await pumpLetterKeypad(
      tester,
      size: const Size(360, 640),
      textScale: 2.0,
    );
    expect(tester.takeException(), isNull);
    final keys = find.descendant(
      of: find.byType(LetterKeypad),
      matching: find.byWidgetPredicate((w) => w is FilledButton),
    );
    for (var i = 0; i < keys.evaluate().length; i++) {
      final rect = tester.getRect(keys.at(i));
      expect(rect.width, greaterThanOrEqualTo(48));
      expect(rect.height, 56);
    }
  });
}
