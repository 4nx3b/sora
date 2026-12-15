# WORKLOAD.md — what is in flight, what is done, what is next

Last updated: 2026-12-15 (the `flutter-rust-music` branch work).

## This branch's tasks

| # | Task | Status | Where |
|---|---|---|---|
| 1 | Port Mornye's plugin system (Rust) | Done before this branch | `rust/src/extensions/` (manifest, policy, QuickJS runtime, storage) — from the base branch |
| 2 | Extension install page (Dart) | Done before this branch | `lib/screens/extensions_screen.dart`, `lib/state/extensions_state.dart` |
| 3 | Repository browsing (registry.json) | **Done** | `lib/net/extension_repo.dart` (parse + fetch), repository UI in the extensions screen, saved-repos persistence (`extensions/repos.json`), `.mornye-ext` package unzip + install |
| 4 | YouTube Music home feed | **Done** | `innertube.browseHomeRequest`/`parseFeed`; `ProviderClient.homeFeed`; home screen renders the shelves (auto-fetch gated in tests) |
| 5 | Track radio / autoplay | **Done** | `innertube.radioRequest`/`parseRadio`; `ProviderClient.radio`; `PlayerController.startRadio`; Radio button on the track sheet |
| 6 | LRCLIB synced lyrics | **Done** | `lib/net/lyrics_client.dart`; `PlayerController.refreshLyrics`; fetched when the lyrics pane opens empty |
| 7 | Liquid glass surfaces | **Done** | `lib/design/liquid_glass.dart` (springs + squircle + pane), `FrostQuality.liquidGlass`, opt-in setting; NOTICE credit for al1h3n/liquid-rust |
| 8 | Replace Cymatic with a new style | **Done** | Kintsugi: `KintsugiPalette` tokens, `SoraColors.kintsugi`, brush-stroke icon family `lib/ui/kintsugi_icons.dart`, settings picker, DESIGN.md section |
| 9 | Every page adapts to every style | **Done by construction** | The glyph swap rides `SoraTheme.mode` inside `SoraIcon`; all screens already draw from tokens; contrast asserted in `test/kintsugi_test.dart` for all three surfaces |
| 10 | Tests for all of the above | **Done** | `test/kintsugi_test.dart`, `test/liquid_glass_test.dart`, feed/radio cases in `test/innertube_test.dart` + `test/provider_client_test.dart`, `test/extension_repo_test.dart`, `test/lyrics_client_test.dart` |
| 11 | Documentation | **Done** | README, DESIGN (Kintsugi + liquid glass sections), FEATURES statuses, AGENTS.md (new), this file, NOTICE |

## Verification

- Rust: `cd rust && cargo test` — unchanged Rust side; clippy `-D warnings`.
- Flutter: `flutter pub get && flutter analyze && flutter test` — 104 tests;
  new dep: `archive ^4.6.0` (unzip of `.mornye-ext` packages).
- CI on PR #2 (flutter-rust-music -> feat/flutter-rust-music-app): all three
  jobs green — Rust core, Flutter app, Android build (arm64-v8a release APK,
  8.8 MB, `libsora_core.so` verified inside). The APK is signed with a
  throwaway debug key until the `SORA_KEYSTORE_*` repository secrets are
  added; with them every build shares one signature and installs as an update
  (the same-signature route sora-private takes through its own keystore).

## Known gaps (next up, in order)

1. `flutter_rust_bridge_codegen generate` still not run in CI — builds use the
   in-memory fallback core; extensions therefore need the native lib, which
   the APK does bundle (`libsora_core.so`).
2. `audio_service` declared but not connected — no notification controls.
3. Per-extension provider priority sheet (Mornye's Provider Priority) —
   repositories install plugins, but the priority orderer is not built.
4. JioSaavn / Navidrome request builders.
5. Watch-next autoplay on queue end (the radio queue exists; auto-extend does
   not).
6. Downloads / offline pinning of remote tracks.

## The one design rule to keep

Any new style must be a full alternative with its own tokens, shape language
and icon family (see Kintsugi), asserted by tests — never a palette swap of
Paper. The rule is in AGENTS.md and DESIGN.md.
