import 'package:bib_go/data/bible_database.dart';
import 'package:bib_go/data/bible_repository.dart';
import 'package:bib_go/domain/models/app_settings.dart';
import 'package:bib_go/ui/app_settings_notifier.dart';
import 'package:bib_go/ui/haptics.dart';
import 'package:bib_go/ui/settings_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    AppHaptics.enabled = true;
    AppHaptics.reset();
  });

  tearDown(() {
    AppHaptics.enabled = true;
    AppHaptics.reset();
    AppHaptics.clock = DateTime.now;
    AppHaptics.onFired = null;
  });

  Future<void> waitForStoredSettings(
    WidgetTester tester,
    BibleRepository repository,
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

  testWidgets(
    'haptics switch is on by default, persists off and silences AppHaptics',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final db = (await tester.runAsync(
        () => BibleDatabase.openInMemory(factory: databaseFactoryFfi),
      ))!;
      final repository = BibleRepository(db);
      final notifier = AppSettingsNotifier(repository);
      await tester.runAsync(() => notifier.load());

      expect(notifier.value.hapticsEnabled, isTrue);
      expect(AppHaptics.enabled, isTrue);

      var fired = 0;
      AppHaptics.onFired = (_) => fired++;

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const Key('open_settings_for_haptics'),
                  onPressed: () => showReaderSettingsSheet(context, notifier),
                  child: const Text('Настройки'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('open_settings_for_haptics')));
      await tester.pumpAndSettle();

      final switchFinder = find.byKey(const Key('settings_haptics_switch'));
      await tester.ensureVisible(switchFinder);
      await tester.pumpAndSettle();

      expect(find.text('Тактильный отклик'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(switchFinder).value, isTrue);
      expect(tester.takeException(), isNull, reason: 'no overflow at 360 dp');

      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      expect(notifier.value.hapticsEnabled, isFalse);
      expect(AppHaptics.enabled, isFalse);
      expect(tester.widget<SwitchListTile>(switchFinder).value, isFalse);

      AppHaptics.selection();
      expect(fired, 0, reason: 'disabled setting silences AppHaptics');

      await waitForStoredSettings(tester, repository, notifier);
      final storedOff = await tester.runAsync(() => repository.loadSettings());
      expect(storedOff?.hapticsEnabled, isFalse);

      await tester.tap(switchFinder);
      await tester.pumpAndSettle();

      expect(notifier.value.hapticsEnabled, isTrue);
      expect(AppHaptics.enabled, isTrue);
      expect(tester.widget<SwitchListTile>(switchFinder).value, isTrue);

      AppHaptics.selection();
      expect(fired, 1, reason: 'enabled setting resumes AppHaptics');

      await waitForStoredSettings(tester, repository, notifier);
      final storedOn = await tester.runAsync(() => repository.loadSettings());
      expect(storedOn?.hapticsEnabled, isTrue);

      await tester.pumpWidget(const SizedBox.shrink());
      notifier.dispose();
      await tester.runAsync(() => db.close());
    },
  );

  test('notifier load applies the saved haptics setting', () async {
    final db = await BibleDatabase.openInMemory(factory: databaseFactoryFfi);
    final repository = BibleRepository(db);
    await repository.saveSettings(const AppSettings(hapticsEnabled: false));

    final notifier = AppSettingsNotifier(repository);
    expect(AppHaptics.enabled, isTrue, reason: 'initial default is on');

    await notifier.load();
    expect(notifier.value.hapticsEnabled, isFalse);
    expect(AppHaptics.enabled, isFalse);
    expect(
      AppSettings.fromKeyValueMap(const <String, String>{}).hapticsEnabled,
      isTrue,
    );

    notifier.dispose();
    await db.close();
  });
}
