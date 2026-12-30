import 'dart:math' as math;

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/settings_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Database db;
  late BibleRepository repository;

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  void setViewport(WidgetTester tester, {Size size = const Size(360, 800)}) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<void> flushFfiAndSettle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> waitForStored(
    WidgetTester tester,
    AppSettingsNotifier notifier,
  ) async {
    for (var i = 0; i < 120; i++) {
      final stored = await tester.runAsync(() => repository.loadSettings());
      if (stored == notifier.value) {
        return;
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
    }
  }

  Future<AppSettingsNotifier> openSettings(
    WidgetTester tester, {
    double textScale = 1.0,
    ThemeData? theme,
  }) async {
    final notifier = AppSettingsNotifier(repository);
    addTearDown(notifier.dispose);
    await tester.runAsync(() => notifier.load());
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? AppTheme.goldLightTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const Key('open_settings_for_j5'),
                onPressed: () => showReaderSettingsSheet(context, notifier),
                child: const Text('Настройки'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_settings_for_j5')));
    await tester.pumpAndSettle();
    return notifier;
  }

  testWidgets('five sections appear in order and group their settings', (
    tester,
  ) async {
    setViewport(tester);
    await openSettings(tester);

    const sections = <String, List<String>>{
      'Чтение': <String>[
        'settings_translation_nwt',
        'settings_reader_theme_auto',
        'settings_font_size_slider',
        'settings_line_height_slider',
        'settings_reading_width_slider',
        'settings_font_serif',
        'settings_warm_filter_switch',
        'settings_wakelock_switch',
        'settings_home_verse_lastRead',
      ],
      'Ввод': <String>[
        'settings_auto_open_switch',
        'settings_left_handed_switch',
        'settings_haptics_switch',
      ],
      'Записи': <String>[
        'settings_auto_verse_text_switch',
        'settings_live_links_switch',
      ],
      'Оформление': <String>[
        'settings_palette_gold',
        'settings_brightness',
        'settings_shimmer_switch',
        'settings_reset_appearance_button',
      ],
      'Для опытных': <String>[
        'settings_book_grid_input_switch',
        'settings_book_number_input_switch',
      ],
    };

    final order = sections.keys.toList(growable: false);
    final headerTops = <String, double>{
      for (final section in order)
        section: tester.getRect(find.text(section)).top,
    };
    for (var i = 0; i < order.length; i++) {
      final section = order[i];
      final top = headerTops[section]!;
      if (i > 0) {
        expect(
          top,
          greaterThan(headerTops[order[i - 1]]!),
          reason: '$section comes after ${order[i - 1]}',
        );
      }
      final bottom = i + 1 < order.length
          ? headerTops[order[i + 1]]!
          : double.infinity;
      for (final key in sections[section]!) {
        final finder = find.byKey(Key(key));
        expect(finder, findsOneWidget, reason: '$key in $section');
        final rect = tester.getRect(finder);
        expect(rect.top, greaterThan(top), reason: '$key below $section');
        expect(
          rect.bottom,
          lessThan(bottom),
          reason: '$key above next section',
        );
      }
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('every setting has a one-line description', (tester) async {
    setViewport(tester);
    await openSettings(tester);

    final theme = AppTheme.goldLightTheme();
    const controlDescriptions = <String>[
      'settings_desc_translation',
      'settings_desc_reader_theme',
      'settings_desc_font_size',
      'settings_desc_line_height',
      'settings_desc_reading_width',
      'settings_desc_font_family',
      'settings_desc_home_verse',
      'settings_desc_theme',
      'settings_desc_reset_appearance',
    ];
    for (final key in controlDescriptions) {
      final finder = find.byKey(Key(key));
      expect(finder, findsOneWidget, reason: key);
      final textFinder = find.descendant(
        of: finder,
        matching: find.byType(Text),
      );
      expect(textFinder, findsOneWidget, reason: key);
      final text = tester.widget<Text>(textFinder);
      final value = text.data ?? '';
      expect(value.trim(), isNotEmpty, reason: key);
      expect(value.contains('\n'), isFalse, reason: '$key is one line');
      expect(
        text.style?.color,
        theme.colorScheme.onSurfaceVariant,
        reason: key,
      );
      expect(
        text.style?.fontSize,
        theme.textTheme.bodySmall?.fontSize,
        reason: key,
      );
    }

    final switches = tester
        .widgetList<SwitchListTile>(find.byType(SwitchListTile))
        .toList(growable: false);
    expect(switches, hasLength(10));
    for (final tile in switches) {
      final key =
          (tile.key as ValueKey<String>?)?.value ?? tile.title.toString();
      final subtitle = tile.subtitle;
      expect(subtitle, isNotNull, reason: '$key needs a description');
      expect(subtitle, isA<Text>(), reason: key);
      final description = (subtitle! as Text).data ?? '';
      expect(description.trim(), isNotEmpty, reason: key);
      expect(description.contains('\n'), isFalse, reason: '$key is one line');
      expect(tile.onChanged, isNotNull, reason: '$key is wired');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('one control from every section updates and persists', (
    tester,
  ) async {
    setViewport(tester);
    final notifier = await openSettings(tester);

    Future<void> toggle(String key) async {
      final finder = find.byKey(Key(key));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
      await flushFfiAndSettle(tester);
    }

    await toggle('settings_warm_filter_switch');
    expect(notifier.value.warmFilter, isTrue, reason: 'Чтение');

    await toggle('settings_auto_open_switch');
    expect(notifier.value.autoOpenVerse, isFalse, reason: 'Ввод');

    await toggle('settings_auto_verse_text_switch');
    expect(notifier.value.notebookAutoVerseText, isFalse, reason: 'Записи');

    await toggle('settings_shimmer_switch');
    expect(notifier.value.shimmerAnimations, isTrue, reason: 'Оформление');

    await toggle('settings_book_grid_input_switch');
    expect(notifier.value.bookGridInput, isTrue, reason: 'Для опытных');

    await waitForStored(tester, notifier);
    final stored = await tester.runAsync(() => repository.loadSettings());
    expect(stored?.warmFilter, isTrue);
    expect(stored?.autoOpenVerse, isFalse);
    expect(stored?.notebookAutoVerseText, isFalse);
    expect(stored?.shimmerAnimations, isTrue);
    expect(stored?.bookGridInput, isTrue);
    expect(stored, notifier.value);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark theme descriptions stay readable at 2x text scale', (
    tester,
  ) async {
    setViewport(tester);
    final theme = AppTheme.goldDarkTheme();
    await openSettings(tester, textScale: 2.0, theme: theme);

    final scheme = theme.colorScheme;
    expect(
      _contrast(scheme.onSurfaceVariant, scheme.surface),
      greaterThanOrEqualTo(4.5),
    );
    for (final key in <String>[
      'settings_desc_translation',
      'settings_desc_reader_theme',
      'settings_desc_font_size',
      'settings_desc_line_height',
      'settings_desc_reading_width',
      'settings_desc_font_family',
      'settings_desc_home_verse',
      'settings_desc_theme',
      'settings_desc_reset_appearance',
      'settings_book_number_input_switch',
    ]) {
      final finder = find.byKey(Key(key));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: key);
    }
  });
}
