import 'dart:io';

import 'package:bib_go/data/app_updater.dart';
import 'package:bib_go/ui/about_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Windows runner must answer `appUpdateInfo` on the launcher channel so the
/// About screen can show the installed version there, as it does on Android.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.example.bible_quick/android_launcher');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  String readSource(String path) =>
      File(path).readAsStringSync().replaceAll('\r\n', '\n');

  group('Windows runner appUpdateInfo bridge', () {
    test('registers the shared channel and answers appUpdateInfo', () {
      final cpp = readSource('windows/runner/flutter_window.cpp');
      final header = readSource('windows/runner/flutter_window.h');

      expect(
        cpp,
        contains('"com.example.bible_quick/android_launcher"'),
        reason: 'channel name must match AppUpdater',
      );
      expect(cpp, contains('"appUpdateInfo"'));
      expect(cpp, contains('"versionName"'));
      expect(cpp, contains('"versionCode"'));
      expect(cpp, contains('"abis"'));
      expect(cpp, contains('"canInstall"'));
      expect(
        cpp,
        contains(
          'std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>',
        ),
      );
      expect(cpp, contains('&flutter::StandardMethodCodec::GetInstance()'));
      expect(
        cpp,
        contains('static_cast<int32_t>(FLUTTER_VERSION_BUILD)'),
        reason: 'versionCode comes from the build number',
      );
      expect(
        cpp,
        contains("version_name.find('+')"),
        reason: 'versionName must not keep the +build suffix',
      );
      expect(cpp, contains('result->NotImplemented();'));
      expect(
        cpp,
        contains('app_channel_->SetMethodCallHandler(nullptr);'),
        reason: 'handler must be dropped before the engine is destroyed',
      );
      expect(
        header,
        contains(
          'std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>',
        ),
      );
      expect(header, contains('app_channel_;'));
    });

    test('build version is compiled into the runner from pubspec', () {
      final cmake = readSource('windows/runner/CMakeLists.txt');

      expect(
        cmake,
        contains('PRIVATE "FLUTTER_VERSION=\\"\${FLUTTER_VERSION}\\""'),
      );
      expect(
        cmake,
        contains('PRIVATE "FLUTTER_VERSION_BUILD=\${FLUTTER_VERSION_BUILD}"'),
      );
    });

    test('Dart side reads versionName from the Windows payload', () async {
      String? invokedMethod;
      messenger.setMockMethodCallHandler(channel, (call) async {
        invokedMethod = call.method;
        if (call.method == 'appUpdateInfo') {
          return <String, Object?>{
            'versionName': '1.8.12',
            'versionCode': 39,
            'abis': <String>[],
            'canInstall': false,
          };
        }
        return null;
      });

      final version = await resolveAboutVersion(AppUpdater());

      expect(invokedMethod, 'appUpdateInfo');
      expect(version, '1.8.12');
    });
  });
}
