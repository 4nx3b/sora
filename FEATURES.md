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
| JioSaavn (modules/jiosaavn) | Ported | The public api.php the site speaks: search.getResults and song.getDetails in Rust, the DES-ECB media URL decrypted with the key every client ships (`rust/src/providers.rs`, `decrypt_jiosaavn_url`). On in Settings > Sources |
| Navidrome / Subsonic (modules/navidrome) | Ported | The documented Subsonic API in Dart — salt+md5 auth, search3, stream.view — with the server fields in Settings > Sources (`lib/net/navidrome.dart`) |
| SoundCloud (modules/soundcloud) | Ported | api-v2 search/streams in Rust, with the public client id entered in Settings > Sources (`rust/src/providers.rs`) |
| Spotify import (modules/spotify) | Ported | A playlist's tracks imported into a local playlist with the user's own OAuth token (Settings > Tools > Import; `lib/net/integrations.dart`) |
| Local files / music folders (library/LocalFolder*) | Ported | Picked audio files anywhere, plus a real directory scan where Dart sees the file system (`lib/state/library.dart`; Library > Songs) |
| Provider order / switch (ProviderSwitch, audiolab/ProviderOrder) | Ported | Settings > Sources > Order: the merge order the search follows, ties resolving by it (`ProviderRegistry::set_order`, `ProviderConfig`) |
| Extension repositories (Mornye Repo tab: registry.json, provider priority) | Ported | lib/net/extension_repo.dart + lib/state/extensions_state.dart: paste a repository link (a GitHub page — tree/blob refs included — or a registry URL; resolved as Mornye's Repo tab resolves it, jsDelivr mirror as the fallback when raw.githubusercontent.com is unreachable) and install anything it offers, or install a downloaded `.mornye-ext`/`.sflx` file; repositories persist. Provider priority per-plugin still planned |
| Search suggestions (search/suggestions, AppleMusicScraper) | Ported | InnerTube's own dropdown (music/get_search_suggestions), offered as tappable chips while typing (`providers.rs`, `lib/screens/search_screen.dart`) |

## Lyrics

| Feature | Status | Where / note |
|---|---|---|
| LRC parsing + active-line lookup | Ported | rust/src/lyrics.rs, lib/ui/lyrics_view.dart |
| LRCLIB | Ported | lib/net/lyrics_client.dart; fetched when the player's lyrics pane opens empty |
| KuGou | Ported | The public krc.kugou.com search and download, the XOR+gzip `.krc` decrypt and the KRC→LRC conversion in Rust (`rust/src/lyrics_sources.rs`) |
| Musixmatch | Ported | matcher/richsync/plain with the user's own token (Settings > Lyrics), in Rust |
| Genius | Ported | The API search plus the song page's lyrics markup, stripped to plain text; the user's own token (Settings > Lyrics) |
| Source priority sheet (LyricsSourcesSheet) | Ported | Settings > Lyrics: the eight sources ordered with move buttons and their tokens (`rust/src/api.rs`, `lib/screens/settings_backlog_screens.dart`); the player fetches through the user's list (`lib/net/lyrics_multi.dart`, wired in `lib/state/player_state.dart`) |
| BetterLyrics | Ported | `lyrics-api.boidu.dev/getLyrics`: title/artist/duration in, TTML out, flattened to synced LRC in Rust (`ttml_to_lrc`, clock and offset `begin` forms) |
| YouLyPlus | Ported | The Lyrics+ community mirrors, tried in turn until one answers (`rust/src/lyrics_sources.rs`) |
| SimpMusic | Ported | `api-lyrics.simpmusic.org`: search finds the video id, the per-video row answers synced LRC or plain text |
| Paxsenix | Ported | The `lyrics.paxsenix.org` Apple Music lyrics relay: ready `lrc` (inline word stamps stripped), `content` rows, or `plain` |
| DirectLyrics | Not portable | the site is gone — directlyrics.com serves a parked redirect, so there is no page left to read |
| Island lyrics (IslandLyrics) | Not portable | uses Android's Dynamic-Island-style notification surfaces |

## Playback

| Feature | Status | Where / note |
|---|---|---|
| Queue: play next, add, remove, reorder, clear, jump | Ported | rust/src/queue.rs, lib/screens/queue_screen.dart |
| Shuffle (seeded, reversible) and repeat off/all/one | Ported | queue.rs |
| Chunked streaming (ChunkedStreamDataSource) | Ported | stream::plan_chunks |
| Stream cache with LRU and pinned downloads (CachedSongs, StreamCacheKeys) | Ported | Bytes land on disk under the documents folder and play from there offline; the Rust LRU accounts and eviction deletes the files; a pinned entry is a download, never evicted (`rust/src/cache.rs`, `lib/state/downloads.dart`) |
| Audio output | Ported | lib/audio/audio_sink.dart (just_audio) |
| Quality setting / metered network | Ported | stream::Quality, settings Playback group |
| Queue persistence across restarts (PersistQueue) | Ported | The core's session JSON written on every listen that counts and restored at start, paused at its position (`rust/src/session.rs`, `lib/state/player_state.dart`) |
| History (HistoryScreen) | Ported | rust/src/session.rs History + listen threshold; Settings > History |
| Sleep timer (SleepTimer) | Ported | minutes or end of track, 10 s fade; Settings > Sleep timer and speed |
| Speed / pitch (SongTuning) | Ported | clamped in Rust (0.25-3x, +/-12 semitones), applied through just_audio |
| Crossfade / Crossmix / transport fades | Ported | Two alternating players: the next track starts under the fading current one, from the resolved preload; zero is the hard cut (Settings > Playback > Crossfade; `CrossfadeSink`) |
| Preload planner (PreloadPlanner) | Ported | rust/src/preload.rs: the next two tracks resolved on the plan's clock; the player drives it (`_preload` in lib/state/player_state.dart) |
| Downloads + export with tags (DownloadUtil, ExportTags, DownloadExporter) | Ported | A track's stream fetched to a pinned file (the download) and an MP4 export rewritten with its ilst tags — moov rebuilt at the end, a free box preserving the chunk offsets (`lib/state/downloads.dart`, `rust/src/tags.rs`) |
| Background playback + media notification (MusicService, MediaLibrarySession) | Ported | audio_service's lock-screen controls and notification bridged to the player controller (`lib/audio/media_session.dart`) |
| Pause on call (CallWatcher) | Ported | audio_session interruptions and the becoming-noisy event pause playback, on a settings switch (`attachMediaServices`) |
| Opus/FLAC remux (OggOpusRemux, Mp4FlacRemux) | Ported | WebM/Opus re-packaged into Ogg (the OpusHead preserved, TOC-driven granules, Ogg CRC) and FLAC-in-MP4 unpacked to bare FLAC, in pure Rust (`rust/src/remux.rs`) |
| C++ FLAC decoder (cpp/third_party/flac) | Not portable | the platform decoder plays FLAC; bundling libFLAC adds size without a gain here |
| Cast (cast/) | Not portable | Google Cast SDK is Android/iOS-native with Play-Services licensing; would need a native plugin |
| Android Auto (car/) | Not portable | Android Auto media browser is platform code outside Flutter |

## Audio Lab and equalizer

| Feature | Status | Where / note |
|---|---|---|
| Equalizer bands / graph editor | Ported | The platform equalizer's real bands as live sliders — Android's, on the shared audio session (Settings > Tools > Audio Lab; `lib/audio/audio_sink.dart`) |
| AutoEq presets (equalizer/AutoEqTab) | Ported | An AutoEq `Graphic EQ` row pasted in, parsed to the ten ISO bands (Settings > Tools > Audio Lab; `rust/src/autoeq.rs`) |
| Audio analysis: loudness, true peak, spectrum (playback/analysis) | Ported | ITU-R BS.1770-4 gated integrated loudness with the ITU-exact K-weighting (verified against the spec's own coefficient table), a 4x-oversampled true peak and a Hann-FFT octave spectrum, on Symphonia-decoded files (m4a/AAC, MP3, FLAC, OGG, WAV) — Settings > Tools > Audio Lab (`rust/src/analysis.rs`) |
| FX chain, reverb, 8D, mixer buses, stage (audiolab/*) | Not portable as is | needs a custom DSP audio graph in the output path; just_audio exposes no PCM insert point. Would need a native audio engine |
| Liveprog script editor (mixer/LiveprogEditorScreen) | Not portable | JamesDSP liveprog runtime is Android-native |

## Library and screens

| Feature | Status | Where / note |
|---|---|---|
| Home with featured + shelves | Ported | lib/screens/home_screen.dart; YouTube Music's browse feed renders as extra shelves when online |
| Search screen | Ported | lib/screens/search_screen.dart |
| Library (albums, saved) | Ported | Albums as it was, plus the Songs tab (imported and scanned files), Playlists (local, created and filled from any track's sheet, plus a top-tracks one) and the Recap of most-played (`lib/screens/library_screen.dart`) |
| Album page | Ported | lib/screens/detail_sheet.dart |
| Artist page | Ported | lib/screens/artist_screen.dart |
| Artist bio | Ported | The Wikipedia REST summary on the artist page (`lib/net/integrations.dart`) |
| Artist songs / albums / similar subpages | Ported | The artist page resolves the artist's channel through an unfiltered InnerTube search, then browses it: the real top songs (playable), the album and single carousels (tap → the album page browses its own tracks), and the similar-artist tiles that open the next page by channel id (lib/net/innertube.dart, lib/screens/artist_screen.dart) |
| Playlists: local, online, auto, top, cached | Ported | Local playlists persisted (create/rename/remove/add/reorder); the account's playlists online when signed in; the top-tracks playlist; downloads play as the cached set (Library > Playlists) |
| Explore / Browse / genre pages | Ported | The moods-and-genres chips on home (FEmusic_moods_and_genres, its own params per chip); a chip's shelf loads and plays (`exploreChips`, `exploreShelf`) |
| Edit home layout (EditHomeSheet) | Ported | The layout editor on home: every shelf shown or hidden, persisted (Settings carries the hidden shelves) |
| Recent searches | Ported | session.rs RecentSearches; list under the Search field |
| Recap / Rewarp stats stories | Ported | The Recap tab: most-played from the history the core keeps; the story-card form is planned |
| Setup / onboarding wizard | Ported | A three-step walkthrough at first launch and again from Settings > Tools (`lib/screens/onboarding_screen.dart`) |
| Profiles + passcode (profiles/) | Ported | Profiles with their own passcodes, switched in Settings > Tools; the launch lock gates the app when armed (`lib/state/profiles.dart`, `LockScreen`) |

## Settings

| sora-private | sora | Note |
|---|---|---|
| Settings persist across restarts | **Yes** | settings.json in the app documents folder, written on every change, restored at start (`lib/state/settings_store.dart`) |
| Styles | Paper and iOS | iOS is Apple's Liquid Glass via liquidum everywhere — bars, sheets, controls, icons; dark mode is a toggle inside either style (night/kintsugi removed) |
| Fonts / font catalogue | **Ported** | The design's own faces committed and offered as the choice: Instrument Serif, Geist and Geist Mono (all SIL OFL), under Settings > Appearance > Font; the iOS style stays on the system face |
| Feature | Status | Where / note |
|---|---|---|
| Appearance: dark mode (inside either style), reduced motion, frost on/off | Ported | lib/screens/settings_screen.dart; night/kintsugi styles removed with the iOS style's arrival |
| Playback quality, metered network, offline | Ported | settings Playback/Network groups |
| Storage page (cache budget) | Ported | settings Storage page |
| Sources page | Ported | Every source with its fields: JioSaavn, Navidrome, SoundCloud (client id), order and switches |
| Proxy | Ported | One host:port field the app's HTTP client honours (`lib/screens/settings_screen.dart`, the settings' `proxyUrl`) |
| Security / privacy | Ported | Incognito history (listens not recorded) and the launch lock, under Settings > Security |
| Backup / restore (WebDAV, Google Drive) | Ported (WebDAV) | The app's own files backed up and restored over WebDAV with basic auth (Settings > Backup and import; `lib/net/integrations.dart`). Drive needs Google OAuth credentials |
| Import / sync (TuneMyMusic, YouTube login) | Ported | Spotify playlists with the user's own OAuth token and TuneMyMusic's CSV export (Settings > Tools > Import); both land in a local playlist whose entries resolve to a playable source through search when played (`lib/net/integrations.dart`, `lib/net/provider_client.dart`'s `_importedStream`) |
| Debug logs / playback diagnostics | Ported | A bounded log kept across restarts, shown and cleared in Settings > Tools (`lib/state/profiles.dart` DebugLog) |
| Modules / packs system with script runtime (modules/) | Ported (via Mornye's system) | rust/src/extensions: QuickJS sandbox, manifest + permission checks; installed from Mornye repositories (lib/net/extension_repo.dart). Not the sora-private graph editor |
| App manager graph editor (settings/appmanager) | Not portable as is | edits the module graph above |
| Nav bar layout editor | Ported | Settings > Appearance > Navigation bar: which tabs, in what order, shown or hidden (`NavLayoutScreen`) |

## Integrations

| Feature | Status | Where / note |
|---|---|---|
| Last.fm / ListenBrainz scrobbling (scrobble/) | Ported | Every listen that counts is submitted — ListenBrainz by user token, Last.fm by api key + secret + session key (the fields desktop scrobblers take), on a switch (Settings > Integrations; `lib/net/integrations.dart`) |
| Discord rich presence (discord/) | Not portable | uses the Discord gateway with a user token, which breaks Discord's terms |
| Telegram bot / chat (telegram/) | Ported | BotFather's token and the chat id: now-playing messages sent, the remote-control commands polled (`lib/net/integrations.dart`, Settings > Integrations) |
| Muzo social: profiles, friends, chat (muzo/) | Not portable | depends on sora-private's own backend service, which this app has no access to |
| Devices / remote control / LAN pairing (devices/, remote/) | Ported | A pairing-coded HTTP endpoint on the device: status, play, pause, next, previous — the code shown in Settings > Tools while it runs (`lib/state/lan_remote.dart`) |
| Shazam-style recognition (shazamkit, recognition/) | Not portable | ShazamKit is Apple/Android SDK under Apple licensing |
| Canvas / artist video (appleCanvas, canvas, artistvideo) | Ported | A real video-only stream through the `video_player` plugin — the second stream the note asked for: the smallest video format of the track's own player response, muted and looped in the player's art place, behind the Settings > Playback "Video background" switch; off or unresolvable, the drawn art stays (`lib/ui/video_background.dart`, `lib/ui/player_sheet.dart`) |
| Wikipedia artist bio | Ported | The REST summary on the artist page |
| Update checker / changelog (update/) | Ported | Against this repository's releases (Settings > Tools; `lib/net/integrations.dart` UpdateCheck) |
| Home-screen widget, always-on display, floating window (widget/, aod/, floating/) | Not portable | Android system surfaces outside Flutter |
| Donate / support sheets | Not portable | sora-private's own donation links; not this app's |
| Dev space (settings/devspace) | Not portable | sora-private's developer profiles and repos |
