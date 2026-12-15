# WORKLOAD.md — what is in flight, what is done, what is next

Last updated: 2026-12-15, evening (the `flutter-rust-music` branch, second
round).

## This round's tasks (the user's five asks)

| # | Task | Status | Where |
|---|---|---|---|
| 1 | iOS style: liquidum's Liquid Glass everywhere — nav bar, mini player, sheets, dialogs, popovers, icons, controls, interactions | **Done** | `lib/design/ios_glass.dart`, iOS branches in `FrostPane`/`SoraIcon`/`SoraSwitch`/`SegmentedChoice`/`SettingGroup`/`PressButton`/`SoraNavBar` (`GlassTabBar`) and the detail sheet (`showGlassSheet`); style picked in Settings > Appearance |
| 2 | Settings persist across restarts | **Done** | `lib/state/settings_store.dart` (settings.json, coalesced writes), `SettingsController.restore/save`; read in `main()` before the first frame |
| 3 | Night and Kintsugi styles removed; dark mode is a toggle inside what remains | **Done** | `ThemeMode { paper, ios }`, `SettingsController.dark`; old saved `night` maps to paper + dark |
| 4 | Extensions install reworked — no direct-URL fields; repository link (GitHub page or registry URL, resolved as Mornye's Repo tab does) or a downloaded package file | **Done** | `registryCandidates` + `jsdelivrMirror` in `lib/net/extension_repo.dart`; `ExtensionsController.addRepository/installFromFile`; extensions screen rebuilt around the two ways in |
| 5 | YouTube Music account: Google sign-in (accounts.google.com in a WebView, cookies kept), streams that play, history / liked songs / playlists | **Done** | `lib/net/ytm_auth.dart` (SAPISIDHASH + persistence), `lib/screens/ytm_signin_screen.dart`, `lib/screens/ytm_account_screen.dart`; ANDROID_MUSIC-with-cookies playback chain in `ProviderClient.resolve` (unauthenticated player is LOGIN_REQUIRED now); library parsers in `innertube.dart` |
| 5b | CI compiles faster | **Done** | Gradle cache (`gradle/actions/setup-gradle`), pub cache keyed on pubspec.yaml, shared Rust cache prefix; Flutter pinned 3.50.x (liquidum needs 3.47+) |
| 6 | Mornye's page switching and player expand/collapse in the Paper style | **Done** | fade-through tabs in `lib/app.dart` (`_Screens`), spring open/close of `PlayerSheet` (`SoraSprings`, `springTo` in `lib/design/motion.dart`) |
| 7 | Tests | **Done** | `test/settings_persistence_test.dart`, `test/ytm_auth_test.dart`, `test/registry_location_test.dart`, `test/innertube_auth_test.dart`; kintsugi/liquid-glass tests removed with their features; shell test follows the dark-mode rename |
| 8 | Docs | **Done** | This file, README, DESIGN, FEATURES, AGENTS.md (liquidum + Mornye GPL motion credits), NOTICE |

## Why playback had to become signed-in

Unauthenticated `player` calls on every InnerTube client — ANDROID_VR, IOS,
ANDROID_MUSIC, WEB_REMIX, TVHTML5 — were probed live and all answer
`LOGIN_REQUIRED` today ("Sign in to confirm you're not a bot"). Search and
browse still work signed out, but the stream URLs do not. The account's
cookies (with SAPISIDHASH `Authorization`) are what the ANDROID_MUSIC client
needs to answer with direct audio URLs again, so the sign-in is also the
playback fix: the resolve chain asks ANDROID_MUSIC and IOS with the session
first and only then tries the no-login clients.

## Verification

- Rust: unchanged this round; `cd rust && cargo test`, clippy `-D warnings`.
- Flutter: `flutter pub get && flutter analyze && flutter test` — 104 tests;
  new deps: `liquidum ^1.1.0` (iOS style), `webview_flutter ^4.14.1`
  (sign-in), `file_picker ^13.6.3` (install-from-file), `crypto ^3.0.6`
  (SAPISIDHASH).
- **CI run #52 on `flutter-rust-music` (9c631fe) is green end to end**: Rust
  core, Flutter app (104 tests), Android build — arm64-v8a release APK,
  10.2 MB, `libsora_core.so` verified inside, INTERNET permission now in the
  generated release manifest. The fix cycle it took, for the record: the
  manifest-permission sed had to stay on one YAML line; analyze then caught
  the file_picker 13.x API change, the RepeatMode name clash with Flutter
  3.50's widgets, two apostrophes, and a few unused imports; the settings
  store's coalesced writes needed real completion semantics before the
  persistence test could await them; the release lint on
  webview_flutter_android crashed under JDK 17 (it calls a Java 21 API), so
  the Android job runs JDK 21 and skips `lintVital` on plugin modules.

## Known gaps (next up, in order)

1. `flutter_rust_bridge_codegen generate` still not run in CI — builds use the
   in-memory fallback core; extensions therefore need the native lib, which
   the APK does bundle (`libsora_core.so`).
2. `audio_service` declared but not connected — no notification controls.
3. The YouTube Music account's playlists open, but songs are not yet "saved"
   back to the account (no like/rate action on the player).
4. JioSaavn / Navidrome request builders.
5. Watch-next autoplay on queue end (the radio queue exists; auto-extend does
   not).
6. Downloads / offline pinning of remote tracks.

## The one design rule to keep

Any new style must be a full alternative with its own tokens, shape language
and icon family (Paper has its drafting set, iOS has Cupertino's), asserted by
tests — never a palette swap of Paper. The rule is in AGENTS.md and
DESIGN.md.
