import 'dart:io';

import 'package:bib_go/ui/haptics.dart';
import 'package:bib_go/ui/widgets/number_grid_keypad.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> platformHaptics;
  late List<Object?> rawHaptics;
  late List<String> fired;

  setUp(() {
    platformHaptics = <String>[];
    rawHaptics = <Object?>[];
    fired = <String>[];
    var tick = DateTime(2026, 1, 1);
    AppHaptics.enabled = true;
    AppHaptics.reset();
    // Every clock read is one second later, so nothing is rate-limited unless
    // a test installs its own clock.
    AppHaptics.clock = () => tick = tick.add(const Duration(seconds: 1));
    AppHaptics.onFired = fired.add;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'HapticFeedback.vibrate') {
            // AppHaptics always sends an explicit HapticFeedbackType.*.
            // Material's InkWell long-press feedback sends no type (null);
            // it is not ours and is tracked separately so a test can prove
            // that `enableFeedback: false` suppressed it.
            final args = call.arguments;
            if (args is String) {
              platformHaptics.add(args);
            } else {
              rawHaptics.add(args);
            }
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    AppHaptics.enabled = true;
    AppHaptics.reset();
    AppHaptics.clock = DateTime.now;
    AppHaptics.onFired = null;
  });

  group('AppHaptics map', () {
    test('semantic methods map to the haptic table', () async {
      AppHaptics.selection();
      AppHaptics.tap();
      AppHaptics.confirm();
      AppHaptics.reject();
      AppHaptics.longPress();
      await pumpEventQueue();

      expect(fired, <String>[
        'selection',
        'tap',
        'confirm',
        'reject',
        'longPress',
      ]);
      expect(platformHaptics, <String>[
        'HapticFeedbackType.selectionClick',
        'HapticFeedbackType.lightImpact',
        'HapticFeedbackType.mediumImpact',
        'HapticFeedbackType.heavyImpact',
        'HapticFeedbackType.heavyImpact',
      ]);
    });

    test('rate limit is 50 ms', () {
      expect(AppHaptics.minInterval, const Duration(milliseconds: 50));
    });

    test(
      'drops a call that arrives less than 50 ms after the previous one',
      () async {
        var now = DateTime(2026, 1, 1, 12);
        AppHaptics.clock = () => now;

        AppHaptics.selection();
        now = now.add(const Duration(milliseconds: 49));
        AppHaptics.tap();
        expect(fired, <String>['selection'], reason: '49 ms is dropped');

        now = now.add(const Duration(milliseconds: 1));
        AppHaptics.confirm();
        expect(fired, <String>['selection', 'confirm'], reason: '50 ms fires');

        await pumpEventQueue();
        expect(platformHaptics, <String>[
          'HapticFeedbackType.selectionClick',
          'HapticFeedbackType.mediumImpact',
        ]);
      },
    );

    test('a dropped call does not extend the rate-limit window', () async {
      var now = DateTime(2026, 1, 1, 12);
      AppHaptics.clock = () => now;

      AppHaptics.selection();
      now = now.add(const Duration(milliseconds: 40));
      AppHaptics.tap(); // dropped
      now = now.add(const Duration(milliseconds: 10)); // 50 ms after selection
      AppHaptics.reject();
      expect(fired, <String>['selection', 'reject']);

      await pumpEventQueue();
      expect(platformHaptics, hasLength(2));
    });

    test('reset clears the rate-limit window', () {
      var now = DateTime(2026, 1, 1, 12);
      AppHaptics.clock = () => now;

      AppHaptics.selection();
      AppHaptics.tap();
      expect(fired, <String>['selection']);

      AppHaptics.reset();
      AppHaptics.tap();
      expect(fired, <String>['selection', 'tap']);
    });
  });

  group('AppHaptics.enabled', () {
    test('disabled flag drops every call', () async {
      AppHaptics.enabled = false;

      AppHaptics.selection();
      AppHaptics.tap();
      AppHaptics.confirm();
      AppHaptics.reject();
      AppHaptics.longPress();
      await pumpEventQueue();

      expect(fired, isEmpty);
      expect(platformHaptics, isEmpty);
    });

    test('re-enabling resumes calls', () async {
      AppHaptics.enabled = false;
      AppHaptics.selection();
      AppHaptics.enabled = true;
      AppHaptics.confirm();
      await pumpEventQueue();

      expect(fired, <String>['confirm']);
      expect(platformHaptics, <String>['HapticFeedbackType.mediumImpact']);
    });
  });

  group('AppHaptics in widgets', () {
    Widget keypad({
      required ValueChanged<int> onSelected,
      required ValueChanged<int> onLongPress,
      required VoidCallback onBack,
    }) {
      return MaterialApp(
        home: Scaffold(
          body: NumberGridKeypad(
            keyPrefix: 'haptics',
            title: 'Глава',
            itemLabel: 'Глава',
            count: 3,
            hue: Colors.blue,
            onSelected: onSelected,
            onLongPress: onLongPress,
            onBack: onBack,
            backTooltip: 'Назад',
          ),
        ),
      );
    }

    testWidgets('one haptic per press, long press and back on the keypad', (
      tester,
    ) async {
      var selected = -1;
      var longPressed = -1;
      var backed = 0;
      await tester.pumpWidget(
        keypad(
          onSelected: (n) => selected = n,
          onLongPress: (n) => longPressed = n,
          onBack: () => backed++,
        ),
      );

      // HapticPress fires on pointer-down, so one tap is exactly one
      // selection click and nothing more on release.
      await tester.tap(find.byKey(const Key('haptics_tile_2')));
      await tester.pump(const Duration(milliseconds: 1));
      expect(selected, 2);
      expect(fired, <String>[
        'selection',
      ], reason: 'exactly one haptic per tap');

      // Long press = selection on pointer-down + longPress when it commits.
      await tester.longPress(find.byKey(const Key('haptics_tile_3')));
      await tester.pump(const Duration(milliseconds: 1));
      expect(longPressed, 3);
      expect(fired, <String>['selection', 'selection', 'longPress']);

      await tester.tap(find.byKey(const Key('haptics_back')));
      await tester.pump(const Duration(milliseconds: 1));
      expect(backed, 1);
      expect(fired, <String>[
        'selection',
        'selection',
        'longPress',
        'selection',
      ]);
      expect(platformHaptics, <String>[
        'HapticFeedbackType.selectionClick',
        'HapticFeedbackType.selectionClick',
        'HapticFeedbackType.heavyImpact',
        'HapticFeedbackType.selectionClick',
      ]);
      // enableFeedback: false keeps Material from adding its own vibration.
      expect(rawHaptics, isEmpty);
    });

    testWidgets('disabled flag silences the keypad', (tester) async {
      AppHaptics.enabled = false;
      var selected = -1;
      await tester.pumpWidget(
        keypad(
          onSelected: (n) => selected = n,
          onLongPress: (_) {},
          onBack: () {},
        ),
      );

      await tester.tap(find.byKey(const Key('haptics_tile_1')));
      await tester.pump(const Duration(milliseconds: 1));

      expect(selected, 1);
      expect(fired, isEmpty);
      expect(platformHaptics, isEmpty);
    });
  });

  group('source guard', () {
    test('lib/ calls AppHaptics instead of HapticFeedback directly', () {
      final offenders = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) {
          continue;
        }
        final normalized = entity.path.replaceAll('\\', '/');
        if (normalized.endsWith('lib/ui/haptics.dart')) {
          continue;
        }
        if (entity.readAsStringSync().contains('HapticFeedback')) {
          offenders.add(normalized);
        }
      }
      expect(offenders, isEmpty);
    });

    test('HapticFeedback.vibrate() is never called', () {
      final offenders = File('lib/ui/haptics.dart')
          .readAsLinesSync()
          .where((line) {
            final trimmed = line.trimLeft();
            return !trimmed.startsWith('//') &&
                trimmed.contains('HapticFeedback.vibrate');
          })
          .toList();
      expect(offenders, isEmpty);
    });
  });
}
