import 'package:bib_go/domain/models/recent_passage.dart';
import 'package:bib_go/ui/app_theme.dart';
import 'package:bib_go/ui/haptics.dart';
import 'package:bib_go/ui/motion.dart';
import 'package:bib_go/ui/widgets/recent_passages_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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

    testWidgets(
      'gives the latest button and every chip the same 48 dp height',
      (tester) async {
        setViewport(tester);
        await pumpBar(tester, buildBar(passages: recents));

        final button = tester.getRect(
          find.byKey(const Key('last_opened_button')),
        );
        for (final key in chipKeys) {
          final item = find.byKey(Key(key));
          final size = tester.getSize(item);
          final rect = tester.getRect(item);
          expect(size.height, 48, reason: key);
          expect(size.width, greaterThanOrEqualTo(48), reason: key);
          expect(rect.top, button.top, reason: key);
          expect(rect.bottom, button.bottom, reason: key);
        }
      },
    );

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

        for (final key in chipKeys.skip(1)) {
          final chip = tester.widget(find.byKey(Key(key)));
          expect(chip, isA<OutlinedButton>(), reason: key);
          expect(chip, isNot(isA<FilledButton>()), reason: key);
          expect(
            (chip as OutlinedButton).style?.backgroundColor?.resolve(enabled),
            isNull,
            reason: '$key has no fill, only its outline',
          );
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

    testWidgets(
      'keeps the row and chips 48 dp tall at text scale 2.0 on 360 dp',
      (tester) async {
        setViewport(tester);
        await pumpBar(tester, buildBar(passages: recents, textScale: 2.0));

        expect(tester.takeException(), isNull);
        for (final key in chipKeys) {
          final size = tester.getSize(find.byKey(Key(key)));
          expect(size.height, 48, reason: key);
          expect(size.width, greaterThanOrEqualTo(48), reason: key);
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
