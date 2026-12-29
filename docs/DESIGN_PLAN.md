# Design plan v2 (visual layer)

Why F10–F23 are barely visible: they changed motion, haptics, back gesture,
loading/empty states. None changed color, type, layout or the main screen.

## Findings on the home screen (phone, 1.8.5)
1. Beige on beige: background, cards, keys share one hue; no accent, low depth.
2. Weak hierarchy: placeholder "Код книги" is the largest text on screen.
3. App bar: 4 icons + menu, one disabled grey; competes with content.
4. Recent chips clipped at the edge with no fade; heights differ from card.
5. Empty middle third (decorative waves) while the keyboard is cramped.
6. Keys flat, one tone; backspace different style; digits look like letters.
7. Inconsistent margins (16/20/24) and radii.

## Queue (one stage per task)
- D1 Design tokens: palette with one ink accent (deep red-brown or indigo),
  3 surface levels, 4/8 spacing scale, radius scale, elevation. Contrast >= 4.5.
- D2 Typography: serif for verse text (e.g. bundled Literata/PT Serif, OFL,
  explain dependency), sans for UI; type scale; tabular digits for refs.
- D3 Home layout: input field as hero with real value styling, placeholder
  muted; move keyboard up, remove dead space; scheme card collapsible.
- D4 App bar: search + records visible, rest to overflow; no disabled icons.
- D5 Keyboard: key press states (scale + tone), digits row distinct,
  backspace/OK as accent actions, 48dp+ targets, long-press preview.
- D6 Recent chips: edge fade, equal heights, horizontal snap.
- D7 Reader: line length 60-70 chars, line-height 1.5, verse numbers as
  superscript accent, chapter title display style, paper/dark/sepia themes.
- D8 Dark theme pass with real tonal surfaces (not inverted beige).
- D9 Icon set consistency (one weight, rounded) and custom app icon refresh.
- D10 Golden screenshot tests for 5 key screens (phone + tablet) to keep it.

Each task: before/after screenshot on HA228AJF in memory.md.
