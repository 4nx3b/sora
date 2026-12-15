# Feature inventory: sora-private -> sora

Source: 4nx3b/sora-private (Kotlin/Compose Android app, 3,839 files: 888 UI files, 97 playback, 40 db, 41 lyrics, 35 eq, 20 provider/module families). Nothing is copied: sora-private is Kotlin, this app is Flutter (Dart) + Rust, so every feature is reimplemented. Its Kotlin, icons and fonts are not reused.

Status key:
- **Ported**: implemented here, with tests where it has logic.
- **Partial**: implemented in part; what is missing is stated.
- **Planned**: portable, not built yet.
- **Not portable**: cannot be reimplemented here; the reason is given.

## Providers and catalogue

| sora-private | sora | Note |
|---|---|---|
| Google sign-in for YouTube Music | **Yes** | The real accounts.google.com page in a WebView; only the browser's cookies are kept (`lib/net/ytm_auth.dart`). With them the account's streams resolve (ANDROID_MUSIC + cookies — unauthenticated playback is LOGIN_REQUIRED on every client today) and the library loads |
| YouTube Music history / liked songs / playlists | **Yes** | Settings > Network > YouTube Music account: liked songs, the account's playlists (tap to load into the queue) and history (`lib/screens/ytm_account_screen.dart`) |

