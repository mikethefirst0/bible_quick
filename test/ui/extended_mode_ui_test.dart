import 'dart:io';

import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/books_csv_parser.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/extended_mode_notifier.dart';
import 'package:bib_go/ui/quick_input_screen.dart';
import 'package:bib_go/ui/settings_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  setUp(() {
    debugForceExtendedMode = false;
    extendedModeNotifier.value = false;
  });
  tearDown(() {
    debugForceExtendedMode = true;
    extendedModeNotifier.value = true;
  });

  testWidgets('15 taps on the Bible icon fire the secret gesture once', (
    WidgetTester tester,
  ) async {
    final books = parseBooksCsv(File('assets/books.csv').readAsStringSync());
    var fired = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: QuickInputScreen(books: books, onSecretGesture: () => fired++),
      ),
    );
    final icon = find.byKey(const Key('app_bible_icon'));
    for (var i = 0; i < 14; i++) {
      await tester.tap(icon);
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(fired, 0);
    await tester.tap(icon);
    await tester.pump();
    expect(fired, 1);
  });

  testWidgets(
    'settings hide New World Translation while locked and reset appearance',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = (await tester.runAsync(
        () => BibleDatabase.openInMemory(factory: databaseFactoryFfi),
      ))!;
      final notifier = AppSettingsNotifier(BibleRepository(db));
      await tester.runAsync(
        () => notifier.update(const AppSettings(fontSize: 28, lineHeight: 2.2)),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                key: const Key('open_sheet'),
                onPressed: () => showReaderSettingsSheet(context, notifier),
                child: const Text('Настройки'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('open_sheet')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('settings_translation_synodal')), findsOne);
      expect(find.byKey(const Key('settings_translation_nwt')), findsNothing);
      expect(
        find.byKey(const Key('settings_translation_nwt_en')),
        findsNothing,
      );
      expect(find.byKey(const Key('settings_theme_goldLight')), findsOne);
      expect(find.byKey(const Key('settings_theme_silverDark')), findsOne);

      await tester.tap(find.byKey(const Key('settings_font_size_reset')));
      await tester.pumpAndSettle();
      expect(notifier.value.fontSize, AppSettings.defaultFontSize);
      expect(notifier.value.lineHeight, 2.2);

      await tester.ensureVisible(
        find.byKey(const Key('settings_reset_appearance_button')),
      );
      await tester.tap(
        find.byKey(const Key('settings_reset_appearance_button')),
      );
      await tester.pumpAndSettle();
      expect(notifier.value.lineHeight, AppSettings.defaultLineHeight);
      expect(notifier.value.themeMode, AppSettings.defaultThemeMode);

      await tester.runAsync(db.close);
    },
  );
}
