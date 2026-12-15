# Sora — design direction

**Concept.** A field notebook for listening: warm drafting paper and ink from the
v3rsi0n site, with every floating surface (player, nav, sheets, overlays) rendered as
frosted glass over the artwork beneath it. Paper below, glass above, one vermilion mark.

Source of truth: `4nx3b/Vercel-Website` `src/index.css`. Tokens, type, spacing, radii and
motion are carried over verbatim; both of its themes ship (light `paper`, the `night
edition`), frosted in both, with a circular theme reveal mirroring its View Transition.

## Colour (roles, both themes)

| Role | Light (paper) | Night | Contrast on surface |
|---|---|---|---|
| surface | `#f3efe6` paper | `#12110e` | — |
| surface raised | `#f8f5ee` card | `#1f1d18` | — |
| surface sunk | `#e9e3d5` | `#1b1a15` | — |
| text | `#14130f` ink | `#f3efe6` | 15.8:1 / 15.1:1 |
| text-2 | `#3a372f` ink-soft | `#d6d0c2` | 10.4:1 / 10.9:1 |
| text-3 muted | `#6f6a5d` graphite | `#a39d8e` | 4.9:1 / 6.3:1 |
| accent (mark) | `#ff4a1c` vermilion | same | fills/rules only |
| accent text | `#b8300c` | `#ff8a6b` | 5.3:1 / 7.4:1 |
| status ok / err | `#4f7a3a` / `#b8300c` | `#9bd17b` / `#ff8a6b` | ≥4.5:1 |
| border / strong | `#d8d0bf` / `#8a8475` | `#3a372f` / `#6f6a5d` | ≥3:1 strong |

Vermilion is a *mark*, never a gradient and never a glow: the playhead, the live bar, one
italic word. Accent text (`vermilion-ink`) is used for any vermilion on paper as type.

## Type

- Display: **Instrument Serif** — titles, now-playing track, section leads.
- Sans: **Geist** — all UI text.
- Mono: **Geist Mono** — kickers (`0.18em`, uppercase), timecodes, durations, tabular nums.
- Scale (px): micro 10.5 · xs 12 · sm 13 · md 14 · lg 16 · lede 19 · title 24 · page 34 · display 48 · hero 64.

## Spacing, radius, elevation

- 4px base: 4 · 8 · 12 · 16 · 20 · 24 · 32 · 40 · 48 · 64. Gutter 20 (32 ≥768px).
- Radius: xs 4 · sm 8 · md 10 · lg 14 · xl 18. Posters 10, glass sheets 18, pills 999.
- Two elevation languages: **ink offset** (`6px 6px 0` ink, `3px 3px 0` small) for pressed,
  tactile controls on paper; **glass** (1px hairline + inner top highlight + blur) for
  floating surfaces. No soft grey drop shadows anywhere.

## Frosted glass (the one effect, used deliberately)

Three tiers, so blur is never free: `header` 14px (nav, app bar) · `sheet` 28px (player,
queue, dialogs) · `veil` 40px (full-screen player backdrop, over the artwork only). Each
is a tinted scrim at 72–86% + hairline + a 1px top highlight. Blur is clipped to the
surface, drawn once per surface behind a `RepaintBoundary`, and dropped to a flat tint on
low-end devices and under reduced motion/transparency.

## Motion

One ease — `cubic-bezier(0.22, 1, 0.36, 1)` — and the site's ladder: 120 / 180 / 240ms
interaction, 400 swap, 560 enter, 750 reveal, 900 hero; stagger 70ms. Pieces, by job:
waveform behind the now-playing (the only continuous loop, paused off-screen and when the
app is backgrounded, with a pause control), kinetic display headline on the featured title,
a pinned horizontal story for the editorial shelf, glass cards with a passing reflection,
3D-press transport buttons, skeleton shimmer shaped like the content. Shared-element
artwork from poster to full player. Under reduced motion every piece holds its end state.

## Not doing

- No purple/indigo gradients, gradient headline text or blurred blobs behind a hero.
- No identical rounded cards with one soft shadow; hierarchy comes from size and material.
- No Inter/Space Grotesk, no tracked caps eyebrow over every heading, no 01/02/03, no
  bounce or elastic easing, no emoji icons, no hover-lift on everything.

## Third style: Cymatic (selectable in Settings > Appearance > Style)

**Concept.** Sound made visible. Sand on a vibrating plate settles into Chladni figures: the
nodes stay still, everything else moves. The app is the plate: slate ground, sand-fine type, one
cool mineral accent, and structure drawn as rings and node lines instead of cards and shadows.
Paper and Night stay; Cymatic is a full alternative with its own tokens, not a recolour.

### Colour (roles)

| Role | Value | Note |
|---|---|---|
| surface | `#1d2226` slate | the plate |
| surface raised | `#262c31` | panels, sheets |
| surface sunk | `#171b1e` | wells, inputs |
| text | `#ece3cf` sand | target >= 12:1 on surface |
| text-2 | `#c9c1ae` | target >= 9:1 |
| text-3 muted | `#9aa3a6` | target >= 4.5:1, asserted in tests |
| accent (node) | `#7fd3e0` mineral | rings, playhead, active node; fills and rules |
| accent text | `#a6e4ee` | accent as type |
| border / strong | `#353d43` / `#7d878c` | strong >= 3:1 |
| ok | `#9fd8a3` | status |

No gradients, no glow, no neon: the accent is a mid-light mineral tone used as a line, never a
halo. Contrast targets are asserted in `test/design_system_test.dart`, not trusted.

### Shape and elevation

- Structure is lines, not boxes: hairline node lines divide content; selected and current items
  are marked by a ring (1.5px accent circle or arc) rather than a filled pill.
- Radius: 0 for panels (plates are cut, not rounded), full circle for marks. No drop shadows;
  depth comes from the raised slate and the frost, which Cymatic keeps (header/sheet/veil tiers).
- Posters keep 2:3 but sit inside a thin ring frame offset 4px, like an etched plate.

### Type

- Display: a condensed grotesque set wide-tracked in lowercase (falls back to system condensed
  faces; no font files are bundled, see the pubspec rule).
- Text: the existing sans roles. Mono for timecodes, unchanged.

### Motion

- One continuous piece: a Chladni-figure background behind the now-playing view, drawn on the
  GPU, its mode changing with the track; paused off-screen, when backgrounded, under reduced
  motion (still frame), and with a visible pause control.
- Everything else settles: elements arrive by resolving from scattered grain opacity to rest on
  the design's ease and ladder (`Motion.*`), never bounce. Press feedback is a ring that
  contracts onto the control within 100ms.
- Reduced motion: rings appear without contracting, the background holds one figure.

### Not doing (Cymatic)

- No purple/violet, no neon on black, no blurred blobs, no gradient text.
- No rounded cards with soft shadows, no tracked caps eyebrows, no emoji or sparkle icons.
- Not a reskin of Paper: it changes shape language and the current-item mark, not only colours.
