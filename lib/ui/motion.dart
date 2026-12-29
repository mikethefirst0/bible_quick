import 'package:material_ui/material_ui.dart';

/// Motion tokens for the app: a single source of truth for springs, curve and
/// duration pairs, and reduced-motion handling.
///
/// Converted from Material 3 Expressive motion physics (mass 1), see
/// `skills/tactile-premium-ui/SKILL.md` section 2.
///
/// Spatial tokens drive position, size, scale, rotation and corner radius and
/// may overshoot. Effects tokens drive colour and opacity and never overshoot.
abstract final class AppMotion {
  // ---------------------------------------------------------------------------
  // Springs (mass 1): `SpringDescription.withDampingRatio`.
  // ---------------------------------------------------------------------------

  /// Buttons, switches, press feedback, keypad keys. Ratio 0.6, stiffness 800.
  static final SpringDescription fastSpatial =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 800, ratio: 0.6);

  /// Cards expanding, list items, sheets. Ratio 0.8, stiffness 380.
  static final SpringDescription defaultSpatial =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 380, ratio: 0.8);

  /// Full-screen transitions. Ratio 0.8, stiffness 200.
  static final SpringDescription slowSpatial =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 200, ratio: 0.8);

  /// State layers, icon fill, label fade. Ratio 1.0, stiffness 3800.
  static final SpringDescription fastEffects =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 3800, ratio: 1.0);

  /// Container tone, cross-fade. Ratio 1.0, stiffness 1600.
  static final SpringDescription defaultEffects =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 1600, ratio: 1.0);

  /// Scrims, whole-screen fades. Ratio 1.0, stiffness 800.
  static final SpringDescription slowEffects =
      SpringDescription.withDampingRatio(mass: 1, stiffness: 800, ratio: 1.0);

  // ---------------------------------------------------------------------------
  // Cubic / Duration pairs: official web conversions of the springs above,
  // for implicit animations (AnimatedScale, AnimatedContainer, ...).
  // ---------------------------------------------------------------------------

  /// Curve for [fastSpatial]: buttons, switches, press, keypad keys.
  static const Cubic fastSpatialCurve = Cubic(0.42, 1.67, 0.21, 0.90);

  /// Duration for [fastSpatial] and [fastSpatialCurve].
  static const Duration fastSpatialDuration = Duration(milliseconds: 350);

  /// Curve for [defaultSpatial]: cards expanding, list items, sheets.
  static const Cubic defaultSpatialCurve = Cubic(0.38, 1.21, 0.22, 1.00);

  /// Duration for [defaultSpatial] and [defaultSpatialCurve].
  static const Duration defaultSpatialDuration = Duration(milliseconds: 500);

  /// Curve for [slowSpatial]: full-screen transitions.
  static const Cubic slowSpatialCurve = Cubic(0.39, 1.29, 0.35, 0.98);

  /// Duration for [slowSpatial] and [slowSpatialCurve].
  static const Duration slowSpatialDuration = Duration(milliseconds: 650);

  /// Curve for [fastEffects]: state layers, icon fill, label fade.
  static const Cubic fastEffectsCurve = Cubic(0.31, 0.94, 0.34, 1.00);

  /// Duration for [fastEffects] and [fastEffectsCurve].
  static const Duration fastEffectsDuration = Duration(milliseconds: 150);

  /// Curve for [defaultEffects]: container tone, cross-fade.
  static const Cubic defaultEffectsCurve = Cubic(0.34, 0.80, 0.34, 1.00);

  /// Duration for [defaultEffects] and [defaultEffectsCurve].
  static const Duration defaultEffectsDuration = Duration(milliseconds: 200);

  /// Curve for [slowEffects]: scrims, whole-screen fades.
  static const Cubic slowEffectsCurve = Cubic(0.34, 0.88, 0.34, 1.00);

  /// Duration for [slowEffects] and [slowEffectsCurve].
  static const Duration slowEffectsDuration = Duration(milliseconds: 300);

  // ---------------------------------------------------------------------------
  // Page transitions (F15). Shared by the PageTransitionsTheme and the app
  // routes (FastPageRoute / RevealPageRoute).
  // ---------------------------------------------------------------------------

  /// Forward page transition: defaultSpatial slide-up, defaultEffects fade.
  static const Duration pageTransitionDuration = defaultSpatialDuration;

  /// Reverse (pop) page transition: fastSpatial settle.
  static const Duration pageReverseTransitionDuration = fastSpatialDuration;

  // ---------------------------------------------------------------------------
  // Decorative loops and cascades. Kept here so UI code has no hard-coded
  // durations or curves.
  // ---------------------------------------------------------------------------

  /// Delay between neighbouring tiles in the keypad tile cascade.
  static const Duration tileCascadeStep = Duration(milliseconds: 9);

  /// Pause before the glint sweep on a tile in the cascade.
  static const Duration glintDelay = Duration(milliseconds: 120);

  /// Glint sweep across one keypad tile.
  static const Duration glintSweepDuration = Duration(milliseconds: 700);

  /// Wait before a loading indicator or skeleton appears (F20): shorter
  /// operations finish without showing anything.
  static const Duration loadingDelay = Duration(milliseconds: 400);

  /// Hold time before a keypad key shows its magnified preview bubble (D5).
  /// Shorter than the long press (500 ms) so the bubble appears before the
  /// backspace clear-all gesture commits.
  static const Duration keyPreviewDelay = Duration(milliseconds: 350);

  /// Default cycle of [MetallicShimmer] (glint moves in the first 40%).
  static const Duration shimmerLoop = Duration(milliseconds: 3600);

  /// Shimmer cycle of the reader skeleton placeholder.
  static const Duration skeletonLoop = Duration(milliseconds: 1400);

  /// Drift cycle of the ambient backdrop.
  static const Duration ambientLoop = Duration(seconds: 18);

  /// Base duration of a staggered entrance (first item).
  static const Duration entranceBase = Duration(milliseconds: 420);

  /// Extra delay per item in a staggered entrance.
  static const Duration entranceStep = Duration(milliseconds: 60);

  /// Delay between neighbouring rows in a list entrance (F17).
  static const Duration listStaggerStep = Duration(milliseconds: 40);

  /// Highest row index that still adds a stagger delay (rows 7+ share it).
  static const int listStaggerMaxIndex = 6;

  // ---------------------------------------------------------------------------
  // Reduced motion.
  // ---------------------------------------------------------------------------

  /// Whether the platform asks to reduce motion for [context]
  /// (`MediaQuery.disableAnimationsOf`).
  static bool reduceMotionOf(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  /// Resolves a duration for reduced motion: movement is dropped and replaced
  /// with the short [fastEffectsDuration] fade; otherwise [duration] is kept.
  static Duration resolveDuration(
    Duration duration, {
    required bool reduceMotion,
  }) => reduceMotion ? fastEffectsDuration : duration;

  /// Resolves a curve for reduced motion: overshoot is dropped and the
  /// transition becomes a plain fade ([Curves.linear]); otherwise [curve] is
  /// kept.
  static Curve resolveCurve(Curve curve, {required bool reduceMotion}) =>
      reduceMotion ? Curves.linear : curve;
}