| Feature (sora-private) | Status | Where / note |
|---|---|---|
| InnerTube / YouTube Music search (providers/innertube) | Ported | rust/src/providers.rs, api.rs search_http_request; lib/net/provider_client.dart |
| InnerTube player -> stream formats | Ported | parse_player + stream::select_format |
| InnerTube browse / next (home feed, radio, related) | Ported | lib/net/innertube.dart (browseHomeRequest, radioRequest, parseFeed, parseRadio); home screen shelves; radio button on the track sheet |
| JioSaavn (modules/jiosaavn) | Planned | listed in Sources; client not built |
| Navidrome / Subsonic (modules/navidrome) | Planned | needs server URL + credentials (request_secret at runtime) |
| SoundCloud (modules/soundcloud) | Planned | |
| Spotify import (modules/spotify) | Planned | import of playlists only, as in source |
| Local files / music folders (library/LocalFolder*) | Partial | Track.local_path + cache pinning exist; folder scanning not built |
| Provider order / switch (ProviderSwitch, audiolab/ProviderOrder) | Partial | ranking dedupes across providers; user ordering not built |
| Extension repositories (Mornye Repo tab: registry.json, provider priority) | Ported | lib/net/extension_repo.dart + lib/state/extensions_state.dart: paste a repository link (a GitHub page — tree/blob refs included — or a registry URL; resolved as Mornye's Repo tab resolves it, jsDelivr mirror as the fallback when raw.githubusercontent.com is unreachable) and install anything it offers, or install a downloaded `.mornye-ext`/`.sflx` file; repositories persist. Provider priority per-plugin still planned |
| Search suggestions (search/suggestions, AppleMusicScraper) | Planned | scraping a third-party site; would be reimplemented against InnerTube suggestions |

## Lyrics

| Feature | Status | Where / note |
|---|---|---|
| LRC parsing + active-line lookup | Ported | rust/src/lyrics.rs, lib/ui/lyrics_view.dart |
| LRCLIB | Ported | lib/net/lyrics_client.dart; fetched when the player's lyrics pane opens empty |
| BetterLyrics, DirectLyrics, KuGou, Musixmatch, Paxsenix, YouLyPlus, SimpMusic, Genius | Planned | each is a separate HTTP client in Rust; source priority sheet (LyricsSourcesSheet) with them |
| Island lyrics (IslandLyrics) | Not portable | uses Android's Dynamic-Island-style notification surfaces |

## Playback

| Feature | Status | Where / note |
|---|---|---|
| Queue: play next, add, remove, reorder, clear, jump | Ported | rust/src/queue.rs, lib/screens/queue_screen.dart |
| Shuffle (seeded, reversible) and repeat off/all/one | Ported | queue.rs |
| Chunked streaming (ChunkedStreamDataSource) | Ported | stream::plan_chunks |
| Stream cache with LRU and pinned downloads (CachedSongs, StreamCacheKeys) | Partial | accounting in rust/src/cache.rs; bytes are not yet written to disk |
| Audio output | Ported | lib/audio/audio_sink.dart (just_audio) |
| Quality setting / metered network | Ported | stream::Quality, settings Playback group |
| Queue persistence across restarts (PersistQueue) | Partial | rust/src/session.rs save_session/restore_session (versioned, rejects bad files); the app does not yet write the file to disk |
| History (HistoryScreen) | Ported | rust/src/session.rs History + listen threshold; Settings > History |
| Sleep timer (SleepTimer) | Ported | minutes or end of track, 10 s fade; Settings > Sleep timer and speed |
| Speed / pitch (SongTuning) | Ported | clamped in Rust (0.25-3x, +/-12 semitones), applied through just_audio |
| Crossfade / Crossmix / transport fades | Planned | needs two players; just_audio gapless playlists cover gapless |
| Preload planner (PreloadPlanner) | Planned | |
| Downloads + export with tags (DownloadUtil, ExportTags, DownloadExporter) | Planned | |
| Background playback + media notification (MusicService, MediaLibrarySession) | Planned | audio_service package |
| Pause on call (CallWatcher) | Planned | audio_session interruption events |
| Opus/FLAC remux (OggOpusRemux, Mp4FlacRemux) | Planned | pure byte manipulation, a good Rust fit |
| C++ FLAC decoder (cpp/third_party/flac) | Not portable | the platform decoder plays FLAC; bundling libFLAC adds size without a gain here |
| Cast (cast/) | Not portable | Google Cast SDK is Android/iOS-native with Play-Services licensing; would need a native plugin |
| Android Auto (car/) | Not portable | Android Auto media browser is platform code outside Flutter |

## Audio Lab and equalizer

| Feature | Status | Where / note |
|---|---|---|
| Equalizer bands / graph editor | Planned | Android: just_audio AndroidEqualizer; iOS has no system EQ |
| AutoEq presets (equalizer/AutoEqTab) | Planned | preset data + band mapping in Rust |
| Audio analysis: loudness, true peak, spectrum (playback/analysis) | Planned | DSP in Rust on decoded PCM |
| FX chain, reverb, 8D, mixer buses, stage (audiolab/*) | Not portable as is | needs a custom DSP audio graph in the output path; just_audio exposes no PCM insert point. Would need a native audio engine |
| Liveprog script editor (mixer/LiveprogEditorScreen) | Not portable | JamesDSP liveprog runtime is Android-native |

## Library and screens

| Feature | Status | Where / note |
|---|---|---|
| Home with featured + shelves | Ported | lib/screens/home_screen.dart; YouTube Music's browse feed renders as extra shelves when online |
| Search screen | Ported | lib/screens/search_screen.dart |
| Library (albums, saved) | Partial | albums + recently played; songs/artists/genres/playlists tabs planned |
| Album page | Ported | lib/screens/detail_sheet.dart |
| Artist page | Ported | lib/screens/artist_screen.dart |
| Artist songs / albums / similar subpages | Planned | |
| Playlists: local, online, auto, top, cached | Planned | |
| Explore / Browse / genre pages | Planned | needs browse parsing |
| Edit home layout (EditHomeSheet) | Planned | |
| Recent searches | Ported | session.rs RecentSearches; list under the Search field |
| Recap / Rewarp stats stories | Planned | needs history first |
| Setup / onboarding wizard | Planned | |
| Profiles + passcode (profiles/) | Planned | |

## Settings

| sora-private | sora | Note |
|---|---|---|
| Settings persist across restarts | **Yes** | settings.json in the app documents folder, written on every change, restored at start (`lib/state/settings_store.dart`) |
| Styles | Paper and iOS | iOS is Apple's Liquid Glass via liquidum everywhere — bars, sheets, controls, icons; dark mode is a toggle inside either style (night/kintsugi removed) |
| Feature | Status | Where / note |
|---|---|---|
| Appearance: dark mode (inside either style), reduced motion, frost on/off | Ported | lib/screens/settings_screen.dart; night/kintsugi styles removed with the iOS style's arrival |
| Playback quality, metered network, offline | Ported | settings Playback/Network groups |
| Storage page (cache budget) | Ported | settings Storage page |
| Sources page | Partial | lists sources; only YouTube Music works |
| About | Ported | |
| Fonts / font catalogue | Planned | font files must be committed first (see pubspec note) |
| Nav bar layout editor | Planned | |
| Proxy | Planned | package:http client with a proxy |
| Security / privacy | Planned | |
| Backup / restore (WebDAV, Google Drive) | Planned | WebDAV first; Drive needs OAuth credentials |
| Import / sync (TuneMyMusic, YouTube login) | Planned | YouTube login needs a WebView plugin |
| Debug logs / playback diagnostics | Planned | |
| Modules / packs system with script runtime (modules/) | Ported (via Mornye's system) | rust/src/extensions: QuickJS sandbox, manifest + permission checks; installed from Mornye repositories (lib/net/extension_repo.dart). Not the sora-private graph editor |
| App manager graph editor (settings/appmanager) | Not portable as is | edits the module graph above |

## Integrations

| Feature | Status | Where / note |
|---|---|---|
| Last.fm / ListenBrainz scrobbling (scrobble/) | Planned | needs user API keys at runtime |
| Discord rich presence (discord/) | Not portable | uses the Discord gateway with a user token, which breaks Discord's terms |
| Telegram bot / chat (telegram/) | Planned | needs a bot token |
| Muzo social: profiles, friends, chat (muzo/) | Not portable | depends on sora-private's own backend service, which this app has no access to |
| Devices / remote control / LAN pairing (devices/, remote/) | Planned | |
| Shazam-style recognition (shazamkit, recognition/) | Not portable | ShazamKit is Apple/Android SDK under Apple licensing |
| Canvas / artist video (applecanvas, canvas, artistvideo) | Planned | video background in the player; Apple endpoint is unofficial |
| Wikipedia artist bio | Planned | |
| Home-screen widget, always-on display, floating window (widget/, aod/, floating/) | Not portable | Android system surfaces outside Flutter |
| Update checker / changelog (update/) | Planned | against GitHub releases |
| Donate / support sheets | Not portable | sora-private's own donation links; not this app's |
| Dev space (settings/devspace) | Not portable | sora-private's developer profiles and repos |
