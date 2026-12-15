//! The bridge surface: everything Dart may call, and nothing else.
//!
//! Shape rules, so the UI never blocks:
//!   * one long-lived `Engine` behind a mutex, created once at startup;
//!   * calls take and return owned, flat values (see `models`);
//!   * nothing here allocates per frame — the player snapshot is one struct.
//!
//! flutter_rust_bridge generates the Dart side from this file
//! (`flutter_rust_bridge_codegen generate`), so the signatures below are the
//! API contract.

use crate::cache::ByteCache;
use crate::lyrics::{Lyrics, parse_lrc};
use crate::lyrics_sources::{
    BetterLyrics, Genius, KuGou, Musixmatch, Paxsenix, SimpMusic, SimpMusicHit,
    YouLyPlus,
};
use crate::models::{PlayerSnapshot, RepeatMode, Track, format_duration};
use crate::providers::{
    InnerTube, JioSaavn, ProviderKind, ProviderRegistry, ProviderRequest, SoundCloud,
};
use crate::queue::Queue;
use crate::ranking::rank;
use crate::session::{
    History, HistoryEntry, RecentSearches, SESSION_VERSION, Session, SleepCheck, SleepTimer,
    TrackPlays, Tuning, counts_as_listen,
};
use crate::stream::{AudioFormat, Quality, buffer_target_ms, plan_chunks, select_format};
use parking_lot::Mutex;
use std::sync::OnceLock;

/// Held for the life of the process; Dart never owns Rust state directly.
pub struct Engine {
    queue: Queue,
    cache: ByteCache,
    providers: ProviderRegistry,
    innertube: InnerTube,
    /// The backlog providers, configured through the settings.
    jiosaavn: JioSaavn,
    soundcloud: SoundCloud,
    /// The lyric sources that need configuration or none.
    kugou: KuGou,
    musixmatch: Musixmatch,
    genius: Genius,
    betterlyrics: BetterLyrics,
    youlyplus: YouLyPlus,
    simpmusic: SimpMusic,
    paxsenix: Paxsenix,
    lyrics: Option<Lyrics>,
    quality: Quality,
    position_ms: u64,
    playing: bool,
    buffering: bool,
    history: History,
    recent_searches: RecentSearches,
    sleep: SleepTimer,
    tuning: Tuning,
}

impl Engine {
    fn new() -> Self {
        Self {
            queue: Queue::new(),
            // 512 MB of stream cache by default; the settings screen changes it.
            cache: ByteCache::new(512 * 1024 * 1024),
            providers: ProviderRegistry::default(),
            innertube: InnerTube::default(),
            jiosaavn: JioSaavn::default(),
            soundcloud: SoundCloud::default(),
            kugou: KuGou::default(),
            musixmatch: Musixmatch::default(),
            genius: Genius::default(),
            betterlyrics: BetterLyrics::default(),
            youlyplus: YouLyPlus::default(),
            simpmusic: SimpMusic::default(),
            paxsenix: Paxsenix::default(),
            lyrics: None,
            quality: Quality::Normal,
            position_ms: 0,
            playing: false,
            buffering: false,
            history: History::default(),
            recent_searches: RecentSearches::default(),
            sleep: SleepTimer::Off,
            tuning: Tuning::default(),
        }
    }
}

fn engine() -> &'static Mutex<Engine> {
    static ENGINE: OnceLock<Mutex<Engine>> = OnceLock::new();
    ENGINE.get_or_init(|| Mutex::new(Engine::new()))
}

/// Called once from `main()` before the first frame.
pub fn init_engine(cache_budget_bytes: u64) {
    let mut e = engine().lock();
    e.cache = ByteCache::new(cache_budget_bytes);
}

// ── session: history, recent searches, sleep timer, tuning, persistence ──

/// Report how long the current track actually played. Recorded in history only
/// once it passes the listen threshold; returns whether it was recorded.
pub fn record_listen(track: Track, listened_ms: u64, now_ms: u64) -> bool {
    if !counts_as_listen(listened_ms, track.duration_ms) {
        return false;
    }
    engine().lock().history.record(track, now_ms)
}

pub fn history(max: u32) -> Vec<HistoryEntry> {
    engine().lock().history.recent(max as usize)
}

pub fn clear_history() {
    engine().lock().history.clear();
}

