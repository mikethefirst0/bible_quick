---
name: tactile-premium-ui
description: Rules for making Bible Quick look crafted and feel tactile in Flutter - spring motion tokens, a semantic haptics map, press feedback, quiet chrome with one rich moment per screen. Use for every UI task in this repository together with skills/ui-ux-excellence/SKILL.md.
---

# Tactile premium UI (Flutter)

Sources this skill is built from:
- Material 3 Expressive motion physics: https://m3.material.io/styles/motion/overview/how-it-works and specs https://m3.material.io/styles/motion/overview/specs
- Android haptics design principles: https://developer.android.com/develop/ui/views/haptics/haptics-principles
- Android haptics UX design (AOSP): https://source.android.com/docs/core/interaction/haptics/haptics-ux-design
- unslop by Damir Sokolovsky (@heydamir), https://github.com/heydamir/unslop, CC BY 4.0 - principles "quiet chrome, one rich moment, one signature detail".

Hard limits: no new dependencies without a written reason in memory.md; state only ValueNotifier/ChangeNotifier; never break existing widget keys used by tests; every change must pass `dart analyze`, `flutter test`, `flutter build apk --debug --target-platform android-arm64`.

## 1. Direction (do not redesign the brand)

- Product: fast offline Bible reader with quick reference input, notes and memorization.
- Character: calm, exact, warm.
- World: paper, ink, gilded page edges. The existing gold and silver metallic palette in `lib/ui/app_theme.dart` is the brand - keep it.
- Rich moment: the verse text itself and the gilded accents. Chrome (app bars, buttons, chips, lists) stays quiet: tinted neutrals plus one accent.
- Signature: the gold metallic accent, used sparingly (selected states, the primary action, the current verse) - never on every surface.
- Banned: glows, gradient text, emoji labels, pulsing decorations, random shadows, uppercase tracked labels, more than one accent per screen.

## 2. Motion tokens (single source of truth)

Create `lib/ui/motion.dart` with spring tokens taken from M3 Expressive (mass 1). Flutter has no M3 spring tokens, so convert damping ratio z and stiffness k to `SpringDescription.withDampingRatio(mass: 1, stiffness: k, ratio: z)`:

| Token | Use | ratio / stiffness |
|---|---|---|
| fastSpatial | buttons, switches, press, keypad keys | 0.6 / 800 |
| defaultSpatial | cards expanding, list items, sheets | 0.8 / 380 |
| slowSpatial | full-screen transitions | 0.8 / 200 |
| fastEffects | state layers, icon fill, label fade | 1.0 / 3800 |
| defaultEffects | container tone, cross-fade | 1.0 / 1600 |
| slowEffects | scrims, whole-screen fades | 1.0 / 800 |

For widgets that need a Curve + Duration (AnimatedContainer, AnimatedScale, AnimatedSwitcher), expose the official web conversions as `Cubic` curves: fastSpatial `Cubic(0.42, 1.67, 0.21, 0.90)` 350 ms; defaultSpatial `Cubic(0.38, 1.21, 0.22, 1.00)` 500 ms; slowSpatial `Cubic(0.39, 1.29, 0.35, 0.98)` 650 ms; fastEffects `Cubic(0.31, 0.94, 0.34, 1.00)` 150 ms; defaultEffects `Cubic(0.34, 0.80, 0.34, 1.00)` 200 ms; slowEffects `Cubic(0.34, 0.88, 0.34, 1.00)` 300 ms.

Rules:
1. Movement (position, size, scale, rotation, corner radius) uses spatial tokens and may overshoot. Color and opacity use effects tokens and never overshoot.
2. No hard-coded `Duration(milliseconds: ...)` or `Curves.*` in UI code after migration - use `AppMotion` tokens.
3. Gestures (drag, swipe, page drag) hand their release velocity to the settle spring; animations retarget from the current value, never restart.
4. One hero per transition moves on a spatial spring; everything else fades on an effects token. List entrance stagger 40 ms, capped at 6 items.
5. Reduced motion: when `MediaQuery.disableAnimationsOf(context)` is true, drop movement, scale and bounce, keep short fades (fastEffects).

## 3. Haptics map (meaning, not hardware)

Create `lib/ui/haptics.dart` with one semantic wrapper `AppHaptics` built on Flutter's `HapticFeedback` (no new package). Call sites name the meaning, never the hardware verb:

