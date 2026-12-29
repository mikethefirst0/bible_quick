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

/// G4: keyboard polish. Keys are borderless tonal shapes on the surface
/// ladder; a soft shadow appears only while a key is pressed; the backspace
/// icon clears 4.5:1 in the same tonal family whether enabled or disabled;
/// and the quick-jump digits use a calmer tone than the old gilded fill.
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
    'silverLight': AppTheme.silverLightTheme(),
    'silverDark': AppTheme.silverDarkTheme(),
    'dynamic': AppTheme.fromDynamicScheme(
      ColorScheme.fromSeed(seedColor: const Color(0xFF3F51B5)),
    ),
  };
}

class _Host extends StatelessWidget {
  const _Host({required this.reduceMotion, required this.child});

  final bool reduceMotion;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: Scaffold(
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 160),
            child: child,
          ),
        ),
      ),
    );
  }
}

void main() {
  late List<Book> books;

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
    ThemeData? theme,
    bool reduceMotion = false,
    Size size = const Size(360, 800),
    double textScale = 1.0,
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
        home: _Host(
          reduceMotion: reduceMotion,
          child: StatefulBuilder(
            builder: (context, setState) {
              final state = controller.state;
              return LetterKeypad(
                state: state,
                letters: letters,
                onCharPressed: (c) =>
                    setState(() => controller.inputCodeChar(c)),
                onBackspace: () => setState(controller.backspace),
                onClearAll: () => setState(controller.clear),
                onConfirmBook: state.canConfirmBook
                    ? () => setState(controller.confirmBook)
                    : null,
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    return controller;
  }

  Future<InputController> pumpNumericKeypad(
    WidgetTester tester, {
    ThemeData? theme,
    Size size = const Size(360, 900),
    double textScale = 1.0,
  }) async {
    setViewport(tester, size, textScale: textScale);
    final controller = InputController(books);
    // «МФ» selects Матфея (28 chapters) and opens chapter entry.
    controller.inputCodeChar('М');
    controller.inputCodeChar('Ф');
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.goldLightTheme(),
        home: _Host(
          reduceMotion: false,
          child: StatefulBuilder(
            builder: (context, setState) => NumericKeypad(
              state: controller.state,
              onDigitPressed: (d) => setState(() => controller.inputDigit(d)),
              onColonPressed: () => setState(controller.inputColon),
              onBackspace: () => setState(controller.backspace),
              onClearAll: () => setState(controller.clear),
              onSubmit: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return controller;
  }

  Future<void> pumpBookNumberKeypad(
    WidgetTester tester, {
    ThemeData? theme,
    Size size = const Size(360, 800),
    double textScale = 1.0,
  }) async {
    setViewport(tester, size, textScale: textScale);
    final buffer = ValueNotifier<String>('');
    addTearDown(buffer.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.goldLightTheme(),
        home: _Host(
          reduceMotion: false,
          child: ValueListenableBuilder<String>(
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
  }

  Finder key(String value) => find.byKey(Key(value));

  FilledButton buttonOf(WidgetTester tester, String keyName) =>
      tester.widget<FilledButton>(key(keyName));

  Color? bgOf(FilledButton button, [Set<WidgetState> states = const {}]) =>
      button.style?.backgroundColor?.resolve(states);

  Color? fgOf(FilledButton button, [Set<WidgetState> states = const {}]) =>
      button.style?.foregroundColor?.resolve(states);

  BorderSide sideOf(FilledButton button, [Set<WidgetState> states = const {}]) =>
      button.style?.side?.resolve(states) ?? BorderSide.none;

  /// Shadow decoration painted behind the key by [ExpressivePress] (G4).
  BoxDecoration shadowDecoration(WidgetTester tester, Finder target) {
    final container = find
        .ancestor(of: target, matching: find.byType(AnimatedContainer))
        .first;
    return tester.widget<AnimatedContainer>(container).decoration
        as BoxDecoration;
  }

  List<BoxShadow> shadowOf(WidgetTester tester, Finder target) =>
      shadowDecoration(tester, target).boxShadow ?? const <BoxShadow>[];

  test('pressed shadow token is one subtle shadow in every theme', () {
    for (final entry in _allThemes().entries) {
      final shadow = AppKeyStyle.pressedShadow(entry.value.colorScheme);
      expect(shadow, hasLength(1), reason: entry.key);
      final single = shadow.single;
      expect(single.blurRadius, lessThanOrEqualTo(12), reason: entry.key);
      expect(single.offset.dx, 0, reason: entry.key);
      expect(single.offset.dy, greaterThan(0), reason: entry.key);
      expect(single.color.a, lessThanOrEqualTo(0.3), reason: entry.key);
    }
  });

  test('backspace tones stay in the key family and clear 4.5:1 everywhere', () {
    for (final entry in _allThemes().entries) {
      final scheme = entry.value.colorScheme;
      final surfaces = AppSurfaces.fromScheme(scheme);
      final name = entry.key;

      // Same tonal ladder as the typing keys, never the solid ink accent.
      expect(AppKeyStyle.actionBackground(scheme), surfaces.control, reason: name);
      expect(
        AppKeyStyle.actionDisabledBackground(scheme),
        AppKeyStyle.neutralBackground(scheme),
        reason: name,
      );
      expect(AppKeyStyle.actionBackground(scheme), isNot(scheme.primary));
      expect(
        AppKeyStyle.actionDisabledBackground(scheme),
        isNot(scheme.onSurface.withValues(alpha: 0.12)),
        reason: '$name: no grey overlay behind the idle icon',
      );

      // Enabled and disabled icon pairs both clear WCAG AA.
      expect(
        _contrast(
          AppKeyStyle.actionForeground(scheme),
          AppKeyStyle.actionBackground(scheme),
        ),
        greaterThanOrEqualTo(4.5),
        reason: '$name: enabled backspace icon',
      );
      expect(
        _contrast(
          AppKeyStyle.actionDisabledForeground(scheme),
          AppKeyStyle.actionDisabledBackground(scheme),
        ),
        greaterThanOrEqualTo(4.5),
        reason: '$name: disabled backspace icon',
      );
    }
  });

  test('quick-jump digits use a calmer tone than the old gilded fill', () {
    for (final entry in _allThemes().entries) {
      final scheme = entry.value.colorScheme;
      final name = entry.key;
      final dark = scheme.brightness == Brightness.dark;
      final oldGilded = dark
          ? AppPalette.umberKeySecondary
          : AppPalette.paperKeySecondary;
      final digitBg = AppKeyStyle.secondaryBackground(scheme);
      final digitFg = AppKeyStyle.secondaryForeground(scheme);

      expect(digitBg, scheme.surfaceContainerHigh, reason: name);
      expect(digitBg, isNot(oldGilded), reason: name);
      expect(
        HSVColor.fromColor(digitBg).saturation,
        lessThan(HSVColor.fromColor(oldGilded).saturation),
        reason: '$name: calmer than the saturated gilded fill',
      );
      expect(
        _contrast(digitBg, AppKeyStyle.neutralBackground(scheme)),
        greaterThan(1.1),
        reason: '$name: still distinct from letter keys',
      );
      expect(
        _contrast(digitFg, digitBg),
        greaterThanOrEqualTo(4.5),
        reason: name,
      );
    }
  });

  testWidgets('every keypad key is borderless in every state', (tester) async {
    void expectBorderless(Type keypad) {
      final buttons = tester
          .widgetList<FilledButton>(
            find.descendant(
              of: find.byType(keypad),
              matching: find.byWidgetPredicate((w) => w is FilledButton),
            ),
          )
          .toList();
      expect(buttons, isNotEmpty, reason: '$keypad');
      for (final button in buttons) {
        for (final states in <Set<WidgetState>>[
          const <WidgetState>{},
          const <WidgetState>{WidgetState.disabled},
          const <WidgetState>{WidgetState.pressed},
        ]) {
          expect(
            sideOf(button, states),
            BorderSide.none,
            reason: '$keypad $states',
          );
        }
      }
    }

    await pumpLetterKeypad(tester);
    expectBorderless(LetterKeypad);

    await pumpNumericKeypad(tester);
    expectBorderless(NumericKeypad);

    await pumpBookNumberKeypad(tester);
    expectBorderless(BookNumberKeypad);
  });

  testWidgets(
    'resting keys are flat; a press adds the soft shadow and it fades back, '
    'even under reduced motion, while disabled keys never show it',
    (tester) async {
      await pumpLetterKeypad(tester);
      final keyA = key('code_key_А');
      expect(shadowOf(tester, keyA), isEmpty, reason: 'flat at rest');

      var gesture = await tester.startGesture(tester.getCenter(keyA));
      await tester.pump();
      final pressed = shadowOf(tester, keyA);
      expect(pressed, hasLength(1));
      expect(pressed.single.blurRadius, lessThanOrEqualTo(12));
      expect(pressed.single.color.a, lessThanOrEqualTo(0.3));
      expect(
        tester
            .widget<AnimatedScale>(
              find
                  .descendant(
                    of: find
                        .ancestor(
                          of: keyA,
                          matching: find.byType(ExpressivePress),
                        )
                        .first,
                    matching: find.byType(AnimatedScale),
                  )
                  .first,
            )
            .scale,
        ExpressivePress.keyScale,
      );
      await gesture.cancel();
      await tester.pump();
      expect(shadowOf(tester, keyA), isEmpty, reason: 'shadow clears on up');
      await tester.pump(AppMotion.fastSpatialDuration);

      // Idle backspace is disabled: no shadow, no movement.
      final backspace = key('code_backspace_key');
      gesture = await tester.startGesture(tester.getCenter(backspace));
      await tester.pump();
      expect(shadowOf(tester, backspace), isEmpty);
      await gesture.cancel();
      await tester.pump();

      // Reduced motion drops the scale but still shows the shadow fade.
      await pumpLetterKeypad(tester, reduceMotion: true);
      gesture = await tester.startGesture(
        tester.getCenter(key('code_key_А')),
      );
      await tester.pump();
      expect(shadowOf(tester, key('code_key_А')), hasLength(1));
      await gesture.cancel();
      await tester.pump();
      await tester.pump(AppMotion.fastEffectsDuration);

      // Numeric and book-number digits get the same pressed shadow.
      await pumpNumericKeypad(tester);
      expect(shadowOf(tester, key('num_key_1')), isEmpty);
      gesture = await tester.startGesture(
        tester.getCenter(key('num_key_1')),
      );
      await tester.pump();
      expect(shadowOf(tester, key('num_key_1')), hasLength(1));
      await gesture.cancel();
      await tester.pump();
      expect(shadowOf(tester, key('num_key_1')), isEmpty);

      await pumpBookNumberKeypad(tester);
      expect(shadowOf(tester, key('book_num_key_1')), isEmpty);
      gesture = await tester.startGesture(
        tester.getCenter(key('book_num_key_1')),
      );
      await tester.pump();
      expect(shadowOf(tester, key('book_num_key_1')), hasLength(1));
      await gesture.cancel();
      await tester.pump();
    },
  );

  testWidgets(
    'backspace icon clears 4.5:1 on every keypad and theme, enabled or '
    'disabled, in the key tonal family',
    (tester) async {
      Future<void> expectBackspace(
        String keyName, {
        required bool disabled,
        required ColorScheme scheme,
      }) async {
        final button = buttonOf(tester, keyName);
        final Set<WidgetState> states = disabled
            ? const <WidgetState>{WidgetState.disabled}
            : const <WidgetState>{};
        final bg = bgOf(button, states)!;
        final fg = fgOf(button, states)!;
        expect(
          _contrast(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: '$keyName disabled=$disabled',
        );
        expect(bg, isNot(scheme.primary), reason: keyName);
        final surfaces = AppSurfaces.fromScheme(scheme);
        expect(
          bg,
          anyOf(
            AppKeyStyle.neutralBackground(scheme),
            surfaces.control,
          ),
          reason: '$keyName sits on the tonal ladder',
        );
        expect(sideOf(button, states), BorderSide.none, reason: keyName);
        final icon = find.descendant(
          of: key(keyName),
          matching: find.byIcon(Icons.backspace_rounded),
        );
        expect(icon, findsOneWidget, reason: keyName);
        expect(tester.widget<Icon>(icon).size, 24, reason: keyName);
      }

      for (final entry in <String, ThemeData>{
        'goldLight': AppTheme.goldLightTheme(),
        'goldDark': AppTheme.goldDarkTheme(),
      }.entries) {
        // Letter keypad: idle → disabled, after typing → enabled.
        await pumpLetterKeypad(tester, theme: entry.value);
        var scheme = Theme.of(
          tester.element(key('code_backspace_key')),
        ).colorScheme;
        await expectBackspace(
          'code_backspace_key',
          disabled: true,
          scheme: scheme,
        );
        await tester.tap(key('code_key_М'));
        await tester.pump();
        await expectBackspace(
          'code_backspace_key',
          disabled: false,
          scheme: scheme,
        );

        // Numeric keypad: always enabled.
        await pumpNumericKeypad(tester, theme: entry.value);
        scheme = Theme.of(
          tester.element(key('num_backspace_key')),
        ).colorScheme;
        await expectBackspace(
          'num_backspace_key',
          disabled: false,
          scheme: scheme,
        );

        // Book number keypad: idle → disabled, after a digit → enabled.
        await pumpBookNumberKeypad(tester, theme: entry.value);
        scheme = Theme.of(
          tester.element(key('book_num_backspace')),
        ).colorScheme;
        await expectBackspace(
          'book_num_backspace',
          disabled: true,
          scheme: scheme,
        );
        await tester.tap(key('book_num_key_1'));
        await tester.pump();
        await expectBackspace(
          'book_num_backspace',
          disabled: false,
          scheme: scheme,
        );
      }
    },
  );

  testWidgets('letter keypad digits stay calmer than letters in dark theme', (
    tester,
  ) async {
    await pumpLetterKeypad(tester, theme: AppTheme.goldDarkTheme());
    final scheme = Theme.of(tester.element(key('code_key_1'))).colorScheme;
    final digit = buttonOf(tester, 'code_key_1');
    final letter = buttonOf(tester, 'code_key_А');
    final digitBg = bgOf(digit)!;
    final letterBg = bgOf(letter)!;

    expect(digitBg, scheme.surfaceContainerHigh);
    expect(digitBg, isNot(AppPalette.umberKeySecondary));
    expect(letterBg, AppSurfaces.fromScheme(scheme).raised);
    expect(
      HSVColor.fromColor(digitBg).saturation,
      lessThan(HSVColor.fromColor(AppPalette.umberKeySecondary).saturation),
    );
    expect(_contrast(digitBg, letterBg), greaterThan(1.1));
    expect(sideOf(digit), BorderSide.none);
    expect(sideOf(letter), BorderSide.none);
  });

  testWidgets('keypads render at 360 dp and text scale 2.0 without overflow', (
    tester,
  ) async {
    Future<void> expectNoOverflow(Type keypad) async {
      expect(tester.takeException(), isNull, reason: '$keypad');
      final keys = find.descendant(
        of: find.byType(keypad),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      );
      expect(keys, findsWidgets, reason: '$keypad');
      for (var i = 0; i < keys.evaluate().length; i++) {
        final rect = tester.getRect(keys.at(i));
        expect(rect.width, greaterThanOrEqualTo(48), reason: '$keypad');
        expect(rect.height, greaterThanOrEqualTo(48), reason: '$keypad');
      }
    }

    await pumpLetterKeypad(
      tester,
      size: const Size(360, 800),
      textScale: 2.0,
    );
    await expectNoOverflow(LetterKeypad);

    await pumpNumericKeypad(
      tester,
      size: const Size(360, 900),
      textScale: 2.0,
    );
    await expectNoOverflow(NumericKeypad);

    await pumpBookNumberKeypad(
      tester,
      size: const Size(360, 800),
      textScale: 2.0,
    );
    await expectNoOverflow(BookNumberKeypad);
  });
}