pub fn top_tracks(max: u32) -> Vec<TrackPlays> {
    engine().lock().history.top_tracks(max as usize)
}

pub fn remember_search(query: String) {
    engine().lock().recent_searches.push(&query);
}

pub fn recent_searches() -> Vec<String> {
    engine().lock().recent_searches.list()
}

pub fn forget_search(query: String) {
    engine().lock().recent_searches.remove(&query);
}

pub fn clear_recent_searches() {
    engine().lock().recent_searches.clear();
}

/// `minutes == 0` cancels.
pub fn set_sleep_timer_minutes(minutes: u32, now_ms: u64) {
    engine().lock().sleep = SleepTimer::after(now_ms, minutes);
}

pub fn set_sleep_at_end_of_track() {
    engine().lock().sleep = SleepTimer::EndOfTrack;
}

pub fn cancel_sleep_timer() {
    engine().lock().sleep = SleepTimer::Off;
}

pub fn sleep_timer() -> SleepTimer {
    engine().lock().sleep
}

/// Polled by the player's position ticker. When it says stop, the timer is
/// spent and turns itself off.
pub fn sleep_check(now_ms: u64, track_ended: bool) -> SleepCheck {
    let mut e = engine().lock();
    let check = e.sleep.check(now_ms, track_ended);
    if check.stop {
        e.sleep = SleepTimer::Off;
        e.playing = false;
    }
    check
}

/// Returns the clamped values actually applied.
pub fn set_tuning(speed: f32, pitch_semitones: f32) -> Tuning {
    let t = Tuning::new(speed, pitch_semitones);
    engine().lock().tuning = t;
    t
}

pub fn tuning() -> Tuning {
    engine().lock().tuning
}

/// JSON for the app to write to its documents folder.
pub fn save_session() -> String {
    let e = engine().lock();
    Session {
        version: SESSION_VERSION,
        queue: e.queue.clone(),
        position_ms: e.position_ms,
        history: e.history.clone(),
        recent_searches: e.recent_searches.clone(),
        tuning: e.tuning,
    }
    .to_json()
}

/// Restores a saved session paused at its position. A file that is malformed
/// or from another version is ignored and false is returned.
pub fn restore_session(json: String) -> bool {
    let Some(s) = Session::from_json(&json) else {
        return false;
    };
    let mut e = engine().lock();
    e.queue = s.queue;
    e.position_ms = s.position_ms;
    e.history = s.history;
    e.recent_searches = s.recent_searches;
    e.tuning = s.tuning;
    e.playing = false;
    true
}

// ── search ───────────────────────────────────────────────────────────────

/// Build the provider request for a query. Dart performs the HTTP call with the
/// platform client (so it shares the system connection pool and proxy), then
/// hands the body back to `ingest_search_results`.
pub fn search_request(query: String) -> Option<String> {
    let e = engine().lock();
    e.innertube.search(&query).ok().map(|r| r.url)
}

/// Parse and rank a provider response. The expensive half of search.
pub fn ingest_search_results(query: String, body: String) -> Vec<Track> {
    let e = engine().lock();
    let parsed = e.innertube.parse_search(&body).unwrap_or_default();
    rank(&query, parsed)
}

/// Rank an already-parsed list (local library results, or a merge).
pub fn rank_tracks(query: String, tracks: Vec<Track>) -> Vec<Track> {
    rank(&query, tracks)
}

// ── queue and transport ──────────────────────────────────────────────────

pub fn set_queue(tracks: Vec<Track>, start_index: u32) {
    let mut e = engine().lock();
    e.queue.set(tracks, start_index as usize);
    e.position_ms = 0;
}

pub fn play_next(track: Track) {
    engine().lock().queue.play_next(track);
}

pub fn add_to_queue(track: Track) {
    engine().lock().queue.add_to_end(track);
}

pub fn remove_from_queue(index: u32) {
    engine().lock().queue.remove(index as usize);
}

pub fn move_in_queue(from: u32, to: u32) {
    engine().lock().queue.move_track(from as usize, to as usize);
}

pub fn skip_next() -> Option<Track> {
    let mut e = engine().lock();
    let t = e.queue.next().cloned();
    e.position_ms = 0;
    t
}

pub fn skip_previous() -> Option<Track> {
    let mut e = engine().lock();
    // Restart the track first, as every player does, before stepping back.
    if e.position_ms > 3_000 {
        e.position_ms = 0;
        return e.queue.current().cloned();
    }
    let t = e.queue.previous().cloned();
    e.position_ms = 0;
    t
}

