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

## Third style: Kintsugi (selectable in Settings > Appearance > Style)

**Concept.** The potter's repair: a broken vessel put back together with
lacquer and a seam of gold. The app is the mended pot — dark lacquer ground,
kaolin-bright type, and one gold seam that marks what is current. It replaces
Cymatic entirely; nothing of Cymatic's slate/sand language survives. Paper and
Night stay; Kintsugi is a full alternative with its own tokens, its own shape
language and its own icon family, not a recolour.

### Colour (roles)

| Role | Value | Note |
|---|---|---|
| surface | `#171208` lacquer | the ground |
| surface raised | `#241d12` ceramic | panels, sheets |
| surface sunk | `#110b05` well | inputs, wells |
| text | `#f0e8d8` kaolin | >= 12:1 on every surface |
| text-2 | `#d8cbb0` aged paper | >= 9:1 |
| text-3 | `#a3927a` faded gilt | >= 4.5:1, asserted in tests |
| accent | `#c99a3f` gold | fills and rules: the seam, the playhead, the live mark |
| accent text | `#e8c268` bright gold | accent as type, >= 4.5:1 |
| accent wash | `#2e2410` | selected backgrounds |
| border | `#3a3122` fracture | hairlines |
| border strong | `#8a7a55` mended | control outlines, >= 3:1 |
| ok | `#9fbf7f` moss lacquer | status |

No gradients, no glow, no neon. Gold is used the way kintsugi uses it: one
seam at the break, never a fill that floods. Contrast targets are asserted in
`test/kintsugi_test.dart`, not trusted.

### Shape and elevation

- Depth is lacquer: layers of slightly different warmth, hairline fractures
  instead of borders, and the frost kept (header/sheet/veil tiers). No drop
  shadows.
- The current-item mark is the seam: a small gold dot (1.35px radius) set
  beside the stroke — on the selected row, the playing track, the active node —
  like lacquer pooled at a joint. Selected items are not flooded with fill.
- Posters keep 2:3 and sit in a thin fracture frame offset 4px.
- Radius: panels 14; marks are circles. The squircle corner of the liquid
  glass carries over when that treatment is on.

### Type

- Display keeps the serif roles (the app's faces); kickers and timecodes
  keep the mono. Kintsugi does not bundle fonts, per the pubspec rule.
- Letter-spacing loosens slightly on the display face (0.01em) — type sits
  on lacquer, not on paper.

### Icon family

A second icon set, drawn for this style (lib/ui/kintsugi_icons.dart): glyphs
as single brush passes — one unbroken gesture per stroke, round caps, weight
2px vs the drafting set's 1.5, deliberately imperfect geometry (a pause of
two ragged ticks, a search that is a lidded bowl, a home that is a thrown
vessel). Each glyph that marks a live state carries the gold seam dot. The
set swaps wholesale by theme mode (`SoraIcon` consults the theme), so every
screen in the app restyles without a change of its own. It is not a retrace of
the drafting set: no glyph shares a path with `icons.dart`. The mainstream
families (Phosphor, Lucide, Tabler) are geometric grid outlines; this one is
not, and no glyph in it exists in any of them.

### Motion

- Everything settles the way poured lacquer does: elements arrive by
  resolving from scattered opacity to rest on the design's ease and ladder
  (`Motion.*`), never bounce. Press feedback is a seam dot appearing at the
  touch point within 100ms.
- The liquid-glass springs (below) drive the sheet open/close in this style:
  `emerge` opens, `recede` closes — full speed on the first frame, an
  exponential landing, no overshoot, as iOS surfaces do.
- Reduced motion: everything holds its end state; the seam dot appears
  without animating.

### Not doing (Kintsugi)

- No gold gradients, no glow, no metallic sheen on the whole surface.
- No rounded cards with soft shadows, no emoji or sparkle icons.
- Not a reskin of Paper: it changes shape language, marks and icons, not
  only colours.

## Liquid glass (opt-in, all styles)

Settings > Appearance > Liquid glass, off by default. The frost's blur stays;
on top of it the pane takes the treatment derived from
al1h3n/liquid-rust (MIT OR Apache-2.0; see NOTICE):

- a squircle clip — continuous corners, Figma 60% smoothing, control points
  at `0.57858 x radius`;
- a lit 1px rim that takes its colour from the theme's text;
- an inner rim shadow along the bottom, where the bevel turns from the light;
- a specular arc upper-left and a faint counter-arc lower-right.

True lensing (Snell's-law refraction with per-channel dispersion) needs
liquid-rust's own wgpu renderer and cannot run inside Flutter's rasteriser;
the module keeps its springs (analytic, Apple duration/bounce terms,
interruptible, launch-to for surfaces) in Dart, and the module documents the
boundary honestly. `test/liquid_glass_test.dart` checks the springs against
the closed form and the squircle's geometry.
