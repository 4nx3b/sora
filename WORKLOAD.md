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
and icon family (Paper has its drafting set, iOS has SF Symbols 27), asserted by
tests — never a palette swap of Paper. The rule is in AGENTS.md and
DESIGN.md.

---

# Round three — the iOS style's light face, its icons, and its speed

Last updated: 2026-12-15, night. Filed after the user ran round two's build:
iOS style in light mode was near-unreadable, the icons were tofu boxes, the
popups were as bad, and the app lagged. Five asks, all addressed here.

| # | Ask | Diagnosis | Fix |
|---|---|---|---|
| 1 | Light mode is bad; icons don't render; use iOS 27 icons (a community pack) | Two root causes, not styling. (a) Every iOS-style icon was `Icon(CupertinoIcons.x)` — but `cupertino_icons` was never a dependency and `uses-material-design: false`, so the Cupertino icon font was never in the APK: every glyph drew as tofu. (b) liquidum's glass follows the *system* appearance by default; a light app on a dark-mode phone rendered dark charcoal glass under light-mode ink — the whole look the screenshots showed. | (a) Icons are now SF Symbols 27 — iOS 27's own set — via the community pack **flutter_sficon** (`pub.dev/packages/flutter_sficon`, Apache-2.0): tree-shakable *vector* icons, no font to bundle, nothing can render as tofu. `lib/ui/icons.dart` swaps the glyph map; the tab bar hands the symbols to `GlassTabBar` directly. (b) Every `Glass` the app creates is pinned to the style's own face (`Glass(brightness:)`); sheets/alerts/popovers — glass the app does *not* create — get their content re-skinned by `IosSheetFace` (on `GlassBrightness`) to the face that glass actually took. The status bar follows the app's face too (`AnnotatedRegion<SystemUiOverlayStyle>`; the white clock digits on the light background are gone). iOS label/secondary/tertiary inks lifted (0x99→0xA8, 0x4D→0x66) for the sizes this app sets them at. |
| 2 | Liquid glass tuning with live previews, exactly like Mornye's settings | Mornye's appearance page renders a mini scene of the app's own components over a sample backdrop, live. | Settings > Appearance > **Liquid glass** (iOS style only): a live preview card — the featured release's mini player and a transport row of round glass over a dense cover-colour gradient, all the app's real `IosGlassPanel` surfaces — plus tint swatches (Default/Blue/Teal/Amber/Rose/Graphite), tint-strength and corner-radius `GlassSlider`s. Every change rides `SoraTheme` (tint, tintStrength, radiusScale), applied once in `IosGlassPanel`, so the whole app retints as the slider moves. |
| 3 | The app lags | Three measurable costs: every glass piece read the screen *separately* for its frost; the waveform's ticker `setState`d per frame (60–120Hz) for a 0.06Hz wave; and the sheet's scrim blurred the whole screen *under* the glass sheet that was already frosted. Two liquidum-doc rules were also being broken: the mini pill's glass sat under an `Opacity`, and the cards' sheen wrapped glass in a `ShaderMask` — both break glass's root-layer painting. | (1) The pages are wrapped in `GlassBackdrop` (liquidum's own mechanism: *all* glass over one backdrop reads the screen once — "keeps a page with many glass smooth"). (2) The waveform repaints at 30Hz, more than the motion needs. (3) The scrim is a plain dim in the iOS style — no second blur under the sheet. (4) The mini pill shows/hides instead of fading under iOS (no `Opacity` over glass); the cards' sheen is skipped there (no `ShaderMask` over glass). |
| 4 | Everything else in light mode | — | Covered by 1b and 1d above: pinned glass faces, face-following popup ink, status bar, stronger inks. |

New dependency: `flutter_sficon ^2.0.0` (SF Symbols 27, Apache-2.0 — NOTICE
updated). No Rust changes. Settings schema gained `glassTint`,
`glassTintStrength`, `glassRadiusScale` — old files restore with the default
(untinted, ×1.00) glass; the persistence test still passes untouched.

## Known gaps (carried)

The six gaps below the fold above still stand, in that order.