pub fn set_repeat_mode(mode: RepeatMode) {
    engine().lock().queue.set_repeat(mode);
}

pub fn set_shuffle(on: bool, seed: u64) {
    engine().lock().queue.set_shuffle(on, seed);
}

pub fn set_playing(playing: bool) {
    engine().lock().playing = playing;
}

pub fn set_position(position_ms: u64) {
    engine().lock().position_ms = position_ms;
}

pub fn set_buffering(buffering: bool) {
    engine().lock().buffering = buffering;
}

/// One struct per UI rebuild instead of a call per field.
pub fn player_snapshot() -> PlayerSnapshot {
    let e = engine().lock();
    let current = e.queue.current().cloned();
    PlayerSnapshot {
        duration_ms: current.as_ref().map(|t| t.duration_ms).unwrap_or(0),
        current,
        position_ms: e.position_ms,
        playing: e.playing,
        buffering: e.buffering,
        queue_len: e.queue.len() as u32,
        queue_index: e.queue.index() as u32,
        repeat: e.queue.repeat(),
        shuffle: e.queue.shuffled(),
    }
}

/// The whole queue in play order, for the queue screen.
pub fn queue_tracks() -> Vec<Track> {
    engine()
        .lock()
        .queue
        .in_order()
        .into_iter()
        .cloned()
        .collect()
}

/// Jump straight to a position in the queue (tapping a row).
pub fn play_at(index: u32) -> Option<Track> {
    let mut e = engine().lock();
    let t = e.queue.jump_to(index as usize).cloned();
    e.position_ms = 0;
    t
}

/// Empty the queue and stop.
pub fn clear_queue() {
    let mut e = engine().lock();
    e.queue.set(Vec::new(), 0);
    e.position_ms = 0;
    e.playing = false;
}

pub fn upcoming(max: u32) -> Vec<Track> {
    engine()
        .lock()
        .queue
        .upcoming(max as usize)
        .into_iter()
        .cloned()
        .collect()
}

// ── streaming ────────────────────────────────────────────────────────────

pub fn set_quality(quality: Quality) {
    engine().lock().quality = quality;
}

/// Pick the format to play from what the provider offered.
pub fn choose_format(formats: Vec<AudioFormat>) -> Option<AudioFormat> {
    let quality = engine().lock().quality;
    select_format(&formats, quality).cloned()
}

/// Byte ranges to fetch next, as `bytes=start-end` strings.
pub fn chunk_plan(total: u64, from: u64, chunk_size: u64, window: u64) -> Vec<String> {
    plan_chunks(total, from, chunk_size, window)
        .into_iter()
        .map(|c| c.header())
        .collect()
}

pub fn buffer_target(metered: bool, screen_off: bool) -> u64 {
    buffer_target_ms(metered, screen_off)
}

// ── cache ────────────────────────────────────────────────────────────────

/// Record bytes written; returns cache keys whose files should be deleted.
pub fn cache_insert(key: String, bytes: u64, pinned: bool) -> Vec<String> {
    engine().lock().cache.insert(&key, bytes, pinned)
}

pub fn cache_used_bytes() -> u64 {
    engine().lock().cache.used()
}

pub fn cache_clear_unpinned() -> Vec<String> {
    engine().lock().cache.clear_unpinned()
}

// ── lyrics ───────────────────────────────────────────────────────────────

pub fn load_lyrics(lrc: String) -> Lyrics {
    let parsed = parse_lrc(&lrc);
    engine().lock().lyrics = Some(parsed.clone());
    parsed
}

/// Which line to highlight at `position_ms`. Cheap enough to call per frame.
pub fn active_lyric_line(position_ms: u64) -> Option<u32> {
    engine()
        .lock()
        .lyrics
        .as_ref()
        .and_then(|l| l.active_index(position_ms))
        .map(|i| i as u32)
}

// ── misc ─────────────────────────────────────────────────────────────────

/// Timecodes are formatted in Rust so Dart does no string work per frame.
pub fn timecode(ms: u64) -> String {
    format_duration(ms)
}

pub fn set_provider_enabled(kind: ProviderKind, on: bool) {
    engine().lock().providers.toggle(kind, on);
}

pub fn enabled_providers() -> Vec<ProviderKind> {
    engine().lock().providers.enabled.clone()
}