| Meaning | Flutter call | Where |
|---|---|---|
| `selection()` | `HapticFeedback.selectionClick()` | keypad keys, chips, tab/segment change, slider/page snap ticks |
| `tap()` | `HapticFeedback.lightImpact()` | primary buttons, opening a verse, toggling a bookmark |
| `confirm()` | `HapticFeedback.mediumImpact()` | save succeeded, import finished, verse added to a record |
| `reject()` | `HapticFeedback.heavyImpact()` | invalid input, failed save, destructive delete confirmation |
| `longPress()` | `HapticFeedback.heavyImpact()` | start of a long press (verse menu, drag) |

`HapticFeedback.vibrate()` is banned (buzzy legacy vibration).

Rules (Android principles: less is more, consistent, strength follows importance):
1. One haptic per committed event, fired on the commit frame, never inside an animation listener, `onEnd` callback or per-frame/per-item loop.
2. Fire on pointer-down for presses (latency), on result for async outcomes (save, import).
3. Rate-limit: drop a call that arrives less than 50 ms after the previous one.
4. A user setting "Тактильный отклик" (on by default) in settings disables all `AppHaptics` calls.
5. Replace every existing direct `HapticFeedback.*` call in `lib/` with `AppHaptics`.

## 4. Press and surfaces

- Every tappable surface (buttons, cards, list tiles, keypad keys, chips) gets press feedback: `ExpressivePress` (already in `lib/ui/widgets/expressive_press.dart`) migrated to spring tokens: press scale 0.96 for cards/tiles, 0.92 for small keys, released on fastSpatial.
- Ripples: keep Material ink, but use `InkSparkle` only if it is already used; otherwise `InkRipple`. Do not stack ripple + scale + color change all at once on small keys - scale plus haptic is enough.
- Shape: corner radii from a scale (8, 12, 16, 20, 28), pressed corners may morph 1 step smaller on fastSpatial.
- Elevation: tonal surfaces (`surfaceContainer*`), not drop shadows. One shadow level at most per screen.
- Spacing on a 4 dp grid; touch targets >= 48 dp.

## 5. Typography and reading

- Verse text: serif or high-quality reading face only if already bundled; otherwise tune the default: body 18-20 sp, line height 1.5-1.6, max line length ~70 characters on tablets via constrained width.
- Numbers that change (verse numbers in keypads, counters) use tabular figures (`FontFeature.tabularFigures()`).
- Hierarchy by size and weight, not by color; secondary text = `onSurfaceVariant`.

## 6. Transitions

- Page transitions: one shared `PageTransitionsTheme` using a custom builder: incoming page fades (defaultEffects) and slides up 24 dp (defaultSpatial); predictive back on Android stays enabled.
- Opening a verse from a list or the keypad: shared-axis feel - content fades through, the reference title moves as hero.
- Bottom sheets and dialogs: scale from 0.96 + fade on defaultSpatial/defaultEffects.
- Lists: new items animate in (AnimatedList / implicit), deleted items collapse on defaultSpatial with an undo snackbar.

## 7. Verification for every UI task

1. Widget test that the new behavior exists (e.g. AppHaptics called once per tap via a test hook, reduced motion disables scale).
2. No overflow at 360 dp width and at text scale 2.0.
3. `dart analyze`, `flutter test`, `flutter build apk --debug --target-platform android-arm64` green.
4. Record in memory.md: what changed, files, rejected alternatives.

## 8. Platform polish (added 2026-12-29)

- Edge-to-edge: backgrounds and scrolling content draw under transparent system bars; tappable UI stays inside insets; never place drag targets in system gesture areas. Source: https://developer.android.com/design/ui/mobile/guides/layout-and-content/edge-to-edge
- Predictive back: opt in on Android, use PopScope and the predictive back page transition so the back swipe previews the destination. Source: https://developer.android.com/guide/navigation/custom-back/predictive-back-gesture
- Loading: research is mixed on skeletons vs spinners (Viget 2017 found skeletons felt slower; Mejtoft et al. 2018 found no significant difference: https://dl.acm.org/citation.cfm?id=3232086). Rule: no indicator for waits under ~1 s (delay 400 ms before showing), skeletons only where the real layout is known and must match it exactly (no layout shift), inline progress for one-off actions, percent progress for long imports.
- Gestures: thresholds give one selection haptic when crossed; release hands velocity to the settle spring; always undoable.

## 9. Releases (user rules, 2026-12-29)

- Releases are automatic via tools/release.ps1 (patch bump, PR, merge, tag). Agents never commit, tag or release themselves.
- Release notes: Russian section first, then English.
- README starts with the "Скачать / Download" table; links use releases/latest/download/<version-less file>.
- Phones get the arm64 build only; the universal APK is only for GitHub releases.
