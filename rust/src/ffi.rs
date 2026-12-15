//! C ABI for the Dart side (`lib/bridge/native_core.dart`, over dart:ffi).
//!
//! One entry point instead of generated glue: `sora_call(method, args)` takes a
//! method name and a JSON object of arguments (snake_case keys, the same names
//! as the `api.rs` parameters) and returns a JSON string `{"ok": value}` or
//! `{"err": message}`. The caller frees it with `sora_free`.
//!
//! Extensions (Mornye plugins on QuickJS) are kept per thread: a QuickJS
//! runtime cannot move between threads, so Dart makes `ext_*` calls from one
//! isolate.

use std::cell::RefCell;
use std::collections::HashMap;
use std::ffi::{CStr, CString, c_char};

use serde::Serialize;
use serde::de::DeserializeOwned;
use serde_json::{Value, json};

use crate::api;
use crate::extensions::runtime::Extension;

struct Loaded {
    next_id: u32,
    by_id: HashMap<u32, Extension>,
}

thread_local! {
    static EXTENSIONS: RefCell<Loaded> = RefCell::new(Loaded {
        next_id: 1,
        by_id: HashMap::new(),
    });
}

fn arg<T: DeserializeOwned>(args: &Value, key: &str) -> Result<T, String> {
    serde_json::from_value(args.get(key).cloned().unwrap_or(Value::Null))
        .map_err(|e| format!("argument `{key}`: {e}"))
}

fn to<T: Serialize>(value: T) -> Result<Value, String> {
    serde_json::to_value(value).map_err(|e| e.to_string())
}

fn with_extension<R>(
    id: u32,
    f: impl FnOnce(&Extension) -> Result<R, String>,
) -> Result<R, String> {
    EXTENSIONS.with(|cell| {
        let loaded = cell.borrow();
        let ext = loaded
            .by_id
            .get(&id)
            .ok_or_else(|| format!("no extension with id {id}"))?;
        f(ext)
    })
}