pub fn set_offline(offline: bool) {
    engine().lock().innertube.offline = offline;
}

// ── network ──────────────────────────────────────────────────────────────
//
// Rust builds every request and parses every response; Dart only moves bytes
// with the platform client (system proxy, connection pool, certificates).

/// One header, flat so it crosses the bridge without tuple support.
#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct HttpHeader {
    pub name: String,
    pub value: String,
}

/// A complete request for the platform HTTP client to send.
#[derive(Debug, Clone, PartialEq, Eq, serde::Serialize)]
pub struct HttpRequest {
    pub method: String,
    pub url: String,
    pub headers: Vec<HttpHeader>,
    pub body: Option<String>,
}

impl From<ProviderRequest> for HttpRequest {
    fn from(r: ProviderRequest) -> Self {
        Self {
            method: r.method.to_string(),
            url: r.url,
            headers: r
                .headers
                .into_iter()
                .map(|(name, value)| HttpHeader { name, value })
                .collect(),
            body: r.body,
        }
    }
}

/// The full InnerTube search call. `None` when offline.
pub fn search_http_request(query: String) -> Option<HttpRequest> {
    engine()
        .lock()
        .innertube
        .search(&query)
        .ok()
        .map(Into::into)
}

/// The InnerTube player call for a native video id (without the `innertube:` prefix).
pub fn player_http_request(video_id: String) -> Option<HttpRequest> {
    engine()
        .lock()
        .innertube
        .player(&video_id)
        .ok()
        .map(Into::into)
}

/// Parse a player response and pick the format for the current quality.
pub fn resolve_stream(body: String) -> Option<AudioFormat> {
    let e = engine().lock();
    let formats = e.innertube.parse_player(&body).ok()?;
    select_format(&formats, e.quality).cloned()
}

#[cfg(test)]
mod tests {
    use super::*;

    // Every test here drives the one global ENGINE and cargo runs tests in
    // parallel, so they take this lock to run one at a time.
    static ENGINE_TESTS: std::sync::Mutex<()> = std::sync::Mutex::new(());

    fn serial() -> std::sync::MutexGuard<'static, ()> {
        ENGINE_TESTS.lock().unwrap_or_else(|e| e.into_inner())
    }

    fn track(id: &str, ms: u64) -> Track {
        Track {
            id: id.into(),
            title: format!("Track {id}"),
            artist: "Hana Oyama".into(),
            album: None,
            duration_ms: ms,
            artwork_url: None,
            provider: "innertube".into(),
            explicit: false,
            local_path: None,
        }
    }

    #[test]
    fn the_snapshot_reports_the_queue_it_was_given() {
        let _serial = serial();
        set_queue(vec![track("a", 180_000), track("b", 200_000)], 0);
        set_playing(true);
        set_position(4_000);
        let s = player_snapshot();
        assert_eq!(s.current.unwrap().id, "a");
        assert_eq!(s.duration_ms, 180_000);
        assert_eq!(s.queue_len, 2);
        assert!(s.playing);
        assert_eq!(s.position_ms, 4_000);
    }

    #[test]
    fn previous_restarts_the_track_before_it_steps_back() {
        let _serial = serial();
        set_queue(vec![track("a", 180_000), track("b", 180_000)], 1);
        set_position(9_000);
        assert_eq!(skip_previous().unwrap().id, "b", "restarts 'b' first");
        assert_eq!(player_snapshot().position_ms, 0);
        assert_eq!(skip_previous().unwrap().id, "a", "now steps back");
    }

    #[test]
    fn timecodes_come_from_rust() {
        let _serial = serial();
        assert_eq!(timecode(181_000), "3:01");
    }

    #[test]
    fn chunk_plans_are_range_headers() {
        let _serial = serial();
        let plan = chunk_plan(500_000, 0, 256_000, 512_000);
        assert_eq!(plan[0], "bytes=0-255999");
        assert_eq!(plan.len(), 2);
    }

    #[test]
    fn lyrics_round_trip_through_the_engine() {
        let _serial = serial();
        let l = load_lyrics("[00:10.00]First light\n[00:20.00]Harbour wall\n".into());
        assert!(l.synced);
        assert_eq!(active_lyric_line(5_000), None);
        assert_eq!(active_lyric_line(25_000), Some(1));
    }
}

