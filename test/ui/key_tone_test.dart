import 'dart:io';
import 'dart:math' as math;

import 'package:bib_go/domain/book_code_search.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/input_controller.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/widgets/book_number_keypad.dart';
import 'package:bib_go/ui/widgets/key_style.dart';
import 'package:bib_go/ui/widgets/letter_keypad.dart';
import 'package:bib_go/ui/widgets/numeric_keypad.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// E4/G4: keyboard tone. Letter keys sit one quiet step above the page with
/// no outline, the quick-jump digits use the calm deeper tonal step (not the
/// old gilded fill), and backspace stays in the same tonal family with an
/// icon that clears 4.5:1 in every theme, both enabled and disabled.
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

void main() {
  late List<Book> books;

  setUpAll(() {
    books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
  });

  List<String> startLetters(InputController controller) {
    final allowed = controller.state.allowedCodeKeys;
    return <String>[
      for (final l in BookCodeSearch.extractBookCodeLetters(books))
        if (allowed.contains(l)) l,
    ];
  }

  Future<void> pumpHost(
    WidgetTester tester,
    Widget child, {
    ThemeData? theme,
    Size size = const Size(360, 800),
    double horizontalPadding = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.goldLightTheme(),
        home: Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
              child: child,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Rect rectOf(WidgetTester tester, String key) =>
      tester.getRect(find.byKey(Key(key)));

  FilledButton buttonOf(WidgetTester tester, String key) =>
      tester.widget<FilledButton>(find.byKey(Key(key)));

  Color? bgOf(FilledButton button, [Set<WidgetState> states = const {}]) =>
      button.style?.backgroundColor?.resolve(states);

  Color? fgOf(FilledButton button, [Set<WidgetState> states = const {}]) =>
      button.style?.foregroundColor?.resolve(states);

  BorderSide? sideOf(FilledButton button) =>
      button.style?.side?.resolve(const <WidgetState>{});

  group('E4 key tones', () {
    test('8 dp is the shared key gap token', () {
      expect(AppKeyStyle.gap, 8);
      expect(AppKeyStyle.gap, AppSpacing.sm);
    });

    for (final entry in _allThemes().entries) {
      test('${entry.key}: neutral, secondary and action tones stay legible', () {
        final scheme = entry.value.colorScheme;
        final surfaces = AppSurfaces.fromScheme(scheme);
        final dark = scheme.brightness == Brightness.dark;
        final name = entry.key;

        // Neutral keys (letters, numeric digits, `:`, `-`): one step lighter
        // than the page, using the raised surface level.
        final neutralBg = AppKeyStyle.neutralBackground(scheme);
        final neutralFg = AppKeyStyle.neutralForeground(scheme);
        // Light schemes lift keys to the lowest container, dark schemes to the
        // low container (the raised level).
        expect(
          neutralBg,
          dark ? surfaces.raised : scheme.surfaceContainerLowest,
          reason: name,
        );
        expect(
          neutralBg.computeLuminance(),
          greaterThan(surfaces.base.computeLuminance()),
          reason: '$name: keys are lighter than the page',
        );
        expect(
          _contrast(neutralBg, surfaces.base),
          lessThan(1.25),
          reason: '$name: only slightly lighter, so the keys stay quiet',
        );
        expect(neutralFg, scheme.onSurface);
        expect(_contrast(neutralFg, neutralBg), greaterThanOrEqualTo(4.5));

        // Secondary keys (quick-jump digits 1-3): the calm deeper step of the
        // tonal ladder instead of the old saturated gilded fill (G4).
        final secondaryBg = AppKeyStyle.secondaryBackground(scheme);
        final secondaryFg = AppKeyStyle.secondaryForeground(scheme);
        expect(secondaryBg, scheme.surfaceContainerHigh, reason: name);
        expect(secondaryBg, surfaces.control, reason: name);
        expect(secondaryFg, scheme.onSurface, reason: name);
        expect(_contrast(secondaryFg, secondaryBg), greaterThanOrEqualTo(4.5));
        expect(secondaryBg, isNot(neutralBg));
        expect(secondaryBg, isNot(scheme.primaryContainer));
        expect(secondaryBg, isNot(scheme.tertiaryContainer));
        final oldGilded = dark
            ? AppPalette.umberKeySecondary
            : AppPalette.paperKeySecondary;
        expect(secondaryBg, isNot(oldGilded));
        expect(
          HSVColor.fromColor(secondaryBg).saturation,
          lessThan(HSVColor.fromColor(oldGilded).saturation),
          reason: '$name: digits are a calmer tone than the old gilded fill',
        );
        expect(
          _contrast(secondaryBg, neutralBg),
          greaterThan(1.1),
          reason: '$name: digits read as a distinct secondary surface',
        );
        expect(
          _contrast(secondaryBg, surfaces.base),
          greaterThan(1.1),
          reason: '$name: digits separate from the page',
        );

        // Action (backspace): same tonal family as the typing keys. Enabled:
        // the deeper control step with an on-surface icon. Disabled: the
        // quiet neutral tone with an on-surface-variant icon. Both pairs clear
        // 4.5:1 in every theme (G4).
        final actionBg = AppKeyStyle.actionBackground(scheme);
        final actionFg = AppKeyStyle.actionForeground(scheme);
        expect(actionBg, surfaces.control, reason: name);
        expect(actionFg, scheme.onSurface, reason: name);
        expect(actionBg, isNot(scheme.primary), reason: name);
        expect(
          _contrast(actionFg, actionBg),
          greaterThanOrEqualTo(4.5),
          reason: '$name: backspace icon on its enabled fill',
        );
        final actionOffBg = AppKeyStyle.actionDisabledBackground(scheme);
        final actionOffFg = AppKeyStyle.actionDisabledForeground(scheme);
        expect(actionOffBg, neutralBg, reason: name);
        expect(actionOffFg, scheme.onSurfaceVariant, reason: name);
        expect(
          _contrast(actionOffFg, actionOffBg),
          greaterThanOrEqualTo(4.5),
          reason: '$name: disabled backspace icon stays readable',
        );
      });
    }
  });

  group('E4 keypad tone and gaps', () {
    Widget letterHost(InputController controller, List<String> letters) {
      return StatefulBuilder(
        builder: (context, setState) {
          final state = controller.state;
          return LetterKeypad(
            state: state,
            letters: letters,
            onCharPressed: (c) => setState(() => controller.inputCodeChar(c)),
            onBackspace: () => setState(controller.backspace),
            onClearAll: () => setState(controller.clear),
            onConfirmBook: state.canConfirmBook
                ? () => setState(controller.confirmBook)
                : null,
          );
        },
      );
    }

    testWidgets(
      'letter keypad: borderless tonal keys, calm digits, readable backspace',
      (tester) async {
        final controller = InputController(books);
        final letters = startLetters(controller);
        await pumpHost(
          tester,
          letterHost(controller, letters),
          horizontalPadding: 12,
        );
        final scheme = Theme.of(
          tester.element(find.byKey(const Key('code_key_А'))),
        ).colorScheme;
        final surfaces = AppSurfaces.fromScheme(scheme);

        final letter = buttonOf(tester, 'code_key_А');
        expect(bgOf(letter), surfaces.raised);
        expect(fgOf(letter), scheme.onSurface);
        expect(sideOf(letter), BorderSide.none);

        final digit = buttonOf(tester, 'code_key_1');
        expect(bgOf(digit), scheme.surfaceContainerHigh);
        expect(fgOf(digit), scheme.onSurface);
        expect(bgOf(digit), isNot(AppPalette.paperKeySecondary));
        expect(sideOf(digit), BorderSide.none);

        // Idle backspace: disabled in the neutral tonal family, icon legible.
        final idleBackspace = buttonOf(tester, 'code_backspace_key');
        expect(idleBackspace.onPressed, isNull);
        final idleBg = bgOf(
          idleBackspace,
          const <WidgetState>{WidgetState.disabled},
        );
        final idleFg = fgOf(
          idleBackspace,
          const <WidgetState>{WidgetState.disabled},
        );
        expect(idleBg, AppKeyStyle.neutralBackground(scheme));
        expect(idleFg, scheme.onSurfaceVariant);
        expect(_contrast(idleFg!, idleBg!), greaterThanOrEqualTo(4.5));
        expect(sideOf(idleBackspace), BorderSide.none);

        await tester.tap(find.byKey(const Key('code_key_М')));
        await tester.pump();
        final backspace = buttonOf(tester, 'code_backspace_key');
        expect(backspace.onPressed, isNotNull);
        expect(bgOf(backspace), scheme.surfaceContainerHigh);
        expect(fgOf(backspace), scheme.onSurface);
        expect(_contrast(fgOf(backspace)!, bgOf(backspace)!),
            greaterThanOrEqualTo(4.5));
        expect(sideOf(backspace), BorderSide.none);
        final icon = find.descendant(
          of: find.byKey(const Key('code_backspace_key')),
          matching: find.byIcon(Icons.backspace_rounded),
        );
        expect(icon, findsOneWidget);
        expect(tester.widget<Icon>(icon).size, 24);
      },
    );

    testWidgets('letter keypad digits follow the umber world in dark theme', (
      tester,
    ) async {
      final controller = InputController(books);
      final letters = startLetters(controller);
      await pumpHost(
        tester,
        letterHost(controller, letters),
        theme: AppTheme.goldDarkTheme(),
        horizontalPadding: 12,
      );
      final scheme = Theme.of(
        tester.element(find.byKey(const Key('code_key_1'))),
      ).colorScheme;
      expect(scheme.brightness, Brightness.dark);
      expect(bgOf(buttonOf(tester, 'code_key_1')), scheme.surfaceContainerHigh);
      expect(fgOf(buttonOf(tester, 'code_key_1')), scheme.onSurface);
      expect(
        bgOf(buttonOf(tester, 'code_key_1')),
        isNot(AppPalette.umberKeySecondary),
      );
      expect(
        bgOf(buttonOf(tester, 'code_key_А')),
        AppSurfaces.fromScheme(scheme).raised,
      );
      expect(sideOf(buttonOf(tester, 'code_key_1')), BorderSide.none);
      await tester.tap(find.byKey(const Key('code_key_М')));
      await tester.pump();
      final backspace = buttonOf(tester, 'code_backspace_key');
      expect(bgOf(backspace), scheme.surfaceContainerHigh);
      expect(fgOf(backspace), scheme.onSurface);
      expect(
        _contrast(fgOf(backspace)!, bgOf(backspace)!),
        greaterThanOrEqualTo(4.5),
      );
    });

    testWidgets('letter keypad keeps 8 dp gaps and 48 dp keys in 6 columns', (
      tester,
    ) async {
      final controller = InputController(books);
      final letters = startLetters(controller);
      await pumpHost(
        tester,
        letterHost(controller, letters),
        horizontalPadding: 12,
      );
      final first = rectOf(tester, 'code_key_${letters[0]}');
      final second = rectOf(tester, 'code_key_${letters[1]}');
      final nextRow = rectOf(tester, 'code_key_${letters[6]}');
      expect(first.width, greaterThanOrEqualTo(48));
      expect(first.height, 56);
      expect(second.left - first.right, closeTo(AppKeyStyle.gap, 0.01));
      expect(nextRow.top - first.bottom, closeTo(AppKeyStyle.gap, 0.01));

      // Last row: the digits and backspace share the same 8 dp rhythm.
      final three = rectOf(tester, 'code_key_3');
      final backspace = rectOf(tester, 'code_backspace_key');
      expect(backspace.left - three.right, closeTo(AppKeyStyle.gap, 0.01));
      expect(backspace.top - rectOf(tester, 'code_key_${letters[12]}').bottom,
          closeTo(AppKeyStyle.gap, 0.01));
    });

    testWidgets('letter keypad keeps 8 dp gaps and 48 dp keys in 5 columns', (
      tester,
    ) async {
      final controller = InputController(books);
      final letters = startLetters(controller);
      await pumpHost(
        tester,
        letterHost(controller, letters),
        size: const Size(320, 800),
        horizontalPadding: 12,
      );
      final first = rectOf(tester, 'code_key_${letters[0]}');
      final second = rectOf(tester, 'code_key_${letters[1]}');
      final nextRow = rectOf(tester, 'code_key_${letters[5]}');
      expect(first.width, greaterThanOrEqualTo(48));
      expect(second.left - first.right, closeTo(AppKeyStyle.gap, 0.01));
      expect(nextRow.top - first.bottom, closeTo(AppKeyStyle.gap, 0.01));
    });

    testWidgets('numeric keypad: neutral digits, ink backspace, 8 dp gaps', (
      tester,
    ) async {
      final controller = InputController(books);
      controller.inputCodeChar('М');
      controller.inputCodeChar('Ф');
      await pumpHost(
        tester,
        StatefulBuilder(
          builder: (context, setState) => NumericKeypad(
            state: controller.state,
            onDigitPressed: (d) => setState(() => controller.inputDigit(d)),
            onColonPressed: () => setState(controller.inputColon),
            onBackspace: () => setState(controller.backspace),
            onClearAll: () => setState(controller.clear),
            onSubmit: () {},
          ),
        ),
        horizontalPadding: 12,
      );
      final scheme = Theme.of(
        tester.element(find.byKey(const Key('num_key_1'))),
      ).colorScheme;
      final surfaces = AppSurfaces.fromScheme(scheme);

      final digit = buttonOf(tester, 'num_key_1');
      expect(bgOf(digit), surfaces.raised);
      expect(fgOf(digit), scheme.onSurface);
      expect(sideOf(digit), BorderSide.none);

      final one = rectOf(tester, 'num_key_1');
      final two = rectOf(tester, 'num_key_2');
      final four = rectOf(tester, 'num_key_4');
      expect(two.left - one.right, closeTo(AppKeyStyle.gap, 0.01));
      expect(four.top - one.bottom, closeTo(AppKeyStyle.gap, 0.01));
      final colon = rectOf(tester, 'num_colon_key');
      final zero = rectOf(tester, 'num_key_0');
      final backspaceRect = rectOf(tester, 'num_backspace_key');
      final open = rectOf(tester, 'num_open_key');
      expect(zero.left - colon.right, closeTo(AppKeyStyle.gap, 0.01));
      expect(backspaceRect.left - zero.right, closeTo(AppKeyStyle.gap, 0.01));
      expect(open.top - zero.bottom, closeTo(AppKeyStyle.gap, 0.01));

      final backspace = buttonOf(tester, 'num_backspace_key');
      expect(
        bgOf(backspace, const <WidgetState>{WidgetState.disabled}),
        AppKeyStyle.actionDisabledBackground(scheme),
      );
      expect(
        fgOf(backspace, const <WidgetState>{WidgetState.disabled}),
        AppKeyStyle.actionDisabledForeground(scheme),
      );
      await tester.tap(find.byKey(const Key('num_key_1')));
      await tester.pump();
      final enabled = buttonOf(tester, 'num_backspace_key');
      expect(enabled.onPressed, isNotNull);
      expect(bgOf(enabled), scheme.surfaceContainerHigh);
      expect(fgOf(enabled), scheme.onSurface);
      expect(
        _contrast(fgOf(enabled)!, bgOf(enabled)!),
        greaterThanOrEqualTo(4.5),
      );
      expect(sideOf(enabled), BorderSide.none);
      expect(
        find.descendant(
          of: find.byKey(const Key('num_backspace_key')),
          matching: find.byIcon(Icons.backspace_rounded),
        ),
        findsOneWidget,
      );
    });

    testWidgets('book number keypad: neutral digits, ink backspace, 8 dp gaps', (
      tester,
    ) async {
      final buffer = ValueNotifier<String>('');
      addTearDown(buffer.dispose);
      await pumpHost(
        tester,
        ValueListenableBuilder<String>(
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
        horizontalPadding: 12,
      );
      final scheme = Theme.of(
        tester.element(find.byKey(const Key('book_num_key_1'))),
      ).colorScheme;
      final surfaces = AppSurfaces.fromScheme(scheme);

      final digit = buttonOf(tester, 'book_num_key_1');
      expect(bgOf(digit), surfaces.raised);
      expect(fgOf(digit), scheme.onSurface);
      expect(sideOf(digit), BorderSide.none);

      final idleBackspace = buttonOf(tester, 'book_num_backspace');
      final idleBg = bgOf(
        idleBackspace,
        const <WidgetState>{WidgetState.disabled},
      );
      final idleFg = fgOf(
        idleBackspace,
        const <WidgetState>{WidgetState.disabled},
      );
      expect(idleBg, AppKeyStyle.neutralBackground(scheme));
      expect(idleFg, scheme.onSurfaceVariant);
      expect(_contrast(idleFg!, idleBg!), greaterThanOrEqualTo(4.5));

      final one = rectOf(tester, 'book_num_key_1');
      final two = rectOf(tester, 'book_num_key_2');
      final four = rectOf(tester, 'book_num_key_4');
      final seven = rectOf(tester, 'book_num_key_7');
      final zero = rectOf(tester, 'book_num_key_0');
      final backspaceRect = rectOf(tester, 'book_num_backspace');
      final confirm = rectOf(tester, 'book_num_confirm');
      expect(two.left - one.right, closeTo(AppKeyStyle.gap, 0.01));
      expect(four.top - one.bottom, closeTo(AppKeyStyle.gap, 0.01));
      expect(backspaceRect.top - seven.bottom, closeTo(AppKeyStyle.gap, 0.01));
      expect(zero.left - backspaceRect.right, closeTo(AppKeyStyle.gap, 0.01));
      expect(confirm.left - zero.right, closeTo(AppKeyStyle.gap, 0.01));

      await tester.tap(find.byKey(const Key('book_num_key_1')));
      await tester.pump();
      final backspace = buttonOf(tester, 'book_num_backspace');
      expect(backspace.onPressed, isNotNull);
      expect(bgOf(backspace), scheme.surfaceContainerHigh);
      expect(fgOf(backspace), scheme.onSurface);
      expect(
        _contrast(fgOf(backspace)!, bgOf(backspace)!),
        greaterThanOrEqualTo(4.5),
      );
      expect(sideOf(backspace), BorderSide.none);
      expect(
        find.descendant(
          of: find.byKey(const Key('book_num_backspace')),
          matching: find.byIcon(Icons.backspace_rounded),
        ),
        findsOneWidget,
      );
    });
  });
}
