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

## Second style: iOS (selectable in Settings > Appearance > Style)

Apple's Liquid Glass as the whole app's material, drawn by the liquidum
package (measured against UIKit; MIT, credited in NOTICE). Choosing the
style redraws everything — not a tint of Paper:

- **Surfaces**: every raised pane is a Glass (frosted, refracting, lit rim);
  sheets are real detented glass sheets (`showGlassSheet`), alerts and
  popovers are glass over the dimmed screen.
- **Controls**: UIKit's own switch, segmented control and buttons
  (`GlassSwitch`, `GlassSegmentedControl`, GlassButton faces) — the lens
  lifts under the finger, presses swell the glass.
- **Bars**: the bottom navigation is the floating Liquid Glass tab bar with
  the sliding lens (`GlassTabBar`); the mini player is a glass capsule.
- **Icons**: SF Symbols 27 — iOS 27's own set, via the flutter_sficon community pack — swapped wholesale in `SoraIcon`
  (`lib/ui/icons.dart`'s `_iosGlyphs`), so even the icons are UIKit's.
- **Type and colour**: the system font, Apple's system greys and system
  blue (tokens in `IosPalette`); dark mode is the inverted greys, and the
  glass follows the face.
- **Motion**: liquidum's own UIKit springs for every control; page pushes
  keep the app's fade with a slightly longer travel.

Paper keeps the drafting-paper language untouched: frost tiers, the ink
offset shadows, the stroke-drawn glyph set, Instrument Serif display faces.

### Not doing (iOS style)

No third-party "iOS themes"; no mixing — Paper widgets do not leak into the
iOS style and glass never layers over the Paper frost. When the style is up,
liquidum's widgets are used as-is with their defaults; the app does not
re-paint their internals.

## Two styles, one dark mode

Styles are `Paper` and `iOS`; dark mode is a toggle inside either one
(Paper's dark face is the old night edition; iOS's is the inverted greys).
There is no night or kintsugi *style* any more — both were removed; a saved
`night` maps onto Paper + dark mode on the next start.

## Liquid glass (the earlier port) — removed

The opt-in liquid-glass treatment ported from al1h3n/liquid-rust
(`lib/design/liquid_glass.dart`, `FrostQuality.liquidGlass`) is gone. The
iOS style above is Liquid Glass for real, from a package measured against
UIKit, and it covers every surface rather than layering on the frost.