#[cfg(test)]
mod network_tests {
    use super::*;

    #[test]
    fn search_requests_carry_method_headers_and_body() {
        let r: HttpRequest = InnerTube::default().search("harbour").unwrap().into();
        assert_eq!(r.method, "POST");
        assert!(r.url.ends_with("/youtubei/v1/search"));
        assert!(r.headers.iter().any(|h| h.name == "Origin"));
        let body: serde_json::Value = serde_json::from_str(r.body.as_deref().unwrap()).unwrap();
        assert_eq!(body["query"], "harbour");
        assert!(
            body["context"]["client"].is_object(),
            "context stays nested"
        );
    }

    #[test]
    fn player_requests_name_the_video() {
        let r: HttpRequest = InnerTube::default().player("abc123").unwrap().into();
        assert!(r.url.ends_with("/youtubei/v1/player"));
        let body: serde_json::Value = serde_json::from_str(r.body.as_deref().unwrap()).unwrap();
        assert_eq!(body["videoId"], "abc123");
    }
}

// ── the FEATURES.md backlog: providers, lyrics sources, preload, audio lab ──

use crate::analysis::AnalysisReport;
use crate::autoeq::{EqBand, parse_graphic_eq};
use crate::lyrics_sources::{GeniusHit, KuGouCandidate};
use crate::preload::{PreloadStep, preload_plan as plan_preloads};
use crate::remux::{extract_flac_from_mp4, remux_webm_to_ogg};
use crate::tags::{VorbisComment, tag_mp4};

/// Search suggestions while typing (InnerTube's own dropdown).
pub fn suggestions_request(query: String) -> Option<HttpRequest> {
    let e = engine().lock();
    e.innertube.suggestions(&query).ok().map(Into::into)
}

pub fn parse_suggestions(body: String) -> Vec<String> {
    engine().lock().innertube.parse_suggestions(&body)
}

/// The user's provider order, as the ids the Dart side carries
/// ("innertube", "jiosaavn", …). Unknown ids — the Dart list is wider than
/// the core's kinds — are ignored, and the enabled providers reordered.
///
/// The ids, never serde's enum variant names: the first version of this
/// took `Vec<ProviderKind>` and serde refused the lowercase ids, the
/// exception walked out of `restore` into `main`, and the app never
/// reached `runApp` — the launch screen stayed forever.
pub fn set_provider_order(order: Vec<String>) {
    let kinds: Vec<ProviderKind> =
        order.iter().filter_map(|id| ProviderKind::from_id(id)).collect();
    engine().lock().providers.set_order(&kinds);
}

// ── JioSaavn ──

pub fn jiosaavn_search_request(query: String) -> Option<HttpRequest> {
    let e = engine().lock();
    e.jiosaavn.search(&query).ok().map(Into::into)
}

pub fn parse_jiosaavn_search(body: String) -> Vec<Track> {
    engine()
        .lock()
        .jiosaavn
        .parse_search(&body)
        .unwrap_or_default()
}

/// `song.getDetails` for one JioSaavn track id, for the playable URL.
pub fn jiosaavn_song_request(song_id: String) -> Option<HttpRequest> {
    let e = engine().lock();
    e.jiosaavn.song_details(&song_id).ok().map(Into::into)
}

pub fn jiosaavn_media_url(body: String) -> Option<String> {
    let e = engine().lock();
    e.jiosaavn.parse_media_url(&body, e.quality)
}

// ── SoundCloud ──

pub fn set_soundcloud_client_id(client_id: String) {
    let mut e = engine().lock();
    e.soundcloud.client_id = client_id;
}

pub fn soundcloud_search_request(query: String) -> Option<HttpRequest> {
    let e = engine().lock();
    e.soundcloud.search(&query).ok().map(Into::into)
}

pub fn parse_soundcloud_search(body: String) -> Vec<Track> {
    engine()
        .lock()
        .soundcloud
        .parse_search(&body)
        .unwrap_or_default()
}

pub fn soundcloud_streams_request(track_id: String) -> Option<HttpRequest> {
    let e = engine().lock();
    e.soundcloud.track_streams(&track_id).ok().map(Into::into)
}

pub fn soundcloud_parse_streams(body: String) -> Option<String> {
    engine().lock().soundcloud.parse_streams(&body)
}

// ── lyrics sources ──