/// Run one core method. Public so it can be tested without raw pointers.
// Methods that return () reply {"ok": null}; wrapping them in to() is intended.
#[allow(clippy::unit_arg)]
pub fn dispatch(method: &str, a: &Value) -> Result<Value, String> {
    match method {
        // engine and session
        "init_engine" => to(api::init_engine(arg(a, "cache_budget_bytes")?)),
        "record_listen" => to(api::record_listen(
            arg(a, "track")?,
            arg(a, "listened_ms")?,
            arg(a, "now_ms")?,
        )),
        "history" => to(api::history(arg(a, "max")?)),
        "clear_history" => to(api::clear_history()),
        "top_tracks" => to(api::top_tracks(arg(a, "max")?)),
        "remember_search" => to(api::remember_search(arg(a, "query")?)),
        "recent_searches" => to(api::recent_searches()),
        "forget_search" => to(api::forget_search(arg(a, "query")?)),
        "clear_recent_searches" => to(api::clear_recent_searches()),
        "set_sleep_timer_minutes" => to(api::set_sleep_timer_minutes(
            arg(a, "minutes")?,
            arg(a, "now_ms")?,
        )),
        "set_sleep_at_end_of_track" => to(api::set_sleep_at_end_of_track()),
        "cancel_sleep_timer" => to(api::cancel_sleep_timer()),
        "sleep_timer" => to(api::sleep_timer()),
        "sleep_check" => to(api::sleep_check(arg(a, "now_ms")?, arg(a, "track_ended")?)),
        "set_tuning" => to(api::set_tuning(
            arg(a, "speed")?,
            arg(a, "pitch_semitones")?,
        )),
        "tuning" => to(api::tuning()),
        "save_session" => to(api::save_session()),
        "restore_session" => to(api::restore_session(arg(a, "json")?)),
        // search and ranking
        "search_request" => to(api::search_request(arg(a, "query")?)),
        "ingest_search_results" => to(api::ingest_search_results(
            arg(a, "query")?,
            arg(a, "body")?,
        )),
        "rank_tracks" => to(api::rank_tracks(arg(a, "query")?, arg(a, "tracks")?)),
        // queue and transport
        "set_queue" => to(api::set_queue(arg(a, "tracks")?, arg(a, "start_index")?)),
        "play_next" => to(api::play_next(arg(a, "track")?)),
        "add_to_queue" => to(api::add_to_queue(arg(a, "track")?)),
        "remove_from_queue" => to(api::remove_from_queue(arg(a, "index")?)),
        "move_in_queue" => to(api::move_in_queue(arg(a, "from")?, arg(a, "to")?)),
        "skip_next" => to(api::skip_next()),
        "skip_previous" => to(api::skip_previous()),
        "set_repeat_mode" => to(api::set_repeat_mode(arg(a, "mode")?)),
        "set_shuffle" => to(api::set_shuffle(arg(a, "on")?, arg(a, "seed")?)),
        "set_playing" => to(api::set_playing(arg(a, "playing")?)),
        "set_position" => to(api::set_position(arg(a, "position_ms")?)),
        "set_buffering" => to(api::set_buffering(arg(a, "buffering")?)),
        "player_snapshot" => to(api::player_snapshot()),
        "queue_tracks" => to(api::queue_tracks()),
        "play_at" => to(api::play_at(arg(a, "index")?)),
        "clear_queue" => to(api::clear_queue()),
        "upcoming" => to(api::upcoming(arg(a, "max")?)),
        // streams, cache, lyrics
        "set_quality" => to(api::set_quality(arg(a, "quality")?)),
        "choose_format" => to(api::choose_format(arg(a, "formats")?)),
        "chunk_plan" => to(api::chunk_plan(
            arg(a, "total")?,
            arg(a, "from")?,
            arg(a, "chunk_size")?,
            arg(a, "window")?,
        )),
        "buffer_target" => to(api::buffer_target(
            arg(a, "metered")?,
            arg(a, "screen_off")?,
        )),
        "cache_insert" => to(api::cache_insert(
            arg(a, "key")?,
            arg(a, "bytes")?,
            arg::<Option<bool>>(a, "pinned")?.unwrap_or(false),
        )),
        "cache_used_bytes" => to(api::cache_used_bytes()),
        "cache_clear_unpinned" => to(api::cache_clear_unpinned()),
        "load_lyrics" => to(api::load_lyrics(arg(a, "lrc")?)),
        "active_lyric_line" => to(api::active_lyric_line(arg(a, "position_ms")?)),
        "timecode" => to(api::timecode(arg(a, "ms")?)),
        // providers and network
        "set_provider_enabled" => to(api::set_provider_enabled(arg(a, "kind")?, arg(a, "on")?)),
        "enabled_providers" => to(api::enabled_providers()),
        "set_offline" => to(api::set_offline(arg(a, "offline")?)),
        "search_http_request" => to(api::search_http_request(arg(a, "query")?)),
        "player_http_request" => to(api::player_http_request(arg(a, "video_id")?)),
        "resolve_stream" => to(api::resolve_stream(arg(a, "body")?)),
        // the FEATURES.md backlog: providers, suggestions, lyrics sources,
        // preload, audio lab, export
        "suggestions_request" => to(api::suggestions_request(arg(a, "query")?)),
        "parse_suggestions" => to(api::parse_suggestions(arg(a, "body")?)),
        "set_provider_order" => to(api::set_provider_order(arg(a, "order")?)),
        "jiosaavn_search_request" => to(api::jiosaavn_search_request(arg(a, "query")?)),
        "parse_jiosaavn_search" => to(api::parse_jiosaavn_search(arg(a, "body")?)),
        "jiosaavn_song_request" => to(api::jiosaavn_song_request(arg(a, "song_id")?)),
        "jiosaavn_media_url" => to(api::jiosaavn_media_url(arg(a, "body")?)),
        "set_soundcloud_client_id" => to(api::set_soundcloud_client_id(arg(a, "client_id")?)),
        "soundcloud_search_request" => to(api::soundcloud_search_request(arg(a, "query")?)),
        "parse_soundcloud_search" => to(api::parse_soundcloud_search(arg(a, "body")?)),
        "soundcloud_streams_request" => to(api::soundcloud_streams_request(arg(a, "track_id")?)),
        "soundcloud_parse_streams" => to(api::soundcloud_parse_streams(arg(a, "body")?)),
        "set_lyrics_tokens" => to(api::set_lyrics_tokens(
            arg(a, "musixmatch")?,
            arg(a, "genius")?,
        )),
        "kugou_search_request" => to(api::kugou_search_request(
            arg(a, "keyword")?,
            arg(a, "duration_ms")?,
        )),
        "parse_kugou_candidates" => to(api::parse_kugou_candidates(arg(a, "xml")?)),
        "kugou_download_request" => to(api::kugou_download_request(
            arg(a, "candidate")?,
            arg(a, "keyword")?,
        )),
        "kugou_to_lrc" => to(api::kugou_to_lrc(arg(a, "krc")?)),
        "musixmatch_matcher_request" => to(api::musixmatch_matcher_request(
            arg(a, "title")?,
            arg(a, "artist")?,
        )),
        "musixmatch_richsync_request" => to(api::musixmatch_richsync_request(arg(a, "track_id")?)),
        "musixmatch_lyrics_request" => to(api::musixmatch_lyrics_request(
            arg(a, "title")?,
            arg(a, "artist")?,
        )),
        "musixmatch_track_id" => to(api::musixmatch_track_id(arg(a, "body")?)),
        "musixmatch_richsync" => to(api::musixmatch_richsync(arg(a, "body")?)),
        "musixmatch_plain_lyrics" => to(api::musixmatch_plain_lyrics(arg(a, "body")?)),
        "genius_search_request" => to(api::genius_search_request(arg(a, "query")?)),
        "genius_hits" => to(api::genius_hits(arg(a, "body")?)),
        "genius_page_request" => to(api::genius_page_request(arg(a, "url")?)),
        "genius_extract_lyrics" => to(api::genius_extract_lyrics(arg(a, "html")?)),
        // the token-less lyric sources of round seven
        "betterlyrics_lyrics_request" => to(api::betterlyrics_lyrics_request(
            arg(a, "title")?,
            arg(a, "artist")?,
            arg(a, "duration_sec")?,
        )),
        "betterlyrics_lyrics" => to(api::betterlyrics_lyrics(arg(a, "body")?)),
        "youlyplus_mirrors" => to(api::youlyplus_mirrors()),
        "youlyplus_lyrics_request" => to(api::youlyplus_lyrics_request(
            arg(a, "mirror")?,
            arg(a, "title")?,
            arg(a, "artist")?,
            arg(a, "duration_sec")?,
        )),
        "youlyplus_lyrics" => to(api::youlyplus_lyrics(arg(a, "body")?)),
        "simpmusic_search_request" => to(api::simpmusic_search_request(arg(a, "query")?)),
        "simpmusic_hits" => to(api::simpmusic_hits(arg(a, "body")?)),
        "simpmusic_lyrics_request" => to(api::simpmusic_lyrics_request(arg(a, "video_id")?)),
        "simpmusic_lyrics" => to(api::simpmusic_lyrics(arg(a, "body")?)),
        "paxsenix_lyrics_request" => to(api::paxsenix_lyrics_request(
            arg(a, "title")?,
            arg(a, "artist")?,
        )),
        "paxsenix_lyrics" => to(api::paxsenix_lyrics(arg(a, "body")?)),
        "preload_plan" => to(api::preload_plan(
            arg(a, "duration_ms")?,
            arg(a, "position_ms")?,
        )),
        "analyze_pcm" => to(api::analyze_pcm(
            arg(a, "pcm")?,
            arg(a, "channels")?,
            arg(a, "sample_rate")?,
        )),
        "analyze_file" => to(api::analyze_file(arg(a, "bytes")?)),
        "parse_autoeq" => to(api::parse_autoeq(arg(a, "graphic_eq_line")?)),
        "remux_webm" => to(api::remux_webm(arg(a, "webm")?, arg(a, "tags")?)),
        "flac_from_mp4" => to(api::flac_from_mp4(arg(a, "mp4")?)),
        "tag_mp4_file" => to(api::tag_mp4_file(arg(a, "bytes")?, arg(a, "tags")?)),
        // extensions (Mornye plugins)
        "ext_load" => {
            let manifest: String = arg(a, "manifest_json")?;
            let script: String = arg(a, "script")?;
            let ext = Extension::load(&manifest, &script).map_err(|e| e.to_string())?;
            let id = EXTENSIONS.with(|cell| {
                let mut loaded = cell.borrow_mut();
                let id = loaded.next_id;
                loaded.next_id += 1;
                loaded.by_id.insert(id, ext);
                id
            });
            to(id)
        }
        "ext_unload" => {
            let id: u32 = arg(a, "id")?;
            to(EXTENSIONS.with(|cell| cell.borrow_mut().by_id.remove(&id).is_some()))
        }
        "ext_list" => to(EXTENSIONS.with(|cell| {
            let mut ids: Vec<u32> = cell.borrow().by_id.keys().copied().collect();
            ids.sort_unstable();
            ids
        })),
        "ext_call" => {
            let id: u32 = arg(a, "id")?;
            let method: String = arg(a, "method")?;
            let call_args: Vec<Value> = arg::<Option<Vec<Value>>>(a, "args")?.unwrap_or_default();
            with_extension(id, |ext| {
                ext.call(&method, &call_args).map_err(|e| e.to_string())
            })
        }
        "ext_logs" => {
            let id: u32 = arg(a, "id")?;
            with_extension(id, |ext| to(ext.logs()))
        }
        "ext_pending_requests" => {
            let id: u32 = arg(a, "id")?;
            // Only the requests still waiting: each with its index in the
            // log, so Dart can answer it with `ext_reply`.
            with_extension(id, |ext| {
                let pending = ext.unanswered_requests();
                let list: Vec<Value> = pending
                    .into_iter()
                    .map(|(index, request)| {
                        json!({
                            "index": index,
                            "url": request.url,
                            "method": request.method,
                            "body": request.body,
                            "headers": request.headers,
                            "user_agent": request.user_agent,
                        })
                    })
                    .collect();
                to(list)
            })
        }
        "ext_reply" => {
            // Dart answers one pending request: the index ext_pending_requests
            // gave, and the reply it fetched itself — `{"status", "headers",
            // "body"}` or `{"error"}`. The extension call that asked for the
            // network is then replayed and served from the store.
            let id: u32 = arg(a, "id")?;
            let index: usize = arg(a, "index")?;
            let reply: String = arg(a, "reply")?;
            with_extension(id, |ext| to(ext.provide_reply(index, reply)))
        }
        "ext_settings_defaults" => {
            let id: u32 = arg(a, "id")?;
            with_extension(id, |ext| to(ext.settings_defaults()))
        }
        other => Err(format!("unknown method `{other}`")),
    }
}

