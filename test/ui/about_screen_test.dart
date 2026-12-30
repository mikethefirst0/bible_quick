import 'package:bib_go/data/app_updater.dart';
import 'package:bib_go/ui/about_screen.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.example.bible_quick/android_launcher');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  void mockVersionInfo(Map<String, Object?>? payload) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'appUpdateInfo') {
        return payload;
      }
      return null;
    });
  }

  group('resolveAboutVersion', () {
    test('returns the installed version name from the platform bridge', () async {
      mockVersionInfo(<String, Object?>{
        'versionName': '1.8.12+39',
        'versionCode': 39,
      });

      final version = await resolveAboutVersion(AppUpdater());

      expect(version, '1.8.12+39');
    });

    test('returns empty when the bridge reports no version name', () async {
      mockVersionInfo(<String, Object?>{'versionCode': 39});

      final version = await resolveAboutVersion(AppUpdater());

      expect(version, isEmpty);
    });

    test('returns empty when the platform bridge is unavailable', () async {
      final version = await resolveAboutVersion(AppUpdater());

      expect(version, isEmpty);
    });
  });

  group('AboutScreen', () {
    testWidgets('shows the installed version and current sections', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: const AboutScreen(appVersion: '1.8.12+39'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('about_version_text')), findsOneWidget);
      expect(find.text('Версия 1.8.12+39'), findsOneWidget);
      expect(find.textContaining('Разделы:'), findsOneWidget);
      expect(find.textContaining('«Сокращения»'), findsOneWidget);
      expect(find.textContaining('Вкладки:'), findsNothing);
    });

    testWidgets('hides the version line when the version is unavailable', (
      tester,
    ) async {
      var reimported = false;
      await tester.pumpWidget(
        MaterialApp(
          home: AboutScreen(onReimportEpub: () => reimported = true),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('about_version_text')), findsNothing);
      expect(find.textContaining('Версия '), findsNothing);

      await tester.ensureVisible(
        find.byKey(const Key('about_reimport_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('about_reimport_button')));
      expect(reimported, isTrue);
    });

    testWidgets('fits a 360dp phone at text scale 2.0 without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.goldLightTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2.0),
            ),
            child: child!,
          ),
          home: const AboutScreen(appVersion: '1.8.12+39'),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('about_version_text')), findsOneWidget);
    });
  });
}