/// The user's own tokens for the two lyric sources that need one.
pub fn set_lyrics_tokens(musixmatch: String, genius: String) {
    let mut e = engine().lock();
    e.musixmatch.user_token = musixmatch;
    e.genius.token = genius;
}

// KuGou
pub fn kugou_search_request(keyword: String, duration_ms: u64) -> HttpRequest {
    engine()
        .lock()
        .kugou
        .search_request(&keyword, duration_ms)
        .into()
}

pub fn parse_kugou_candidates(xml: String) -> Vec<KuGouCandidate> {
    engine().lock().kugou.parse_candidates(&xml)
}

pub fn kugou_download_request(candidate: KuGouCandidate, keyword: String) -> HttpRequest {
    engine()
        .lock()
        .kugou
        .download_request(&candidate, &keyword)
        .into()
}

/// A .krc payload to LRC: decrypt, then convert the line grammar.
pub fn kugou_to_lrc(krc: Vec<u8>) -> Option<String> {
    let e = engine().lock();
    let text = e.kugou.decrypt_krc(&krc)?;
    let lrc = e.kugou.krc_to_lrc(&text);
    (!lrc.trim().is_empty()).then_some(lrc)
}

// Musixmatch
pub fn musixmatch_matcher_request(title: String, artist: String) -> Option<HttpRequest> {
    engine()
        .lock()
        .musixmatch
        .matcher_request(&title, &artist)
        .ok()
        .map(Into::into)
}

pub fn musixmatch_richsync_request(track_id: u64) -> Option<HttpRequest> {
    engine()
        .lock()
        .musixmatch
        .richsync_request(track_id)
        .ok()
        .map(Into::into)
}

pub fn musixmatch_lyrics_request(title: String, artist: String) -> Option<HttpRequest> {
    engine()
        .lock()
        .musixmatch
        .lyrics_request(&title, &artist)
        .ok()
        .map(Into::into)
}

pub fn musixmatch_track_id(body: String) -> Option<u64> {
    engine().lock().musixmatch.parse_track_id(&body)
}

pub fn musixmatch_richsync(body: String) -> Option<String> {
    engine().lock().musixmatch.parse_richsync(&body)
}

pub fn musixmatch_plain_lyrics(body: String) -> Option<String> {
    engine().lock().musixmatch.parse_plain_lyrics(&body)
}

// Genius
pub fn genius_search_request(query: String) -> Option<HttpRequest> {
    engine()
        .lock()
        .genius
        .search_request(&query)
        .ok()
        .map(Into::into)
}

pub fn genius_hits(body: String) -> Vec<GeniusHit> {
    engine().lock().genius.parse_search(&body)
}

pub fn genius_page_request(url: String) -> HttpRequest {
    engine().lock().genius.page_request(&url).into()
}

pub fn genius_extract_lyrics(html: String) -> Option<String> {
    engine().lock().genius.extract_lyrics(&html)
}

// BetterLyrics, YouLyPlus, SimpMusic, Paxsenix — the four token-less sources
// round six left planned. Each is one request builder plus one parser; Dart
// moves the bytes and walks the priority list.

pub fn betterlyrics_lyrics_request(
    title: String,
    artist: String,
    duration_sec: u64,
) -> HttpRequest {
    engine()
        .lock()
        .betterlyrics
        .lyrics_request(&title, &artist, duration_sec)
        .into()
}

pub fn betterlyrics_lyrics(body: String) -> Option<String> {
    engine().lock().betterlyrics.parse_lyrics(&body)
}

pub fn youlyplus_mirrors() -> Vec<String> {
    engine().lock().youlyplus.mirrors.clone()
}

pub fn youlyplus_lyrics_request(
    mirror: String,
    title: String,
    artist: String,
    duration_sec: u64,
) -> Option<HttpRequest> {
    let e = engine().lock();
    // Only the configured mirrors: the list is the app's own, not an
    // arbitrary-URL pipe.
    let mirror = e
        .youlyplus
        .mirrors
        .iter()
        .find(|m| *m == &mirror)?
        .clone();
    Some(e.youlyplus.lyrics_request(&mirror, &title, &artist, duration_sec).into())
}

pub fn youlyplus_lyrics(body: String) -> Option<String> {
    engine().lock().youlyplus.parse_lyrics(&body)
}

pub fn simpmusic_search_request(query: String) -> HttpRequest {
    engine().lock().simpmusic.search_request(&query).into()
}