fn call_json(method: &str, args: &str) -> String {
    let parsed: Result<Value, String> = if args.trim().is_empty() {
        Ok(Value::Object(Default::default()))
    } else {
        serde_json::from_str(args).map_err(|e| format!("arguments are not JSON: {e}"))
    };
    let reply = match parsed.and_then(|a| dispatch(method, &a)) {
        Ok(value) => json!({ "ok": value }),
        Err(message) => json!({ "err": message }),
    };
    reply.to_string()
}

/// Call one core method; see the module docs for the JSON shapes.
///
/// # Safety
/// `method` and `args` must be null or valid NUL-terminated UTF-8 strings that
/// stay alive for the call. The returned pointer must be released with
/// [`sora_free`] exactly once.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sora_call(method: *const c_char, args: *const c_char) -> *mut c_char {
    let read = |ptr: *const c_char| -> Result<String, String> {
        if ptr.is_null() {
            return Ok(String::new());
        }
        // SAFETY: the caller guarantees a valid NUL-terminated string.
        unsafe { CStr::from_ptr(ptr) }
            .to_str()
            .map(str::to_owned)
            .map_err(|e| format!("not UTF-8: {e}"))
    };
    let out = match (read(method), read(args)) {
        (Ok(m), Ok(a)) => call_json(&m, &a),
        (Err(e), _) | (_, Err(e)) => json!({ "err": e }).to_string(),
    };
    // serde_json escapes NUL, so this never fails; fall back to an empty string.
    CString::new(out).unwrap_or_default().into_raw()
}