## Verification (round three)

- flutter analyze caught two things on the first push, both in the new icon
  code, both fixed on the follow-up commit: `SFIcon` takes an **IconData** —
  the flutter_sficon constants are IconData the package renders as vectors —
  so the glyph map carries IconData, not dynamic; and SF Symbols' broadcast
  symbol is really `antenna.radiowaves.left.and.right` (`sf_…left_and_right`)
  — the plain `.left.right` form does not exist. Every other symbol name in
  the map was confirmed against the package source before the second push.
- **CI run on 884bf6c is green end to end**: Rust core, Flutter app (analyze +
  tests), Android build. Both pushes' runs on the branch — 49556360050 and
  49556379713 — completed successfully.
- Every liquidum API this round adds was verified against the package source
  (Glass's `brightness`/`tint`/`radius`, `GlassBackdrop`, `GlassBrightness`
  as `ValueWidgetBuilder<double>`, `GlassSlider`'s 0–1 defaults,
  `showGlassSheet`'s detents) rather than assumed.

---

# Round four — the settings page's speed, the standing glass's colour, Mornye's bounce, and the extensions' two ways in

Last updated: 2026-12-15, night. Filed after the user ran round three's
build: the settings page still crawled in the iOS style, the nav bar's and
mini player's background colour changed as the page scrolled, there was no
bounce in the page scroll, and extensions still would not install by link or
by file.

| # | Ask | Diagnosis | Fix |
|---|---|---|---|
| 1 | The settings page is extremely laggy in the iOS style | Two standing costs. (a) `GlassTabBar` samples the backdrop under it every 50ms — and the sample area's luma changes as the list scrolls, so the shared `GlassBackdrop` snapshot was re-drawn and read back every 50ms on every screen of the app, scrolling or not. (b) Every `SettingGroup` was a `Glass` panel; glass in a scrolling list re-frosts every frame, and a settings page carries ~7 of them plus a dozen glass switches and sliders. | (a) The standing glass no longer reads the pages at all: a **constant band** of the theme's own surface — the strip the mini player and nav bar sit in — is the glass's own `GlassBackdrop` (lib/app.dart). Its content never changes, so its snapshot is drawn once and cached: the 50ms read-back churn is gone entirely, on every screen. (b) In the iOS style a `SettingGroup` is now an opaque card, as UIKit's own settings lists draw them — glass belongs to the bars and sheets, not to a scrolling list. The Liquid glass corner-radius setting still shapes the card. The controls stay glass (a switch's lens is a small, cheap raster pass). |
| 2 | The nav bar's and mini player's background colour changes when the page scrolls; it should be constant per theme | liquidum's UIKit behaviour, working as designed: glass up to 64pt follows what is behind it — `GlassTabBar` adapts its face (and its colour inputs) to the backdrop's luminance, and `Glass(brightness:)` pins the face but not the colour inputs. The pill's and bar's zone read the *scrolling pages*. | The constant band (above) is what both read now: constant colour in the light theme, constant in the dark, whatever scrolls past. The tab bar is also pinned (`adaptive: false`) so its face never flips, and the mini player's glass was already pinned. The band exists in both styles: Paper's frost frosts it just the same. |
| 3 | Bounce physics in the page scroll, dynamic by scroll speed, like Mornye | Mornye's own physics (`lib/theme/app_scroll_physics.dart`, GPL-3.0): Android's glide between the ends of a list, handing the velocity it still carries into the bounce's spring at the end — so a slow flick nudges the edge and a fast one rides deep into it. | Ported to `lib/design/scroll_physics.dart` (`GlideBounceScrollPhysics` + the glide-then-bounce simulation; NOTICE credited) and applied app-wide through `WidgetsApp`'s `scrollBehavior` (`SoraScrollBehavior`), so every page and every pushed screen glides and bounces. Under reduced motion the bounce is dropped. The poster shelves keep their snap physics. |
| 4 | Extensions still cannot be added — links do not work, and the file manager will not select the file | (a) The link parser required the exact `https://github.com/` prefix, but the screen's own example shows the bare `github.com/...` form — a scheme-less paste died as "not a URL". (b) `FilePicker.pickFiles(type: custom, allowedExtensions: [.mornye-ext, .sflx, ...])`: Android's file manager greys out files whose extension it cannot map to a MIME type — `.mornye-ext` and `.sflx` — so every package was unselectable. (c) raw.githubusercontent.com (and jsDelivr after it) is unreachable on some networks, and there was no third host. | (a) `normalizeRepositoryInput`: `github.com/o/r` and `www.github.com/o/r` get their scheme and lose the `www.`. (b) The picker is `FileType.any` — anything can be chosen; the package is validated when opened (`_unpack` demands a zip with a manifest and a script). (c) A third host in the chain: api.github.com's contents endpoint (`githubApiTwin`), for both the registry and the package bytes — a different host with different DNS from both of the first two. |

New files: `lib/design/scroll_physics.dart`, `test/scroll_physics_test.dart`,
`test/ios_shell_test.dart`. No new dependencies; no Rust changes; the
settings schema is untouched.

## Known gaps (carried)

The six gaps under the fold above round two still stand, in that order.

## Verification (round four)

- The Mornye physics port is line-faithful to
  `lib/theme/app_scroll_physics.dart` (verified against the cloned source),
  and its behaviour is asserted: a flick glides and settles inside the ends;
  the list bounces past its end and springs back; a four-times-faster flick
  bounces at least half again as deep.
- The band is asserted by `test/ios_shell_test.dart`: it exists, in the
  theme's own surface colour, tall enough for the standing glass's zone, and
  it — not the pages — is the `GlassBackdrop` in the iOS shell.
- The link normalization and the api.github.com twin are asserted in
  `test/registry_location_test.dart`. CI runs analyze and the whole suite
  again; watch the run before calling this round done.

## Verification (round four, addendum)

- The first push's analyze failed on two of mine: `WidgetsApp` has no
  `scrollBehavior` parameter (that is MaterialApp's) — the scrolling is
  configured by a `ScrollConfiguration` wrapping it instead — and the
  awaited `_adopted` returns. Fixed on the follow-up, with a stray
  unterminated comment that had slipped into app.dart after that.
- The deeper-bounce test then measured what the finger's drag bought, not
  the fling's speed (both flicks rode the same 300px drag into the end, so
  the depths differed by only 1.26x). It now parks the list inside its
  ends and flings back toward the top, so the release happens in range and
  the glide alone hands its speed into the bounce.
- The iOS shell test surfaced a real bug, found by the crash it threw:
  `RenderIndexedStack` does not implement `paintsChild`, so liquidum's
  "is it drawn" walk read the hidden settings page as drawn, and the glass
  on it (the Liquid-glass preview card) kept sampling a backdrop that had
  never painted — a null layer on every 50ms read. On the device that is a
  silent error and a wasted sample; in the test it failed outright. The
  pages of the tabs not shown are now `Offstage` (`RenderOffstage` answers
  `paintsChild` correctly), so the hidden page's glass sleeps.

- **CI run on 4620560 is green end to end**: Rust core, Flutter app (analyze +
  112 tests), Android build — arm64-v8a release APK, 10.3 MB, with the core
  verified inside. The fix cycle: WidgetsApp's scrollBehavior, the awaited
  adoptions, the stray comment, then the Offstage fix and the truer bounce
  measurement.

## Round five: the glass sees through again, the plugins answer, the settings card glows

What the device showed after round four, and what this round does about it:

- **The content no longer showed behind the navigation bar and the mini
  player.** The constant band round four put under them was an opaque strip,
  which hid the scrolling pages from the glass. It is gone: the standing
  glass frosts the pages themselves again (content visible through the
  blur), while each surface's *face* stays pinned to the style's own light
  or dark one (`adaptive: false`), so the bar's colour is constant per
  theme — the two asks meet: see-through glass, constant colour.
- **An extension installed from a file did nothing.** It never could: the
  plugin loaded but nothing called it, and its `http`/`fetch` calls were
  queued forever (the runtime had no way for Dart to answer them, and the
  host returned the reply as a JSON string where Mornye's prelude expects
  an object). This round builds the missing half:
  - the runtime answers a request **by its content** — a replay of the
    provider call is served from the answered store — and hands the reply
    over as Mornye's own host does (status/headers/body, a byte array on
    the `fetch` path, with `decodeBuffer`/`parseJSONBuffer` to read it);
  - `ext_pending_requests` reports only the still-unanswered, each with
    its log index, and the new `ext_reply` answers them;
  - a Dart pump replays the call, sending each pending request over the
    platform HTTP client, until it stops asking for new network;
  - the plugin's `searchTracks` joins the app's search results
    (`ext:<slug>:<id>` tracks), and the player asks its plugin for the
    stream (`getTrack` → `external_urls`/`preview_url`).
- **The settings layout**: the old glass card is back as it looked but not
  as it cost — opaque, with the Liquid Glass corner radius and, on by
  default, the glow (a luminous rim and the soft outer light), and a new
  **Glow** toggle (Settings > Appearance > Liquid glass > Glow) to turn
  that glow off for the flat card. No backdrop glass is rendered behind
  the list; it was invisible there and it is what made the page crawl.

Tests: the replay protocol in `rust/src/extensions/runtime.rs` (queued →
answered → replayed search completes), the glow toggle in the settings
persistence round trip, and the iOS shell test now asserting the band is
*gone* and the pages sit under the standing glass. CI runs the rest.

## Verification (round five, first fix cycle)

- Clippy: `RequestKey` was private under the public `HostState::answered` —
  it is public now (with its own doc note). The Rust tests had already
  passed on the failing run, including the new replay-protocol test.
- Analyze: `utf8.decode` takes `allowMalformed`, not `allowInvalid`. Fixed.

## Round six: the FEATURES.md backlog

The user's ask: *Look at FEATURES.md and add these options one by one. Don't
stop until everything is done adding.* Everything "Planned" that could be
built honestly, was — with the statuses rewritten to what now runs.

### The Rust half (commit a6d72c7)

- **Providers**: JioSaavn (the public api.php — search.getResults,
  song.getDetails, the DES-ECB media URL decrypted with the key every client
  ships), SoundCloud (api-v2 search/streams), the user's provider order
  (`set_order`, ties in the merge resolving by it), and InnerTube search
  suggestions (music/get_search_suggestions, renderer-name agnostic).
- **Lyrics sources**: KuGou (krc.kugou.com search/download, the XOR+gzip
  `.krc` decrypt, KRC→LRC), Musixmatch (matcher/richsync/plain behind the
  user's token), Genius (API search + the song page's lyrics markup).
- **Playback**: the preload planner (which upcoming tracks to resolve when).
- **Audio Lab**: BS.1770-4 gated integrated loudness with the ITU-exact
  K-weighting (the DeMan shelving form — verified against the spec's own
  coefficient table to every digit: a full-scale 997 Hz sine reads −3.01 LUFS
  in the test), a 4x-oversampled true peak, a Hann-FFT octave spectrum, and
  Symphonia decoding (m4a/AAC, MP3, FLAC, OGG, WAV — new deps `des`, `flate2`,
  `base64`, `symphonia 0.5.4`). AutoEq graphic rows parsed to the ten ISO
  bands.
- **Export**: WebM/Opus→Ogg remux (EBML walk with id/size vints handled
  separately — block track numbers are marker-included ids, not sizes; the
  OpusHead preserved, granules from each packet's TOC with the real config
  table, the Ogg CRC), FLAC-in-MP4→bare FLAC (the stsz/stsc/stco sample
  table), and MP4 ilst tags (moov rebuilt at the end with a free box of the
  old size keeping every chunk offset true) + Ogg Vorbis comments. Files
  cross as paths, so megabyte audio never rides the JSON bridge.

`cargo test` on the crate: 146 passing (110 of them the backlog's), clippy
`--all-targets -D warnings` clean, rustfmt applied. All of this ran locally
(rustc 1.100.1, matching CI's stable) before it was committed.

### The app half (commit 000af57)

- **Search**: every enabled source in the user's order — the merge then
  ranked once through the core; suggestions as tappable chips while typing;
  any provider's stream resolved (JioSaavn's DES media URL, SoundCloud's
  progressive URL, Navidrome's `stream.view` with the salt+md5 auth, all in
  `ProviderClient.sourceFor`).
- **Playback**: downloads on disk play from there (offline), the queue
  persists across restarts (the core's session JSON, written on every listen
  that counts), listens scrobble (ListenBrainz by token; Last.fm with the
  api key/secret/session-key fields and the md5 signature), the track end
  advances the queue (the gap that was always there), and `CrossfadeSink`
  runs two alternating players for the crossfade with the preload feeding
  the next URI in. audio_service carries the lock-screen controls;
  audio_session pauses on calls (the settings switch).
- **The Audio Lab**: the platform equalizer's real bands as live sliders
  (Android's, on the shared audio session), the AutoEq import, and the
  analysis of what is playing off its downloaded file — LUFS, dBTP, octave
  bars.
- **The library**: Songs (picked files anywhere, a real folder scan where
  Dart sees the file system), local playlists (create/fill/reorder/persist),
  the top-tracks playlist, and the Recap tab. Home gets the Explore chips
  (FEmusic_moods_and_genres, each chip's own params loading its shelf) and
  the layout editor over its shelves. The artist page carries the Wikipedia
  bio.
- **Settings**: sources with their own fields and order; lyrics sources with
  priority and tokens; integrations; backup over WebDAV; Spotify import;
  crossfade, pause-on-call, the font, the nav layout editor, incognito and
  the launch lock; tools — profiles with passcodes, the debug log, the LAN
  remote (pairing-coded HTTP on the device), the update check, and the Audio
  Lab.
- **Fonts**: the design's own faces committed — Instrument Serif, Geist,
  Geist Mono (all SIL OFL, from Google Fonts' repositories) — and offered as
  the setting; the iOS style stays on the system face.
- **The wizard and the lock**: a three-step onboarding at first launch, and
  the passcode gate when the launch lock is armed.

New deps: `audio_session ^0.1.25`. Tests: 129 passing — the new
`test/backlog_test.dart` covers the fallback twins (including the krc
XOR+gzip round trip), the stores, the profiles and the new settings fields.

### Still honestly not done (FEATURES.md says so)

The FX-chain/liveprog Audio Lab (needs a native DSP graph), Cast and
Android Auto (platform SDKs), Shazam, the Dynamic-Island lyrics, Muzo
(needs sora-private's backend), Discord (breaks their terms), the
BetterLyrics/DirectLyrics/YouLyPlus/SimpMusic/Paxsenix lyric clients, the
InnerTube artist subpages, the story-form Recap, Google-Drive backup, and a
video canvas background (a real video stream through a video plugin, not
drawn as if it were there).

## Round six, fix cycle: the launch screen hang

The round-six APK never reached its first frame — the launch screen (the app
icon) stayed forever on every start. The chain: `SettingsController.restore()`
runs inside `main()`'s `Future.wait`; round six made it push the restored
settings to the native core, and `set_provider_order` had been given
`Vec<ProviderKind>` on the Rust side — serde reads variant names ("InnerTube")
while the Dart side sends the ids ("innertube"), and "soundcloud" is not a
variant at all. The deserialization error crossed the bridge as a
`NativeCoreError`, walked out of `restore()`, killed the `Future.wait`, and
`runApp()` never ran.

Fixed three ways, so it cannot come back by any one path:

- the core takes `Vec<String>` ids and maps them itself
  (`ProviderKind::from_id`, unknown ids ignored — the Dart-side
  `ProviderConfig` is what orders searches; the tests pin that the bridge
  carries ids, never variant names);
- `restore()`'s core pushes are each best-effort (`_pushRestoredToCore`);
- `main()` guards every restore future, and the media services now attach
  after the first frame — off the launch path — so a platform service that
  never answers degrades to no lock-screen controls instead of a frozen
  splash.

`test/launch_path_test.dart` pins the contracts, including a core that
throws on every restore call and a launch that still completes. CI run #83
(641e854) is green end to end.

## Round seven, A-D: the FEATURES.md inventory emptied

The four rows that still said Planned or Partial after round six, each one
implemented rather than re-labelled:

| # | Feature | Status | Where |
|---|---|---|---|
| A | The four token-less lyric sources: BetterLyrics, YouLyPlus, SimpMusic, Paxsenix — plus the player wiring round six never made | **Done** | `rust/src/lyrics_sources.rs` (request builders, parsers, a clock-and-offset TTML→LRC, inline word-stamp stripping), the fallback twins in `lib/net/fallback_sources.dart`, the bridge through `api.rs`/`ffi.rs`/`native_core.dart`, the priority sheet's new rows — and the player now fetches through the settings' order (`lib/net/lyrics_multi.dart` wired in `lib/state/player_state.dart`), which the round-six sheet never did. DirectLyrics is not portable: directlyrics.com serves a parked redirect, there is no page left to read |
| B | Artist songs / albums / similar subpages | **Done** | An unfiltered InnerTube search resolves the artist's channel (the song filter strips the artist row out), then the browse: top songs playable, album and single carousels into the releases shelf where a tap browses the album's own tracks into the detail sheet, similar-artist tiles that open the next page by channel id — `lib/net/innertube.dart`, `lib/screens/artist_screen.dart` |
| C | TuneMyMusic's export format — and imports that actually play | **Done** | `parseExportCsv` in `lib/net/integrations.dart`: a header row maps its columns wherever they sit, or the plain four-column order; quoted fields, embedded commas, doubled quotes, CRLF; rows without a title and artist skip. The Import screen picks the file (`file_picker`) into a local playlist. And the round-six gap behind it: imported entries (Spotify's too) now resolve to a playable source through search when played — `provider_client._importedStream` — instead of returning null because 'spotify' was no stream provider |
| D | Canvas / artist video | **Done** | The second, video-only stream the note asked for: the player response's smallest video format (`pickVideoUrl`), resolved per track behind Settings > Playback's Video background switch, rendered through the `video_player` plugin (`lib/ui/video_background.dart`) in the art's place — muted and looped, canvas-style; off or unresolvable, the drawn key art stays |

A saved lyric order older than a source gets the new ids appended at restore,
so an old settings file cannot hide the new sources; unknown ids are dropped
on read and on write.

## Round seven, verification

- Rust: `cargo test --all-features` and clippy `-D warnings` in CI; the new
  lyrics_sources tests cover the four clients end to end (request shapes,
  TTML clock and offset forms, entity decoding, the elrc word-stamp strip,
  the mirror list, the SimpMusic two-step, the Paxsenix lrc/content/plain
  order).
- Flutter: the backlog tests cover the fallback twins of all four sources and
  the source-id→enum mapping; the innertube tests cover the artist page
  (channel-id resolution, songs/albums/singles/similar parsing, the videos
  shelf staying out), the TuneMyMusic CSV shapes and the smallest-video pick.
  New dep: `video_player ^2.9.0` (the canvas).

## Round seven, fix cycle

Three turns, all caught by CI:

- the SimpMusic parser trimmed the synced LRC it serves (the trailing
  newline is part of what was served, and the Dart twin keeps it) — now it
  passes the body through as-is;
- app.dart reached for `_settings` from inside `_Shell`, which holds its own
  `settings` field, and referenced `SoraCore` without its import; the new
  Video background row carried a raw apostrophe inside single-quoted Dart;
- the hand-squashed artist-page test body was truncated mid-JSON (which is
  why it parsed to nothing), the browse expectation missed the request's
  `prettyPrint=false`, and the CSV and BetterLyrics tests over-escaped their
  quotes — a raw string keeps the JSON's own escapes, and a quoted CSV field
  needs none at all in single-quoted Dart.

CI run #93 (7dc3833) is green end to end: Rust core, Flutter app, Android
build.
