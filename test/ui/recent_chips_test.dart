import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/haptics.dart';
import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/widgets/recent_passages_bar.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Pixels captured from a [RepaintBoundary] at device pixel ratio 1.0.
class _Shot {
  _Shot(this.width, this.height, this.rgba);

  final int width;
  final int height;
  final Uint8List rgba;

  /// Red, green, blue and alpha of the pixel at ([x], [y]).
  List<int> pixel(int x, int y) {
    final i = (y * width + x) * 4;
    return <int>[rgba[i], rgba[i + 1], rgba[i + 2], rgba[i + 3]];
  }
}

Future<_Shot> _capture(WidgetTester tester, Key boundaryKey) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(boundaryKey),
  );
  late _Shot shot;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    shot = _Shot(
      image.width,
      image.height,
      Uint8List.fromList(
        data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      ),
    );
    image.dispose();
  });
  return shot;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final fired = <String>[];
  late DateTime tick;

  setUp(() {
    AppHaptics.enabled = true;
    AppHaptics.reset();
    tick = DateTime(2026, 1, 1);
    AppHaptics.clock = () => tick = tick.add(const Duration(seconds: 1));
    AppHaptics.onFired = fired.add;
    fired.clear();
  });

  tearDown(() {
    AppHaptics.enabled = true;
    AppHaptics.reset();
    AppHaptics.clock = DateTime.now;
    AppHaptics.onFired = null;
    fired.clear();
  });

  group('RecentSnapScrollPhysics', () {
    const offsets = <double>[0, 200, 400, 600];
    const physics = RecentSnapScrollPhysics(snapOffsets: offsets);

    FixedScrollMetrics metricsFor({
      double pixels = 0,
      double maxScrollExtent = 600,
      double viewportDimension = 360,
    }) {
      return FixedScrollMetrics(
        minScrollExtent: 0,
        maxScrollExtent: maxScrollExtent,
        pixels: pixels,
        viewportDimension: viewportDimension,
        axisDirection: AxisDirection.right,
        devicePixelRatio: 1.0,
      );
    }

    void expectSpring(
      RecentSnapScrollPhysics physics,
      double pixels,
      double velocity,
      double target,
    ) {
      final metrics = metricsFor(pixels: pixels);
      final simulation = physics.createBallisticSimulation(metrics, velocity);
      expect(simulation, isA<ScrollSpringSimulation>());
      final spring = simulation! as ScrollSpringSimulation;
      final expected = ScrollSpringSimulation(
        physics.spring,
        pixels,
        target,
        velocity,
        tolerance: physics.toleranceFor(metrics),
      );
      expect(spring.x(0), closeTo(pixels, 1e-6));
      expect(spring.dx(0), closeTo(velocity, 1e-6));
      expect(spring.x(0.05), closeTo(expected.x(0.05), 1e-6));
      expect(spring.dx(0.05), closeTo(expected.dx(0.05), 1e-6));
      expect(spring.isDone(10), isTrue);
      expect(spring.x(10), closeTo(target, 0.01));
    }

    test(
      'uses the default spatial spring token and keeps config in applyTo',
      () {
        expect(physics.spring, same(AppMotion.defaultSpatial));
        final reduced = RecentSnapScrollPhysics(
          parent: physics,
          snapOffsets: offsets,
          reduceMotion: true,
        ).applyTo(null);
        expect(reduced.snapOffsets, offsets);
        expect(reduced.reduceMotion, isTrue);
        final parent = reduced.parent! as RecentSnapScrollPhysics;
        expect(parent.snapOffsets, offsets);
        expect(parent.reduceMotion, isFalse);
        expect(parent.parent, isNull);
      },
    );

    test('reports configuration changes through shouldUpdate', () {
      const a = RecentSnapScrollPhysics(snapOffsets: offsets);
      const b = RecentSnapScrollPhysics(snapOffsets: offsets);
      const moved = RecentSnapScrollPhysics(
        snapOffsets: <double>[0, 100, 200, 300],
      );
      const reduced = RecentSnapScrollPhysics(
        snapOffsets: offsets,
        reduceMotion: true,
      );

      expect(a.shouldUpdate(a), isFalse);
      expect(a.shouldUpdate(b), isFalse);
      expect(a.shouldUpdate(moved), isTrue);
      expect(a.shouldUpdate(reduced), isTrue);
    });

    test('fling advances exactly one snap in the fling direction', () {
      expectSpring(physics, 0, 300, 200);
      expectSpring(physics, 200, -300, 0);
      expectSpring(physics, 200, 300, 400);
      expectSpring(physics, 400, -300, 200);
      expectSpring(physics, 600, -300, 400);
      // At the last snap a forward fling has nowhere to go.
      expect(
        physics.createBallisticSimulation(metricsFor(pixels: 600), 300),
        isNull,
      );
    });

    test('slow release commits past 20% of the gap to the next snap', () {
      expect(RecentSnapScrollPhysics.resolveTarget(39, 0, offsets), 0);
      expect(RecentSnapScrollPhysics.resolveTarget(41, 0, offsets), 200);
      expect(RecentSnapScrollPhysics.resolveTarget(239, 0, offsets), 200);
      expect(RecentSnapScrollPhysics.resolveTarget(241, 0, offsets), 400);
      // A gentle pull back from past the threshold returns to the lower snap.
      expect(RecentSnapScrollPhysics.resolveTarget(350, -300, offsets), 200);
      expect(RecentSnapScrollPhysics.resolveTarget(50, 300, offsets), 200);
      // Past the last snap the overscrolled part snaps back to it.
      expect(RecentSnapScrollPhysics.resolveTarget(650, 0, offsets), 600);
    });

    test('a release on a snap with no fling stays put', () {
      expect(RecentSnapScrollPhysics.resolveTarget(200, 0, offsets), 200);
      expect(
        physics.createBallisticSimulation(metricsFor(pixels: 200), 0),
        isNull,
      );
      expect(
        physics.createBallisticSimulation(metricsFor(pixels: 200), 100),
        isNull,
      );
    });

    test('does not snap without two distinct snap points', () {
      expect(
        const RecentSnapScrollPhysics().createBallisticSimulation(
          metricsFor(pixels: 0),
          300,
        ),
        isNull,
      );
      expect(
        physics.createBallisticSimulation(
          metricsFor(pixels: 0, maxScrollExtent: 0),
          300,
        ),
        isNull,
      );
      expect(
        RecentSnapScrollPhysics.resolveTarget(10, 300, const <double>[]),
        isNull,
      );
    });

    test('defers out-of-range pixels to the parent physics', () {
      expect(
        physics.createBallisticSimulation(metricsFor(pixels: -20), 0),
        isNull,
      );
      expect(
        physics.createBallisticSimulation(metricsFor(pixels: 620), 0),
        isNull,
      );
    });

    test('blocks drags past either end', () {
      expect(physics.applyPhysicsToUserOffset(metricsFor(pixels: 0), 30), 0);
      expect(physics.applyPhysicsToUserOffset(metricsFor(pixels: 0), -30), -30);
      expect(physics.applyPhysicsToUserOffset(metricsFor(pixels: 600), -30), 0);
      expect(physics.applyPhysicsToUserOffset(metricsFor(pixels: 600), 30), 30);
      expect(physics.applyPhysicsToUserOffset(metricsFor(pixels: 300), 30), 30);
    });

    test('reduced motion lands on the snap instantly', () {
      const reduced = RecentSnapScrollPhysics(
        snapOffsets: offsets,
        reduceMotion: true,
      );
      final simulation = reduced.createBallisticSimulation(
        metricsFor(pixels: 0),
        300,
      );
      expect(simulation, isNotNull);
      expect(simulation!.isDone(0), isTrue);
      expect(simulation.x(0), 200);
      expect(simulation.dx(0), 0);
      expect(
        reduced.createBallisticSimulation(metricsFor(pixels: 200), 0),
        isNull,
      );
    });
  });

  group('RecentChipsFade', () {
    testWidgets(
      'masks with dstIn for every edge combination and narrow widths',
      (tester) async {
        for (final leading in <bool>[false, true]) {
          for (final trailing in <bool>[false, true]) {
            await tester.pumpWidget(
              Directionality(
                textDirection: TextDirection.ltr,
                child: Center(
                  child: SizedBox(
                    width: 200,
                    height: RecentPassagesBar.height,
                    child: RecentChipsFade(
                      leading: leading,
                      trailing: trailing,
                      fadeWidth: RecentPassagesBar.fadeWidth,
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            );
            final mask = tester.widget<ShaderMask>(find.byType(ShaderMask));
            expect(mask.blendMode, BlendMode.dstIn);
            expect(
              mask.shaderCallback(const Rect.fromLTWH(0, 0, 200, 48)),
              isNotNull,
            );
            // Narrower than twice the fade width: the fade is clamped in half.
            expect(
              mask.shaderCallback(const Rect.fromLTWH(0, 0, 20, 48)),
              isNotNull,
            );
          }
        }
      },
    );

    testWidgets('paints a real linear 24 dp fade at the clipped edges', (
      tester,
    ) async {
      const width = 200.0;
      const height = 48.0;
      const fade = RecentPassagesBar.fadeWidth;
      expect(fade, 24);
      final boundaryKey = GlobalKey();

      // Expected mask alpha at the centre of column [x] (G2): content inside
      // the fade zone is multiplied by a linear ramp of 24 dp to the edge.
      double expectedAlpha(double x, bool leading, bool trailing) {
        final center = x + 0.5;
        var alpha = 1.0;
        if (leading) {
          alpha = math.min(alpha, (center / fade).clamp(0.0, 1.0));
        }
        if (trailing) {
          alpha = math.min(alpha, ((width - center) / fade).clamp(0.0, 1.0));
        }
        return alpha;
      }

      for (final (leading, trailing) in <(bool, bool)>[
        (false, true),
        (true, true),
        (true, false),
      ]) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: ColoredBox(
                  color: const Color(0xFF000000),
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: RecentChipsFade(
                      leading: leading,
                      trailing: trailing,
                      fadeWidth: fade,
                      child: const ColoredBox(color: Color(0xFFFFFFFF)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final shot = await _capture(tester, boundaryKey);
        expect(shot.width, 200);
        expect(shot.height, 48);
        final reason = 'leading=$leading trailing=$trailing';
        var sawClear = false;
        var sawSolid = false;
        var sawRamp = false;
        for (var x = 0; x < shot.width; x++) {
          final expected = (255 *
                  expectedAlpha(x.toDouble(), leading, trailing))
              .round();
          final pixel = shot.pixel(x, shot.height ~/ 2);
          expect(
            pixel[0],
            closeTo(expected, 8),
            reason: 'white strip fades linearly at x=$x ($reason)',
          );
          expect(pixel[3], 255, reason: 'captured frame is opaque at x=$x');
          if (expected <= 12) {
            sawClear = true;
          } else if (expected >= 250) {
            sawSolid = true;
          } else {
            sawRamp = true;
          }
        }
        // The 24 dp zone really is a gradient: solid -> ramp -> transparent.
        expect(sawSolid, isTrue, reason: reason);
        expect(sawRamp, isTrue, reason: reason);
        expect(sawClear, isTrue, reason: reason);
      }
    });
  });

  group('RecentPassagesBar', () {
    final recents = List<RecentPassage>.generate(
      5,
      (i) => RecentPassage(
        bookId: 40,
        chapter: i + 1,
        verse: i + 2,
        openedAt: 10000 - i * 100,
      ),
    );
    const chipKeys = <String>[
      'last_opened_button',
      'recent_chip_0',
      'recent_chip_1',
      'recent_chip_2',
      'recent_chip_3',
    ];

    void setViewport(WidgetTester tester, {Size size = const Size(360, 640)}) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
    }

    Widget buildBar({
      required List<RecentPassage> passages,
      ValueChanged<RecentPassage>? onOpen,
      bool enabled = true,
      bool reduceMotion = false,
      double width = 360,
      double textScale = 1.0,
      ThemeData? theme,
    }) {
      return MaterialApp(
        theme: theme,
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              disableAnimations: reduceMotion,
              textScaler: TextScaler.linear(textScale),
            ),
            child: Scaffold(
              body: Center(
                child: SizedBox(
                  width: width,
                  child: RecentPassagesBar(
                    recentPassages: passages,
                    formatLabel: (passage) =>
                        'Мф ${passage.chapter}:${passage.verse}',
                    onOpenRecent: enabled ? (onOpen ?? (_) {}) : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Future<void> pumpBar(WidgetTester tester, Widget widget) async {
      await tester.pumpWidget(widget);
      // First pump lays out and measures the chips; second applies the snaps
      // and refreshes the edge fades.
      await tester.pump();
      await tester.pump();
    }

    Finder scrollableOf() {
      return find.descendant(
        of: find.byKey(const Key('recent_chips_list')),
        matching: find.byType(Scrollable),
      );
    }

    ScrollPosition positionOf(WidgetTester tester) {
      return tester.state<ScrollableState>(scrollableOf()).position;
    }

    /// Snap offsets derived from the real rendered chip geometry.
    List<double> snapOffsetsOf(WidgetTester tester) {
      final position = positionOf(tester);
      final viewportBox = tester.renderObject<RenderBox>(scrollableOf());
      final maxExtent = position.maxScrollExtent;
      final measured = <double>[0, maxExtent];
      for (final key in chipKeys) {
        final box = tester.renderObject<RenderBox>(find.byKey(Key(key)));
        final dx =
            box.localToGlobal(Offset.zero, ancestor: viewportBox).dx +
            position.pixels;
        measured.add(dx.clamp(0.0, maxExtent));
      }
      measured.sort();
      final merged = <double>[measured.first];
      for (final value in measured.skip(1)) {
        if (value - merged.last > 0.5) {
          merged.add(value);
        }
      }
      return merged;
    }

    /// Drags horizontally across the bar with explicit event timestamps so the
    /// velocity tracker sees a realistic (or deliberately zero) release speed.
    Future<void> dragFromCenter(
      WidgetTester tester, {
      required Offset total,
      int steps = 8,
      Duration stepInterval = const Duration(milliseconds: 60),
      Duration pauseBeforeUp = Duration.zero,
    }) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(RecentPassagesBar)),
      );
      await tester.pump();
      // Drop the press haptic fired by the chip under the finger.
      fired.clear();
      final stepDelta = Offset(total.dx / steps, total.dy / steps);
      var elapsed = Duration.zero;
      for (var i = 0; i < steps; i++) {
        elapsed += stepInterval;
        await gesture.moveBy(stepDelta, timeStamp: elapsed);
        await tester.pump(stepInterval);
      }
      if (pauseBeforeUp > Duration.zero) {
        elapsed += pauseBeforeUp;
        await tester.pump(pauseBeforeUp);
      }
      await gesture.up(timeStamp: elapsed);
      await tester.pump();
    }

    RecentChipsFade fadeOf(WidgetTester tester) {
      return tester.widget<RecentChipsFade>(
        find.byKey(const Key('recent_chips_fade')),
      );
    }

    /// The visible pill of a chip: the button's [Material], which is drawn
    /// inside the taller padded tap target.
    Rect visualPillRect(WidgetTester tester, Finder finder) {
      final material = find
          .descendant(of: finder, matching: find.byType(Material))
          .first;
      return tester.getRect(material);
    }

    testWidgets(
      'gives the latest button and every chip a 40 dp pill inside a 48 dp target',
      (tester) async {
        setViewport(tester);
        await pumpBar(tester, buildBar(passages: recents));

        expect(RecentPassagesBar.chipHeight, 40);
        expect(RecentPassagesBar.height, 48);
        final bar = tester.getRect(find.byType(RecentPassagesBar));
        expect(bar.height, 48);

        final firstPill = visualPillRect(
          tester,
          find.byKey(const Key('last_opened_button')),
        );
        expect(firstPill.height, RecentPassagesBar.chipHeight);
        expect(firstPill.top - bar.top, closeTo(4, 0.5));
        expect(bar.bottom - firstPill.bottom, closeTo(4, 0.5));

        for (final key in chipKeys) {
          final item = find.byKey(Key(key));
          final target = tester.getRect(item);
          final pill = visualPillRect(tester, item);
          // Every chip shares one 40 dp pill height...
          expect(pill.height, RecentPassagesBar.chipHeight, reason: key);
          expect(pill.top, closeTo(firstPill.top, 0.5), reason: key);
          expect(pill.bottom, closeTo(firstPill.bottom, 0.5), reason: key);
          // ...inside a tap target that still meets the 48 dp minimum.
          expect(target.height, greaterThanOrEqualTo(48), reason: key);
          expect(target.width, greaterThanOrEqualTo(48), reason: key);
          expect(
            target.center.dy,
            closeTo(pill.center.dy, 0.5),
            reason: '$key pill is centred in its target',
          );
        }
      },
    );

    testWidgets('keeps the full 48 dp tap target around the 40 dp pill', (
      tester,
    ) async {
      setViewport(tester);
      final opened = <RecentPassage>[];
      await pumpBar(tester, buildBar(passages: recents, onOpen: opened.add));
      fired.clear();

      for (final key in <String>['recent_chip_0', 'last_opened_button']) {
        final item = find.byKey(Key(key));
        final target = tester.getRect(item);
        final pill = visualPillRect(tester, item);
        expect(pill.height, 40, reason: key);
        expect(target.top, lessThan(pill.top), reason: key);
        expect(target.bottom, greaterThan(pill.bottom), reason: key);
        // 2 dp above the visible pill: outside the pill, inside the target.
        await tester.tapAt(Offset(target.center.dx, pill.top - 2));
        await tester.pump();
      }

      expect(opened, <RecentPassage>[recents[1], recents[0]]);
    });

    testWidgets(
      'styles the latest button with the accent tone and older chips outlined',
      (tester) async {
        setViewport(tester);
        await pumpBar(
          tester,
          buildBar(passages: recents, theme: AppTheme.goldLightTheme()),
        );

        final scheme = AppTheme.goldLightTheme().colorScheme;
        expect(scheme.primaryContainer, AppPalette.inkContainer);
        final latest = tester.widget<FilledButton>(
          find.byKey(const Key('last_opened_button')),
        );
        final style = latest.style!;
        const enabled = <WidgetState>{};
        const disabled = <WidgetState>{WidgetState.disabled};
        expect(
          style.backgroundColor!.resolve(enabled),
          scheme.primaryContainer,
        );
        expect(
          style.foregroundColor!.resolve(enabled),
          scheme.onPrimaryContainer,
        );
        expect(
          style.backgroundColor!.resolve(disabled),
          scheme.onSurface.withValues(alpha: 0.12),
        );
        expect(
          style.foregroundColor!.resolve(disabled),
          scheme.onSurface.withValues(alpha: 0.38),
        );
        // G2: the tonal «Последнее» is a 40 dp pill in a 48 dp tap target.
        expect(style.minimumSize!.resolve(enabled), const Size(48, 40));
        expect(style.tapTargetSize, MaterialTapTargetSize.padded);
        expect(style.visualDensity, VisualDensity.standard);

        for (final key in chipKeys.skip(1)) {
          final chip = tester.widget(find.byKey(Key(key)));
          expect(chip, isA<OutlinedButton>(), reason: key);
          expect(chip, isNot(isA<FilledButton>()), reason: key);
          final chipStyle = (chip as OutlinedButton).style!;
          expect(
            chipStyle.backgroundColor?.resolve(enabled),
            isNull,
            reason: '$key has no fill, only its outline',
          );
          expect(
            chipStyle.minimumSize!.resolve(enabled),
            const Size(48, 40),
            reason: '$key is a 40 dp pill inside a 48 dp target',
          );
          expect(
            chipStyle.tapTargetSize,
            MaterialTapTargetSize.padded,
            reason: key,
          );
          expect(chipStyle.visualDensity, VisualDensity.standard, reason: key);
        }
      },
    );

    testWidgets('reserves 16 dp after the last chip and fades a clipped edge', (
      tester,
    ) async {
      setViewport(tester);
      await pumpBar(tester, buildBar(passages: recents));

      final list = tester.widget<ListView>(
        find.byKey(const Key('recent_chips_list')),
      );
      expect(
        list.padding,
        const EdgeInsetsDirectional.only(end: AppSpacing.lg),
      );
      expect(RecentPassagesBar.endPadding, 16);

      final position = positionOf(tester);
      expect(position.maxScrollExtent, greaterThan(0));
      position.jumpTo(position.maxScrollExtent);
      await tester.pump();

      final viewport = tester.getRect(
        find.byKey(const Key('recent_chips_list')),
      );
      final lastChip = tester.getRect(find.byKey(const Key('recent_chip_3')));
      expect(viewport.right - lastChip.right, closeTo(16, 0.5));
      final fade = fadeOf(tester);
      expect(fade.leading, isTrue);
      expect(fade.trailing, isFalse);
    });

    testWidgets('fades the clipped right edge of the row into the page', (
      tester,
    ) async {
      setViewport(tester);
      final theme = AppTheme.goldLightTheme();
      final surface = theme.colorScheme.surface;
      final bgR = (surface.r * 255).round();
      final bgG = (surface.g * 255).round();
      final bgB = (surface.b * 255).round();
      final boundaryKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: ColoredBox(
                  color: surface,
                  child: SizedBox(
                    width: 360,
                    height: RecentPassagesBar.height,
                    child: RecentPassagesBar(
                      recentPassages: recents,
                      formatLabel: (p) => 'Мф ${p.chapter}:${p.verse}',
                      onOpenRecent: (_) {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(positionOf(tester).maxScrollExtent, greaterThan(0));
      expect(fadeOf(tester).trailing, isTrue);

      final shot = await _capture(tester, boundaryKey);
      expect(shot.width, 360);
      // Strongest channel-sum contrast against the page background per column.
      final columns = List<int>.generate(360, (x) {
        var worst = 0;
        for (var y = 0; y < shot.height; y++) {
          final p = shot.pixel(x, y);
          final delta =
              (p[0] - bgR).abs() + (p[1] - bgG).abs() + (p[2] - bgB).abs();
          if (delta > worst) {
            worst = delta;
          }
        }
        return worst;
      });
      double mean(Iterable<int> values) =>
          values.reduce((a, b) => a + b) / values.length;
      final peak = columns.reduce(math.max);
      final edge = math.max(columns[358], columns[359]);
      final fadeBand = columns.sublist(360 - 24);
      final solidBand = columns.sublist(360 - 48, 360 - 24);
      expect(peak, greaterThan(150), reason: 'chips are visible on the page');
      expect(
        edge,
        lessThan((peak * 0.15).round()),
        reason: 'the last pixels fade to the page instead of a hard cut',
      );
      final solidMean = mean(solidBand);
      final fadeMean = mean(fadeBand);
      expect(
        fadeMean,
        lessThan(solidMean * 0.7),
        reason: 'the last 24 dp are visibly attenuated',
      );
      expect(
        fadeMean,
        greaterThan(solidMean * 0.15),
        reason: 'the fade reveals the chips instead of erasing them',
      );
    });

    testWidgets(
      'keeps 40 dp pills inside 48 dp targets at text scale 2.0 on 360 dp',
      (tester) async {
        setViewport(tester);
        await pumpBar(tester, buildBar(passages: recents, textScale: 2.0));

        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(RecentPassagesBar)).height, 48);
        for (final key in chipKeys) {
          final item = find.byKey(Key(key));
          final target = tester.getSize(item);
          final pill = visualPillRect(tester, item);
          expect(target.height, greaterThanOrEqualTo(48), reason: key);
          expect(target.width, greaterThanOrEqualTo(48), reason: key);
          // Larger labels may grow the pill past 40 dp, but the row itself
          // still stays 48 dp high.
          expect(pill.height, greaterThanOrEqualTo(40), reason: key);
          expect(
            pill.height,
            lessThanOrEqualTo(RecentPassagesBar.height + 0.5),
            reason: key,
          );
        }
      },
    );

    testWidgets('fades only the edges clipped by the viewport', (tester) async {
      setViewport(tester);
      await pumpBar(tester, buildBar(passages: recents));

      final mask = tester.widget<ShaderMask>(
        find.descendant(
          of: find.byType(RecentPassagesBar),
          matching: find.byType(ShaderMask),
        ),
      );
      expect(mask.blendMode, BlendMode.dstIn);

      // Resting at the start: nothing clipped on the left, content on the right.
      var fade = fadeOf(tester);
      expect(fade.fadeWidth, RecentPassagesBar.fadeWidth);
      expect(fade.leading, isFalse);
      expect(fade.trailing, isTrue);

      final snaps = snapOffsetsOf(tester);
      expect(snaps.length, greaterThanOrEqualTo(2));
      final position = positionOf(tester);

      position.jumpTo(snaps[1]);
      await tester.pump();
      fade = fadeOf(tester);
      expect(fade.leading, isTrue);
      expect(fade.trailing, isTrue);

      position.jumpTo(position.maxScrollExtent);
      await tester.pump();
      fade = fadeOf(tester);
      expect(fade.leading, isTrue);
      expect(fade.trailing, isFalse);

      position.jumpTo(0);
      await tester.pump();
      fade = fadeOf(tester);
      expect(fade.leading, isFalse);
      expect(fade.trailing, isTrue);
    });

    testWidgets('shows no fades when every chip fits', (tester) async {
      setViewport(tester, size: const Size(1200, 640));
      await pumpBar(tester, buildBar(passages: recents, width: 1000));

      expect(positionOf(tester).maxScrollExtent, 0);
      final fade = fadeOf(tester);
      expect(fade.leading, isFalse);
      expect(fade.trailing, isFalse);
      expect(
        find.descendant(
          of: find.byType(RecentPassagesBar),
          matching: find.byType(ShaderMask),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'snaps to the next chip after a slow drag past 20% and taps open',
      (tester) async {
        setViewport(tester);
        RecentPassage? opened;
        await pumpBar(
          tester,
          buildBar(passages: recents, onOpen: (passage) => opened = passage),
        );

        final snaps = snapOffsetsOf(tester);
        expect(snaps.length, greaterThanOrEqualTo(2));
        final gap = snaps[1] - snaps[0];
        expect(gap, greaterThan(80));

        // 50% of the gap plus the touch slop; slow steps and a pause before the
        // release keep the velocity far below the fling threshold.
        await dragFromCenter(
          tester,
          total: Offset(-(gap * 0.5 + 24), 0),
          steps: 12,
          stepInterval: const Duration(milliseconds: 80),
          pauseBeforeUp: const Duration(milliseconds: 200),
        );
        await tester.pumpAndSettle();

        final position = positionOf(tester);
        expect(position.pixels, closeTo(snaps[1], 1.5));
        expect(fired, <String>['selection']);

        fired.clear();
        await tester.tap(find.byKey(const Key('recent_chip_0')));
        await tester.pump();
        expect(opened, recents[1]);
        expect(fired, <String>['selection']);
      },
    );

    testWidgets(
      'returns to the resting snap below the threshold without haptic',
      (tester) async {
        setViewport(tester);
        RecentPassage? opened;
        await pumpBar(
          tester,
          buildBar(passages: recents, onOpen: (passage) => opened = passage),
        );

        final snaps = snapOffsetsOf(tester);
        final gap = snaps[1] - snaps[0];

        // About 8% of the gap plus the touch slop: stays under the threshold.
        await dragFromCenter(
          tester,
          total: Offset(-(gap * 0.08 + 20), 0),
          steps: 6,
          stepInterval: const Duration(milliseconds: 80),
          pauseBeforeUp: const Duration(milliseconds: 200),
        );
        await tester.pumpAndSettle();

        expect(positionOf(tester).pixels, closeTo(0, 1.5));
        expect(fired, isEmpty);
        expect(opened, isNull);
      },
    );

    testWidgets(
      'fling advances one snap and fires exactly one selection haptic',
      (tester) async {
        setViewport(tester);
        await pumpBar(tester, buildBar(passages: recents));

        final snaps = snapOffsetsOf(tester);
        expect(snaps.length, greaterThanOrEqualTo(2));

        await dragFromCenter(
          tester,
          total: const Offset(-90, 0),
          steps: 6,
          stepInterval: const Duration(milliseconds: 16),
        );
        await tester.pumpAndSettle();

        expect(positionOf(tester).pixels, closeTo(snaps[1], 1.5));
        expect(fired, <String>['selection']);
      },
    );

    testWidgets('reduced motion jumps to the snap without a settle animation', (
      tester,
    ) async {
      setViewport(tester);
      await pumpBar(tester, buildBar(passages: recents, reduceMotion: true));

      final snaps = snapOffsetsOf(tester);
      expect(snaps.length, greaterThanOrEqualTo(2));

      await dragFromCenter(
        tester,
        total: const Offset(-90, 0),
        steps: 6,
        stepInterval: const Duration(milliseconds: 16),
      );

      // The release lands on the snap immediately instead of springing there.
      expect(positionOf(tester).pixels, closeTo(snaps[1], 1.5));

      await tester.pumpAndSettle();
      expect(positionOf(tester).pixels, closeTo(snaps[1], 1.5));
      expect(fired, <String>['selection']);
    });

    testWidgets('tapping the latest button opens it with a tap haptic', (
      tester,
    ) async {
      setViewport(tester);
      RecentPassage? opened;
      await pumpBar(
        tester,
        buildBar(passages: recents, onOpen: (passage) => opened = passage),
      );
      fired.clear();

      await tester.tap(find.byKey(const Key('last_opened_button')));
      await tester.pump();

      expect(opened, recents.first);
      expect(fired, <String>['tap']);
    });

    testWidgets('shows only the latest button when history has one passage', (
      tester,
    ) async {
      setViewport(tester);
      await pumpBar(tester, buildBar(passages: recents.take(1).toList()));

      expect(find.byKey(const Key('last_opened_button')), findsOneWidget);
      expect(find.byKey(const Key('recent_chip_0')), findsNothing);
      expect(positionOf(tester).maxScrollExtent, 0);
      final fade = fadeOf(tester);
      expect(fade.leading, isFalse);
      expect(fade.trailing, isFalse);
    });

    testWidgets('disables the controls without a callback', (tester) async {
      setViewport(tester);
      await pumpBar(tester, buildBar(passages: recents, enabled: false));
      fired.clear();

      final latest = tester.widget<FilledButton>(
        find.byKey(const Key('last_opened_button')),
      );
      expect(latest.onPressed, isNull);
      final chip = tester.widget<OutlinedButton>(
        find.byKey(const Key('recent_chip_0')),
      );
      expect(chip.onPressed, isNull);

      await tester.tap(find.byKey(const Key('last_opened_button')));
      await tester.pump();
      expect(fired, isEmpty);
    });
  });
}