/// Free a string returned by [`sora_call`].
///
/// # Safety
/// `ptr` must be null or a pointer returned by `sora_call` that has not been
/// freed yet.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn sora_free(ptr: *mut c_char) {
    if !ptr.is_null() {
        // SAFETY: the pointer came from CString::into_raw in sora_call.
        drop(unsafe { CString::from_raw(ptr) });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_stateless_method_returns_ok() {
        let reply: Value =
            serde_json::from_str(&call_json("timecode", r#"{"ms": 65000}"#)).unwrap();
        assert_eq!(reply["ok"], "1:05");
    }

    #[test]
    fn unknown_methods_and_bad_arguments_are_errors() {
        let reply: Value = serde_json::from_str(&call_json("nope", "{}")).unwrap();
        assert!(reply["err"].as_str().unwrap().contains("unknown method"));
        let reply: Value = serde_json::from_str(&call_json("timecode", r#"{"ms": "x"}"#)).unwrap();
        assert!(reply["err"].as_str().unwrap().contains("ms"));
        let reply: Value = serde_json::from_str(&call_json("timecode", "not json")).unwrap();
        assert!(reply["err"].as_str().unwrap().contains("not JSON"));
    }

    #[test]
    fn calling_a_missing_extension_is_an_error() {
        let reply: Value = serde_json::from_str(&call_json(
            "ext_call",
            r#"{"id": 999, "method": "searchTracks"}"#,
        ))
        .unwrap();
        assert!(reply["err"].as_str().unwrap().contains("999"));
    }

    #[test]
    fn the_c_abi_round_trips_and_frees() {
        let method = CString::new("timecode").unwrap();
        let args = CString::new(r#"{"ms": 1000}"#).unwrap();
        // SAFETY: both strings are valid and alive; the result is freed once.
        unsafe {
            let out = sora_call(method.as_ptr(), args.as_ptr());
            let text = CStr::from_ptr(out).to_str().unwrap().to_owned();
            sora_free(out);
            let reply: Value = serde_json::from_str(&text).unwrap();
            assert_eq!(reply["ok"], "0:01");
        }
    }
}