pub fn simpmusic_hits(body: String) -> Vec<SimpMusicHit> {
    engine().lock().simpmusic.parse_search(&body)
}

pub fn simpmusic_lyrics_request(video_id: String) -> HttpRequest {
    engine().lock().simpmusic.lyrics_request(&video_id).into()
}

pub fn simpmusic_lyrics(body: String) -> Option<String> {
    engine().lock().simpmusic.parse_lyrics(&body)
}

pub fn paxsenix_lyrics_request(title: String, artist: String) -> HttpRequest {
    engine().lock().paxsenix.lyrics_request(&title, &artist).into()
}

pub fn paxsenix_lyrics(body: String) -> Option<String> {
    engine().lock().paxsenix.parse_lyrics(&body)
}


// ── preload planner ──

pub fn preload_plan(duration_ms: u64, position_ms: u64) -> Vec<PreloadStep> {
    plan_preloads(duration_ms, position_ms)
}

// ── audio lab ──

pub fn analyze_pcm(
    pcm: Vec<f32>,
    channels: u16,
    sample_rate: u32,
) -> Result<AnalysisReport, String> {
    crate::analysis::analyze_pcm(&pcm, channels, sample_rate)
}

pub fn analyze_file(bytes: Vec<u8>) -> Result<AnalysisReport, String> {
    crate::analysis::analyze_file(bytes)
}

pub fn parse_autoeq(graphic_eq_line: String) -> Vec<EqBand> {
    parse_graphic_eq(&graphic_eq_line)
}

// ── export: remux and tags ──

pub fn remux_webm(webm: Vec<u8>, tags: VorbisComment) -> Result<Vec<u8>, String> {
    remux_webm_to_ogg(&webm, &tags)
}

pub fn flac_from_mp4(mp4: Vec<u8>) -> Result<Vec<u8>, String> {
    extract_flac_from_mp4(&mp4)
}

pub fn tag_mp4_file(bytes: Vec<u8>, tags: VorbisComment) -> Result<Vec<u8>, String> {
    tag_mp4(&bytes, &tags)
}

// ── the same features, path- and base64-shaped for the bridge ──
//
// Files cross as paths (the app's documents and cache dirs are Dart's to
// know) and short binary payloads as base64, so megabyte audio never rides
// the JSON bridge as an array of numbers.

/// A downloaded .krc payload (base64) to LRC text.
pub fn kugou_to_lrc_base64(krc_base64: String) -> Option<String> {
    use base64::Engine;
    let bytes = base64::engine::general_purpose::STANDARD
        .decode(krc_base64.trim())
        .ok()?;
    kugou_to_lrc(bytes)
}

/// A file on disk (a cached or downloaded track) through the full analysis.
pub fn analyze_file_at(path: String) -> Result<AnalysisReport, String> {
    let bytes = std::fs::read(&path).map_err(|e| format!("cannot read {path}: {e}"))?;
    crate::analysis::analyze_file(bytes)
}

/// WebM/Opus on disk to an Ogg/Opus file with the tags written into it.
pub fn remux_webm_at(path: String, out_path: String, tags: VorbisComment) -> Result<(), String> {
    let bytes = std::fs::read(&path).map_err(|e| format!("cannot read {path}: {e}"))?;
    let ogg = remux_webm_to_ogg(&bytes, &tags)?;
    std::fs::write(&out_path, ogg).map_err(|e| format!("cannot write {out_path}: {e}"))
}

/// FLAC-in-MP4 on disk to a bare FLAC file.
pub fn flac_from_mp4_at(path: String, out_path: String) -> Result<(), String> {
    let bytes = std::fs::read(&path).map_err(|e| format!("cannot read {path}: {e}"))?;
    let flac = extract_flac_from_mp4(&bytes)?;
    std::fs::write(&out_path, flac).map_err(|e| format!("cannot write {out_path}: {e}"))
}

/// An MP4 on disk with its tags rewritten into the copy at [out_path].
pub fn tag_mp4_at(path: String, out_path: String, tags: VorbisComment) -> Result<(), String> {
    let bytes = std::fs::read(&path).map_err(|e| format!("cannot read {path}: {e}"))?;
    let tagged = tag_mp4(&bytes, &tags)?;
    std::fs::write(&out_path, tagged).map_err(|e| format!("cannot write {out_path}: {e}"))
}
