import 'dart:math' as math;

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/bible_translation.dart';
import 'package:bib_go/domain/models/book.dart';
import 'package:bib_go/domain/models/verse.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/extended_mode_notifier.dart';
import 'package:bib_go/ui/search_screen.dart';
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
  late List<Book> allBooks;

  setUp(() async {
    db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    repository = BibleRepository(db);
    await repository.loadBooksFromAssets();
    allBooks = await repository.getAllBooks();
    await db.transaction((txn) async {
      await txn.insert(
        BibleDatabase.versesTable,
        const Verse(
          bookId: 40,
          chapter: 6,
          verse: 31,
          text: 'Утренний свет наполняет комнату и делает страницу просторной.',
        ).toMap(),
      );
      await txn.insert(
        BibleDatabase.versesTable,
        const Verse(
          bookId: 43,
          chapter: 3,
          verse: 16,
          text: 'Свет в окне напоминает, что надежда остаётся в долгую ночь.',
        ).toMap(),
      );
    });
  });

  tearDown(() async {
    await db.close();
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 800);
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

  Future<void> pumpSearch(WidgetTester tester, {double textScale = 1.0}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.goldLightTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: SearchScreen(
          repository: repository,
          books: allBooks,
          debounceDuration: Duration.zero,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<AppSettingsNotifier> openSettings(
    WidgetTester tester, {
    double textScale = 1.0,
  }) async {
    final notifier = AppSettingsNotifier(repository);
    await tester.runAsync(() => notifier.load());
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.goldLightTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const Key('open_settings_for_g7'),
                onPressed: () => showReaderSettingsSheet(context, notifier),
                child: const Text('Настройки'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open_settings_for_g7')));
    await tester.pumpAndSettle();
    return notifier;
  }

  testWidgets('search uses the 16 dp gutter and clearer result hierarchy', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await pumpSearch(tester);

    final theme = AppTheme.goldLightTheme();
    final scheme = theme.colorScheme;
    final field = tester.widget<TextField>(
      find.byKey(const Key('search_input_field')),
    );
    expect(field.decoration?.hintStyle?.color, scheme.onSurfaceVariant);
    expect(
      _contrast(scheme.onSurfaceVariant, scheme.surfaceContainerHigh),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      tester.getRect(find.byKey(const Key('search_input_field'))).left,
      closeTo(AppSpacing.lg, 0.6),
    );
    expect(
      tester.getRect(find.byKey(const Key('search_filters_button'))).right,
      closeTo(360 - AppSpacing.lg, 0.6),
    );

    await tester.enterText(find.byKey(const Key('search_input_field')), 'свет');
    await flushFfiAndSettle(tester);

    final countText = find.text('Найдено стихов: 2');
    expect(countText, findsOneWidget);
    expect(tester.getRect(countText).left, closeTo(AppSpacing.lg, 0.6));
    expect(tester.widget<Text>(countText).style?.fontWeight, FontWeight.w600);

    final reference = find.text('Мф 6:31');
    expect(reference, findsOneWidget);
    final referenceText = tester.widget<Text>(reference);
    expect(referenceText.style?.color, scheme.primary);
    expect(referenceText.style?.fontWeight, FontWeight.w700);
    expect(
      _contrast(scheme.primary, scheme.surface),
      greaterThanOrEqualTo(4.5),
    );

    final hit = find.byKey(const Key('search_hit_40_6_31'));
    final chevron = find.descendant(
      of: hit,
      matching: find.byIcon(Icons.chevron_right_rounded),
    );
    expect(chevron, findsOneWidget);
    final chevronIcon = tester.widget<Icon>(chevron);
    expect(chevronIcon.size, 20);
    expect(chevronIcon.color, scheme.onSurfaceVariant);

    final dividers = tester.widgetList<Divider>(find.byType(Divider));
    expect(
      dividers.any(
        (d) => d.indent == AppSpacing.lg && d.endIndent == AppSpacing.lg,
      ),
      isTrue,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'secondary search filters open in a sheet and show active count',
    (tester) async {
      setPhoneViewport(tester);
      await pumpSearch(tester);
      expect(find.byTooltip('Фильтры поиска'), findsOneWidget);
      final initialBadge = tester.widget<Badge>(
        find.descendant(
          of: find.byKey(const Key('search_filters_button')),
          matching: find.byType(Badge),
        ),
      );
      expect(initialBadge.isLabelVisible, isFalse);

      await tester.tap(find.byKey(const Key('search_filters_button')));
      await tester.pumpAndSettle();
      expect(find.text('Фильтры поиска'), findsOneWidget);
      expect(find.byKey(const Key('search_word_forms_chip')), findsOneWidget);
      expect(
        find.byKey(const Key('search_scope_newTestament')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('search_filters_done')), findsOneWidget);
      expect(tester.takeException(), isNull);

      expect(
        tester
            .widget<FilterChip>(find.byKey(const Key('search_word_forms_chip')))
            .selected,
        isTrue,
      );
      await tester.tap(find.byKey(const Key('search_word_forms_chip')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilterChip>(find.byKey(const Key('search_word_forms_chip')))
            .selected,
        isFalse,
      );
      await tester.tap(find.byKey(const Key('search_scope_newTestament')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const Key('search_scope_newTestament')),
            )
            .selected,
        isTrue,
      );

      await tester.tap(find.byKey(const Key('search_filters_done')));
      await tester.pumpAndSettle();

      final button = find.byKey(const Key('search_filters_button'));
      expect(find.byTooltip('Фильтры поиска: выбрано 2'), findsOneWidget);
      final badge = tester.widget<Badge>(
        find.descendant(of: button, matching: find.byType(Badge)),
      );
      expect(badge.isLabelVisible, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('search and filter sheet stay overflow-free at text scale 2.0', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await pumpSearch(tester, textScale: 2.0);

    expect(tester.takeException(), isNull);
    final button = find.byKey(const Key('search_filters_button'));
    final buttonRect = tester.getRect(button);
    expect(buttonRect.width, greaterThanOrEqualTo(48));
    expect(buttonRect.height, greaterThanOrEqualTo(48));

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final done = find.byKey(const Key('search_filters_done'));
    await tester.ensureVisible(done);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings translation chips use compact names and import icon', (
    tester,
  ) async {
    setPhoneViewport(tester);
    await openSettings(tester);

    const labels = <String, String>{
      'synodal': 'Синодальный',
      'vostochniy': 'Восточный',
      'srp': 'Современный',
      'chuvash': 'Чувашская',
    };
    for (final entry in labels.entries) {
      final chip = find.byKey(Key('settings_translation_${entry.key}'));
      expect(chip, findsOneWidget);
      expect(
        find.descendant(of: chip, matching: find.text(entry.value)),
        findsOneWidget,
      );
    }
    expect(find.textContaining('импорт EPUB'), findsNothing);
    const importedOnFirstLaunch = <BibleTranslation>{
      BibleTranslation.synodal,
      BibleTranslation.nwt,
    };
    final expectedImportIcons = visibleTranslations()
        .where(
          (t) => t.requiresEpubImport && !importedOnFirstLaunch.contains(t),
        )
        .length;
    expect(
      find.byIcon(Icons.download_rounded),
      findsNWidgets(expectedImportIcons),
    );
    for (final translation in visibleTranslations()) {
      expect(
        find.byKey(Key('settings_translation_${translation.id}')),
        findsOneWidget,
      );
    }
    expect(
      find.descendant(
        of: find.byKey(const Key('settings_translation_synodal')),
        matching: find.byIcon(Icons.download_rounded),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('settings_translation_vostochniy')),
        matching: find.byIcon(Icons.download_rounded),
      ),
      findsOneWidget,
    );
    expect(find.byTooltip('Синодальный перевод'), findsOneWidget);
    expect(
      find.byTooltip('Восточный перевод · требуется импорт EPUB'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'settings section headers align with switches and use one style',
    (tester) async {
      setPhoneViewport(tester);
      await openSettings(tester);

      final theme = AppTheme.goldLightTheme();
      const headers = <String>[
        'Чтение',
        'Ввод',
        'Записи',
        'Оформление',
        'Для опытных',
      ];
      for (final header in headers) {
        final finder = find.text(header);
        expect(finder, findsOneWidget);
        final widget = tester.widget<Text>(finder);
        expect(widget.style?.fontSize, theme.textTheme.titleMedium?.fontSize);
        expect(widget.style?.fontWeight, FontWeight.w700);
        expect(widget.style?.color, theme.colorScheme.onSurface);
        expect(tester.getRect(finder).left, closeTo(AppSpacing.xl, 0.6));
      }

      final controlLabel = tester.widget<Text>(find.text('Размер шрифта'));
      expect(controlLabel.style?.fontWeight, isNot(FontWeight.w700));

      final switches = tester.widgetList<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(switches.length, 10);
      for (final tile in switches) {
        expect(tile.contentPadding, EdgeInsets.zero);
        expect(tile.subtitle, isNotNull);
      }

      final titleX = tester
          .getRect(find.text('Не гасить экран при чтении'))
          .left;
      expect(titleX, closeTo(AppSpacing.xl, 0.6));
      for (final title in <String>[
        'Тёплый фильтр',
        'Анимации блеска',
        'Вставлять текст стиха автоматически',
        'Ссылки на стихи в записях',
        'Автопереход после «:» (400 мс)',
        'Режим для левшей',
        'Тактильный отклик',
        'Выбор книги из списка',
        'Ввод по номеру книги',
      ]) {
        expect(tester.getRect(find.text(title)).left, closeTo(titleX, 0.6));
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'settings sheet stays overflow-free at 360 dp and text scale 2.0',
    (tester) async {
      setPhoneViewport(tester);
      await openSettings(tester, textScale: 2.0);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(
        find.byKey(const Key('settings_book_number_input_switch')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
