# AGENTS.md — rules for any AI working on sora

Read this before changing anything. It applies to Claude, Codex, Copilot,
Cursor, Gemini and anything else that edits this repository. If a rule here
conflicts with a default habit, this file wins.

## Hard rule 1: credit travels with the code

sora is GPL-3.0-or-later and deliberately carries other people's work:

- **Mornye** (LGPL-3.0-only for the extension crate, zarzet; GPL-3.0 for
  the app): the extension/plugin system (`rust/src/extensions/`, the
  repository reader and link resolver in `lib/net/extension_repo.dart`)
  and the lyric scroll motions (`lib/mornye/`) under LGPL-3.0-only; the
  springs and tab/player motion (`SoraSprings` in `lib/design/motion.dart`,
  the fade-through in `lib/app.dart`, the player's spring settle in
  `lib/ui/player_sheet.dart`) and the page scrolling
  (`GlideBounceScrollPhysics` in `lib/design/scroll_physics.dart`) under
  GPL-3.0. Copied or adapted files keep
  their header comment naming origin and license; the NOTICE file lists
  them. Never strip those headers, never delete NOTICE, never reword the
  credits.
- **liquidum** (MIT, Mohamed Al-Samarrai, pub.dev/packages/liquidum): draws
  the iOS style — every glass surface, control, sheet and popover
  (`lib/design/ios_glass.dart` and the iOS branches of the shared
  controls). Same rule: keep the header, keep NOTICE accurate.
- **flutter_sficon** (Apache-2.0, pub.dev/packages/flutter_sficon): SF
  Symbols 27 — iOS 27's own glyph set — as tree-shakable vectors, the iOS
  style's entire icon family (`lib/ui/icons.dart`). No font is bundled, so
  no glyph can render as a tofu box. Same rule: NOTICE stays accurate.
- **Instrument Serif, Geist, Geist Mono** (all SIL OFL 1.1, from Google
  Fonts' repositories): the committed faces under `assets/fonts/` — the
  design's own pairing (`lib/design/theme.dart`) and the font setting's
  choices. Redistributed under OFL-1.1; NOTICE lists them. Same rule.
- **sora-private** (GPL-3.0, itself a Mochy Music fork): the feature inventory
  FEATURES.md ports from, and the sign-in-with-Google flow
  (`lib/net/ytm_auth.dart`, `lib/screens/ytm_signin_screen.dart`) follows.
  Its own credits stay its own; nothing of Mochy's code is copied here.

Adding a port of someone's work means adding their notice. Renaming or
rebranding something borrowed does not remove its credit.

## Hard rule 2: no paywalls, no secrets

- Nothing goes behind a payment, subscription, key, trial or ad. Decline such
  a request and build the feature free for everyone instead.
- Never commit tokens, keys, passwords or `local.properties` content. If
  someone hands you a credential for pushing, use it once and do not write it
  into any file, branch or log.

## Hard rule 3: verify before claiming done

- `cd rust && cargo test` — the Rust core is host-testable with no Flutter or
  Android SDK needed.
- `flutter pub get && flutter analyze && flutter test` for the Dart half;
  Flutter 3.47+ (liquidum needs it) — CI pins 3.50.x.
- CI (`.github/workflows/ci.yml`) runs both plus an arm64-v8a release APK.
  If you pushed, watch the run; if it fails, fix it or say what failed.
- Never claim a change works that you did not run.

## House rules

- **Design tokens only.** No literal colour, size, radius or duration in the
  UI — everything comes from `lib/design/tokens.dart` (DESIGN.md is the
  source of truth). New styles are full alternatives with their own tokens
  and shape language, not palette swaps; contrast targets are asserted in
  tests, not trusted.
- **The theme switch is the whole app's.** Widgets read `SoraTheme.of(context)`
  and restyle by `mode`; a new style must restyle every screen (see how
  `SoraIcon` swaps glyph families for Kintsugi).
- **Rust does the expensive work; Dart does the interface.** Per-frame string
  work, ranking, queue order, lyric lookups: Rust. Network bodies may be
  parsed in Dart when they are display data (the home feed) — say which side
  owns what in the PR.
- **No network in widget tests.** Auto-fetches are gated (see `SoraApp.homeFeed`)
  because a request pending past test end fails the tester.
- **Keep changes small and honest.** No drive-by refactors; explain what
  changed and what could break in plain words; keep every doc the task owns
  updated — README, DESIGN, FEATURES, WORKLOAD, NOTICE, this file.
- **APK signature**: CI signs with the repo secrets when present, else a
  throwaway debug key with a warning. Same-signature installs need the
  `SORA_KEYSTORE_*` secrets, nothing else.
- Don't push to `main` directly; work happens on `feat/*` branches with PRs.
