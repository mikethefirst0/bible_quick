import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/widgets/expressive_press.dart';

/// Samples [curve] at [samples] evenly spaced points in the open interval
/// (0, 1).
Iterable<double> _sample(Curve curve, {int samples = 200}) sync* {
  for (var i = 1; i < samples; i++) {
    yield curve.transform(i / samples);
  }
}

void _expectPair(
  String name, {
  required Cubic curve,
  required Duration duration,
  required List<double> controlPoints,
  required int milliseconds,
}) {
  expect(
    <double>[curve.a, curve.b, curve.c, curve.d],
    controlPoints,
    reason: '$name curve control points',
  );
  expect(duration, Duration(milliseconds: milliseconds), reason: '$name duration');
}

void main() {
  group('AppMotion springs', () {
    test('match M3 Expressive damping ratio and stiffness with mass 1', () {
      final specs = <String, ({SpringDescription spring, double stiffness, double ratio})>{
        'fastSpatial': (spring: AppMotion.fastSpatial, stiffness: 800, ratio: 0.6),
        'defaultSpatial': (spring: AppMotion.defaultSpatial, stiffness: 380, ratio: 0.8),
        'slowSpatial': (spring: AppMotion.slowSpatial, stiffness: 200, ratio: 0.8),
        'fastEffects': (spring: AppMotion.fastEffects, stiffness: 3800, ratio: 1.0),
        'defaultEffects': (spring: AppMotion.defaultEffects, stiffness: 1600, ratio: 1.0),
        'slowEffects': (spring: AppMotion.slowEffects, stiffness: 800, ratio: 1.0),
      };
      expect(specs, hasLength(6));
      for (final entry in specs.entries) {
        final expected = SpringDescription.withDampingRatio(
          mass: 1,
          stiffness: entry.value.stiffness,
          ratio: entry.value.ratio,
        );
        final spring = entry.value.spring;
        expect(spring.mass, 1.0, reason: '${entry.key} mass');
        expect(spring.stiffness, entry.value.stiffness, reason: '${entry.key} stiffness');
        expect(
          spring.damping,
          closeTo(entry.value.ratio * 2 * math.sqrt(entry.value.stiffness), 1e-9),
          reason: '${entry.key} damping',
        );
        expect(spring.damping, closeTo(expected.damping, 1e-9), reason: '${entry.key} damping');
      }
    });
  });

  group('AppMotion curves and durations', () {
    test('match the six token pairs from the skill table', () {
      _expectPair(
        'fastSpatial',
        curve: AppMotion.fastSpatialCurve,
        duration: AppMotion.fastSpatialDuration,
        controlPoints: const [0.42, 1.67, 0.21, 0.90],
        milliseconds: 350,
      );
      _expectPair(
        'defaultSpatial',
        curve: AppMotion.defaultSpatialCurve,
        duration: AppMotion.defaultSpatialDuration,
        controlPoints: const [0.38, 1.21, 0.22, 1.00],
        milliseconds: 500,
      );
      _expectPair(
        'slowSpatial',
        curve: AppMotion.slowSpatialCurve,
        duration: AppMotion.slowSpatialDuration,
        controlPoints: const [0.39, 1.29, 0.35, 0.98],
        milliseconds: 650,
      );
      _expectPair(
        'fastEffects',
        curve: AppMotion.fastEffectsCurve,
        duration: AppMotion.fastEffectsDuration,
        controlPoints: const [0.31, 0.94, 0.34, 1.00],
        milliseconds: 150,
      );
      _expectPair(
        'defaultEffects',
        curve: AppMotion.defaultEffectsCurve,
        duration: AppMotion.defaultEffectsDuration,
        controlPoints: const [0.34, 0.80, 0.34, 1.00],
        milliseconds: 200,
      );
      _expectPair(
        'slowEffects',
        curve: AppMotion.slowEffectsCurve,
        duration: AppMotion.slowEffectsDuration,
        controlPoints: const [0.34, 0.88, 0.34, 1.00],
        milliseconds: 300,
      );
    });

    test('all curves start at 0 and end at 1', () {
      final curves = <String, Curve>{
        'fastSpatial': AppMotion.fastSpatialCurve,
        'defaultSpatial': AppMotion.defaultSpatialCurve,
        'slowSpatial': AppMotion.slowSpatialCurve,
        'fastEffects': AppMotion.fastEffectsCurve,
        'defaultEffects': AppMotion.defaultEffectsCurve,
        'slowEffects': AppMotion.slowEffectsCurve,
      };
      for (final entry in curves.entries) {
        expect(entry.value.transform(0), closeTo(0, 1e-6), reason: '${entry.key} at 0');
        expect(entry.value.transform(1), closeTo(1, 1e-6), reason: '${entry.key} at 1');
      }
    });

    test('spatial curves overshoot, effects curves never do', () {
      final spatial = <String, Curve>{
        'fastSpatial': AppMotion.fastSpatialCurve,
        'defaultSpatial': AppMotion.defaultSpatialCurve,
        'slowSpatial': AppMotion.slowSpatialCurve,
      };
      for (final entry in spatial.entries) {
        expect(
          _sample(entry.value).reduce(math.max),
          greaterThan(1.0),
          reason: '${entry.key} should overshoot',
        );
      }

      final effects = <String, Curve>{
        'fastEffects': AppMotion.fastEffectsCurve,
        'defaultEffects': AppMotion.defaultEffectsCurve,
        'slowEffects': AppMotion.slowEffectsCurve,
      };
      for (final entry in effects.entries) {
        for (final value in _sample(entry.value)) {
          expect(
            value,
            inInclusiveRange(0.0, 1.0),
            reason: '${entry.key} must stay within 0..1',
          );
        }
      }
    });
  });

  group('AppMotion reduced motion', () {
    test('resolveDuration falls back to fastEffects when motion is reduced', () {
      expect(
        AppMotion.resolveDuration(AppMotion.fastSpatialDuration, reduceMotion: true),
        AppMotion.fastEffectsDuration,
      );
      expect(
        AppMotion.resolveDuration(AppMotion.slowSpatialDuration, reduceMotion: true),
        AppMotion.fastEffectsDuration,
      );
      expect(
        AppMotion.resolveDuration(AppMotion.fastSpatialDuration, reduceMotion: false),
        AppMotion.fastSpatialDuration,
      );
      expect(
        AppMotion.resolveDuration(AppMotion.defaultEffectsDuration, reduceMotion: false),
        AppMotion.defaultEffectsDuration,
      );
    });

    test('resolveCurve drops overshoot when motion is reduced', () {
      expect(
        AppMotion.resolveCurve(AppMotion.fastSpatialCurve, reduceMotion: true),
        Curves.linear,
      );
      expect(
        AppMotion.resolveCurve(AppMotion.defaultSpatialCurve, reduceMotion: true),
        Curves.linear,
      );
      expect(
        AppMotion.resolveCurve(AppMotion.fastSpatialCurve, reduceMotion: false),
        AppMotion.fastSpatialCurve,
      );
    });

    testWidgets('reduceMotionOf reads MediaQuery.disableAnimations', (
      tester,
    ) async {
      final observed = <bool>[];
      late BuildContext capturedContext;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Builder(
              builder: (context) {
                capturedContext = context;
                observed.add(AppMotion.reduceMotionOf(context));
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      expect(observed.single, isTrue);
      expect(AppMotion.reduceMotionOf(capturedContext), isTrue);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: false),
            child: Builder(
              builder: (context) {
                observed.add(AppMotion.reduceMotionOf(context));
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      expect(observed.last, isFalse);
    });
  });

  group('ExpressivePress', () {
    test('exposes card and key press scales, default is the key scale', () {
      expect(ExpressivePress.cardScale, 0.96);
      expect(ExpressivePress.keyScale, 0.92);
      const press = ExpressivePress(child: SizedBox.shrink());
      expect(press.pressedScale, ExpressivePress.keyScale);
    });

    testWidgets('uses fastSpatial tokens and presses to pressedScale', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Center(
            child: ExpressivePress(
              pressedScale: ExpressivePress.cardScale,
              child: ColoredBox(
                color: Colors.amber,
                child: SizedBox(key: Key('press_target'), width: 100, height: 100),
              ),
            ),
          ),
        ),
      );

      AnimatedScale animatedScale() => tester.widget<AnimatedScale>(
        find.descendant(
          of: find.byType(ExpressivePress),
          matching: find.byType(AnimatedScale),
        ),
      );

      expect(animatedScale().scale, 1);
      expect(animatedScale().duration, AppMotion.fastSpatialDuration);
      expect(animatedScale().curve, AppMotion.fastSpatialCurve);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('press_target'))),
      );
      await tester.pump();
      expect(animatedScale().scale, ExpressivePress.cardScale);

      await gesture.up();
      await tester.pump();
      expect(animatedScale().scale, 1);
      await tester.pumpAndSettle();

      final cancelGesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('press_target'))),
      );
      await tester.pump();
      expect(animatedScale().scale, ExpressivePress.cardScale);

      await cancelGesture.cancel();
      await tester.pump();
      expect(animatedScale().scale, 1);
      await tester.pumpAndSettle();
    });

    testWidgets('reduced motion disables scale and falls back to fastEffects', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Center(
              child: ExpressivePress(
                child: ColoredBox(
                  color: Colors.amber,
                  child: SizedBox(key: Key('press_target'), width: 100, height: 100),
                ),
              ),
            ),
          ),
        ),
      );

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('press_target'))),
      );
      await tester.pump();

      final animatedScale = tester.widget<AnimatedScale>(
        find.descendant(
          of: find.byType(ExpressivePress),
          matching: find.byType(AnimatedScale),
        ),
      );
      expect(animatedScale.scale, 1);
      expect(animatedScale.duration, AppMotion.fastEffectsDuration);
      expect(animatedScale.curve, Curves.linear);

      await gesture.up();
      await tester.pump();
    });

    testWidgets('fits 360 dp width at text scale 2.0 without overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(2.0),
            ),
            child: Scaffold(
              body: Padding(
                padding: EdgeInsets.all(8),
                child: ExpressivePress(
                  pressedScale: ExpressivePress.cardScale,
                  child: SizedBox(
                    width: double.infinity,
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Открыть стих'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Открыть стих'), findsOneWidget);
    });
  });
}
