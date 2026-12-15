//! Lyric source clients beyond LRCLIB (FEATURES.md, Lyrics).
//!
//! Every source is two halves — request building and response parsing — the
//! same split the providers use: Dart sends the request with the platform
//! client and hands the body back here. None of them needs an account; the
//! two that need a token (Musixmatch, Genius) take it from Settings so the
//! user supplies their own.
//!
//! * KuGou: the public `krc.kugou.com` API every desktop lyric client uses;
//!   no key. Results arrive as .krc — XOR'd then gzipped — and convert to LRC.
//! * Musixmatch: the official `api.musixmatch.com` surface with the user's own
//!   token: matcher (finding the track) then richsync (synced) or plain text.
//! * Genius: the public `api.genius.com` search plus the song page's own
//!   lyrics markup, stripped to plain text (unsynced).

use crate::providers::{ProviderError, ProviderRequest};
use serde::{Deserialize, Serialize};

/// A KuGou search candidate: the identifiers the download call needs.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct KuGouCandidate {
    pub id: String,
    pub access_key: String,
    pub duration_ms: u64,
}

pub struct KuGou {
    pub base: String,
}

impl Default for KuGou {
    fn default() -> Self {
        Self {
            base: "http://krc.kugou.com".into(),
        }
    }
}

/// The key the .krc payload is XOR'd with before the gzip layer.
const KRC_XOR_KEY: &[u8] = b"@Gaw^2tGQ23-=";

impl KuGou {
    /// The search every desktop lyric widget makes: keyword plus the track's
    /// duration in milliseconds (which makes matches precise).
    pub fn search_request(&self, keyword: &str, duration_ms: u64) -> ProviderRequest {
        let query = url::form_urlencoded::Serializer::new(String::new())
            .append_pair("keyword", keyword)
            .append_pair("duration", &duration_ms.to_string())
            .append_pair("hash", "")
            .finish();
        ProviderRequest {
            method: "GET",
            url: format!("{}/search?{}", self.base, query),
            headers: Vec::new(),
            body: None,
        }
    }

    /// The download of a candidate's .krc payload.
    pub fn download_request(&self, candidate: &KuGouCandidate, keyword: &str) -> ProviderRequest {
        let query = url::form_urlencoded::Serializer::new(String::new())
            .append_pair("ver", "1")
            .append_pair("client", "pc")
            .append_pair("id", &candidate.id)
            .append_pair("keyword", keyword)
            .append_pair("duration", &candidate.duration_ms.to_string())
            .append_pair("accesskey", &candidate.access_key)
            .finish();
        ProviderRequest {
            method: "GET",
            url: format!("{}/download?{}", self.base, query),
            headers: Vec::new(),
            body: None,
        }
    }

    /// The `<candidates>` XML into its `<kd>` entries.
    pub fn parse_candidates(&self, xml: &str) -> Vec<KuGouCandidate> {
        let mut out = Vec::new();
        for block in xml.split("<kd ").skip(1) {
            let id = xml_tag_text(block, "id");
            let access_key = xml_tag_text(block, "accesskey");
            if let (Some(id), Some(access_key)) = (id, access_key) {
                let duration_ms = xml_attr(block, "duration")
                    .and_then(|d| d.parse::<u64>().ok())
                    .unwrap_or(0);
                out.push(KuGouCandidate {
                    id,
                    access_key,
                    duration_ms,
                });
            }
        }
        out
    }

    /// A .krc payload (bytes as downloaded) to its LRC text: XOR off, gunzip,
    /// then the KRC line grammar to LRC timestamps.
    pub fn decrypt_krc(&self, bytes: &[u8]) -> Option<String> {
        use std::io::Read;
        let xored: Vec<u8> = bytes
            .iter()
            .zip(KRC_XOR_KEY.iter().cycle())
            .map(|(b, k)| b ^ k)
            .collect();
        let mut text = String::new();
        flate2::read::GzDecoder::new(xored.as_slice())
            .read_to_string(&mut text)
            .ok()?;
        (!text.is_empty()).then_some(text)
    }

    /// KRC lines carry `[start_ms,duration]` heads and per-word timings
    /// `word(start,len,0)`; LRC wants `[m:ss.cc]` and bare words. Metadata
    /// tags pass through, `[id:…]` is dropped (it is KuGou's own).
    pub fn krc_to_lrc(&self, krc: &str) -> String {
        let mut out = String::new();
        for line in krc.lines() {
            let line = line.trim();
            if line.is_empty() || !line.starts_with('[') {
                continue;
            }
            if let Some(close) = line.find(']') {
                let inner = &line[1..close];
                if let Some((start, _)) = inner.split_once(',')
                    && let Ok(start_ms) = start.trim().parse::<i64>()
                {
                    let words = strip_word_timings(&line[close + 1..]);
                    out.push_str(&format!("[{}]{}\n", lrc_stamp(start_ms), words.trim()));
                    continue;
                }
                // A metadata tag: [ti:..] [ar:..] [al:..] [by:..] [offset:..] keep
                // their LRC meaning; [id:..] [hash:..] [sign:..] are KuGou's own.
                let tag = inner.split(':').next().unwrap_or_default();
                if matches!(tag, "id" | "hash" | "sign" | "total") {
                    continue;
                }
                out.push_str(line);
                out.push('\n');
            }
        }
        out
    }
}

fn xml_tag_text(block: &str, tag: &str) -> Option<String> {
    let open = format!("<{tag}>");
    let close = format!("</{tag}>");
    let start = block.find(&open)? + open.len();
    let end = block[start..].find(&close)? + start;
    Some(block[start..end].trim().to_string())
}

fn xml_attr(block: &str, name: &str) -> Option<String> {
    let needle = format!("{name}=\"");
    let start = block.find(&needle)? + needle.len();
    let end = block[start..].find('"')? + start;
    Some(block[start..end].to_string())
}

/// `[m:ss.cc]` from milliseconds; a negative lead-in clamps to zero.
fn lrc_stamp(ms: i64) -> String {
    let ms = ms.max(0) as u64;
    let total_cs = ms / 10;
    let (m, s, cs) = (total_cs / 6000, (total_cs % 6000) / 100, total_cs % 100);
    format!("{m:02}:{s:02}.{cs:02}")
}

/// `word(13450,300,0)` → `word`: strip every parenthesised timing run.
fn strip_word_timings(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut depth = 0usize;
    for c in text.chars() {
        if c == '(' {
            // Only a timing paren: digits, commas and the trailing `0`.
            depth += 1;
        } else if c == ')' && depth > 0 {
            depth -= 1;
        } else if depth == 0 {
            out.push(c);
        }
    }
    out
}

/// Inline stamps out of an LRC line — the `<00:13.45>` word stamps an elrc
/// carries and the parenthesised timings KuGou appends. Only stamp-shaped
/// brackets are dropped: a literal `<3` or a note in brackets stays.
pub fn strip_inline_stamps(text: &str) -> String {
    let chars: Vec<char> = text.chars().collect();
    let mut out = String::with_capacity(text.len());
    let mut i = 0usize;
    while i < chars.len() {
        let c = chars[i];
        if (c == '<' || c == '(') && let Some(len) = stamp_run(&chars, i) {
            i += len;
            continue;
        }
        out.push(c);
        i += 1;
    }
    out
}

/// The full bracket run at [i] when its inside is stamp-shaped (digits,
/// `:`, `.` and `,` only), else None. Mirrors strip_word_timings' shapes.
fn stamp_run(chars: &[char], i: usize) -> Option<usize> {
    let close = if chars[i] == '<' { '>' } else { ')' };
    for (k, c) in chars[i + 1..].iter().enumerate() {
        if *c == close {
            let inner: String = chars[i + 1..i + 1 + k].iter().collect();
            let stamp = !inner.is_empty()
                && inner
                    .chars()
                    .all(|c| c.is_ascii_digit() || c == ':' || c == '.' || c == ',');
            return stamp.then_some(k + 2);
        }
        if *c == '<' || *c == '(' || *c == '>' || *c == ')' {
            return None; // a nested or mismatched bracket: not a stamp
        }
    }
    None
}

// ── Musixmatch ────────────────────────────────────────────────────────────

pub struct Musixmatch {
    pub base: String,
    /// The user's own token, from Settings > Lyrics (no account is created).
    pub user_token: String,
}

impl Default for Musixmatch {
    fn default() -> Self {
        Self {
            base: "http://api.musixmatch.com".into(),
            user_token: String::new(),
        }
    }
}

impl Musixmatch {
    fn configured(&self) -> Result<(), ProviderError> {
        if self.user_token.trim().is_empty() {
            return Err(ProviderError::NotConfigured("musixmatch"));
        }
        Ok(())
    }

    fn call(
        &self,
        endpoint: &str,
        params: &[(&str, &str)],
    ) -> Result<ProviderRequest, ProviderError> {
        self.configured()?;
        let mut serializer = url::form_urlencoded::Serializer::new(String::new());
        serializer.append_pair("format", "json");
        serializer.append_pair("usertoken", &self.user_token);
        serializer.append_pair("app_id", "sora");
        for (k, v) in params {
            serializer.append_pair(k, v);
        }
        Ok(ProviderRequest {
            method: "GET",
            url: format!("{}/ws/1.1/{}?{}", self.base, endpoint, serializer.finish()),
            headers: Vec::new(),
            body: None,
        })
    }

    /// Find the track id for a title/artist pair (`matcher.track.get`).
    pub fn matcher_request(
        &self,
        title: &str,
        artist: &str,
    ) -> Result<ProviderRequest, ProviderError> {
        self.call(
            "matcher.track.get",
            &[("q_track", title), ("q_artist", artist)],
        )
    }

    /// Synced lines for a matched track (`track.richsync.get`).
    pub fn richsync_request(&self, track_id: u64) -> Result<ProviderRequest, ProviderError> {
        self.call("track.richsync.get", &[("track_id", &track_id.to_string())])
    }

    /// Plain text lyrics for a title/artist pair (`matcher.lyrics.get`).
    pub fn lyrics_request(
        &self,
        title: &str,
        artist: &str,
    ) -> Result<ProviderRequest, ProviderError> {
        self.call(
            "matcher.lyrics.get",
            &[("q_track", title), ("q_artist", artist)],
        )
    }

    pub fn parse_track_id(&self, json: &str) -> Option<u64> {
        let root: serde_json::Value = serde_json::from_str(json).ok()?;
        root.pointer("/message/body/track/track_id")
            .and_then(|t| t.as_u64())
    }

    /// richsync lines to LRC (`lstart` is seconds since the track begins).
    pub fn parse_richsync(&self, json: &str) -> Option<String> {
        let root: serde_json::Value = serde_json::from_str(json).ok()?;
        let lines = root
            .pointer("/message/body/richsync/richsync_lines")
            .and_then(|l| l.as_array())?;
        let mut out = String::new();
        for line in lines {
            let text = line.get("ls").and_then(|l| l.as_str()).unwrap_or_default();
            let start = line
                .get("lstart")
                .and_then(|s| match s {
                    serde_json::Value::Number(n) => n.as_f64(),
                    // The API sends the seconds as a string.
                    serde_json::Value::String(t) => t.parse::<f64>().ok(),
                    _ => None,
                })
                .unwrap_or(0.0);
            let ms = (start * 1000.0).round() as i64;
            out.push_str(&format!("[{}]{}\n", lrc_stamp(ms), text));
        }
        (!out.is_empty()).then_some(out)
    }

    pub fn parse_plain_lyrics(&self, json: &str) -> Option<String> {
        let root: serde_json::Value = serde_json::from_str(json).ok()?;
        let body = root
            .pointer("/message/body/lyrics/lyrics_body")?
            .as_str()?
            .to_string();
        // The trailing "This Lyrics is NOT for Commercial use" banner.
        let trimmed = body
            .split("******* This Lyrics is NOT for Commercial use *******")
            .next()
            .unwrap_or(&body)
            .trim();
        (!trimmed.is_empty()).then(|| trimmed.to_string())
    }
}

// ── Genius ─────────────────────────────────────────────────────────────────

/// One Genius search hit: the song id and its page URL.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct GeniusHit {
    pub id: u64,
    pub title: String,
    pub artist: String,
    pub url: String,
}

pub struct Genius {
    pub base: String,
    /// The user's own access token, from Settings > Lyrics.
    pub token: String,
}

impl Default for Genius {
    fn default() -> Self {
        Self {
            base: "https://api.genius.com".into(),
            token: String::new(),
        }
    }
}

impl Genius {
    fn configured(&self) -> Result<(), ProviderError> {
        if self.token.trim().is_empty() {
            return Err(ProviderError::NotConfigured("genius"));
        }
        Ok(())
    }

    pub fn search_request(&self, query: &str) -> Result<ProviderRequest, ProviderError> {
        self.configured()?;
        let q = url::form_urlencoded::Serializer::new(String::new())
            .append_pair("q", query)
            .finish();
        Ok(ProviderRequest {
            method: "GET",
            url: format!("{}/search?{}", self.base, q),
            headers: vec![("Authorization".into(), format!("Bearer {}", self.token))],
            body: None,
        })
    }

    pub fn parse_search(&self, json: &str) -> Vec<GeniusHit> {
        let Ok(root) = serde_json::from_str::<serde_json::Value>(json) else {
            return Vec::new();
        };
        let empty = serde_json::Value::Array(Vec::new());
        let hits = root
            .pointer("/response/hits")
            .unwrap_or(&empty)
            .as_array()
            .cloned()
            .unwrap_or_default();
        hits.iter()
            .filter_map(|h| {
                let result = h.get("result")?;
                Some(GeniusHit {
                    id: result.get("id").and_then(|i| i.as_u64()).unwrap_or(0),
                    title: result
                        .get("title_with_featured")
                        .or_else(|| result.get("title"))
                        .and_then(|t| t.as_str())?
                        .to_string(),
                    artist: result
                        .pointer("/primary_artist/name")
                        .and_then(|a| a.as_str())
                        .unwrap_or_default()
                        .to_string(),
                    url: result.get("url").and_then(|u| u.as_str())?.to_string(),
                })
            })
            .collect()
    }

    /// The song's own page, which carries the lyrics markup server-side.
    pub fn page_request(&self, url: &str) -> ProviderRequest {
        ProviderRequest {
            method: "GET",
            url: url.to_string(),
            headers: vec![
                (
                    "User-Agent".into(),
                    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36".into(),
                ),
                ("Accept".into(), "text/html".into()),
            ],
            body: None,
        }
    }

    /// The lyrics out of a song page: the `data-lyrics-container` div's markup,
    /// tags stripped, line breaks kept. Unsynced text — Genius has no timing.
    pub fn extract_lyrics(&self, html: &str) -> Option<String> {
        let marker = "data-lyrics-container=\"true\"";
        let start = html.find(marker)?;
        // From the marker forward to the div's opening tag end, then to the
        // matching closing </div> (no nested divs carry lyrics; annotations
        // are <a> and <span> inside).
        let open_end = html[start..].find('>')? + start;
        let close = html[open_end..].find("</div>")? + open_end;
        let inner = &html[open_end + 1..close];
        // Strip tags by scanning: the lyrics run to the first closing div, with
        // annotation links and spans inside carrying no nested divs.
        let mut text = String::with_capacity(inner.len());
        let mut in_tag = false;
        for c in inner.chars() {
            match c {
                '<' => in_tag = true,
                '>' => in_tag = false,
                _ if !in_tag => text.push(c),
                _ => {}
            }
        }
        let lyrics = text
            .replace("\r\n", "\n")
            .replace('\r', "\n")
            .replace("&amp;", "&")
            .replace("&#x27;", "'")
            .replace("&#39;", "'")
            .replace("&quot;", "\"")
            .replace("&lt;", "<")
            .replace("&gt;", ">")
            .replace("&nbsp;", " ")
            .trim()
            .to_string();
        (!lyrics.is_empty()).then_some(lyrics)
    }
}

// ── BetterLyrics ───────────────────────────────────────────────────────────

/// The Better Lyrics extension's REST surface (`lyrics-api.boidu.dev`): title,
/// artist and duration in seconds in, Apple-shaped TTML out. No key; a miss
/// answers 401, which the Dart side reads as "no lyrics".
pub struct BetterLyrics {
    pub base: String,
}

impl Default for BetterLyrics {
    fn default() -> Self {
        Self {
            base: "https://lyrics-api.boidu.dev".into(),
        }
    }
}

impl BetterLyrics {
    /// `GET /getLyrics?s={title}&a={artist}&d={seconds}` — `d` only when the
    /// duration is known (it sharpens the match; without it the top hit may be
    /// a different cut).
    pub fn lyrics_request(&self, title: &str, artist: &str, duration_sec: u64) -> ProviderRequest {
        let mut query = url::form_urlencoded::Serializer::new(String::new());
        query.append_pair("s", title).append_pair("a", artist);
        if duration_sec > 0 {
            query.append_pair("d", &duration_sec.to_string());
        }
        ProviderRequest {
            method: "GET",
            url: format!("{}/getLyrics?{}", self.base, query.finish()),
            headers: vec![
                (
                    "User-Agent".into(),
                    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36".into(),
                ),
                ("Accept".into(), "application/json".into()),
            ],
            body: None,
        }
    }

    /// `{"ttml": "<tt …>"}` to line-level LRC — the word stamps flatten into
    /// their line, which is what the lyrics pane animates.
    pub fn parse_lyrics(&self, json: &str) -> Option<String> {
        let root: serde_json::Value = serde_json::from_str(json).ok()?;
        let ttml = root.get("ttml")?.as_str()?;
        let lrc = ttml_to_lrc(ttml);
        (!lrc.trim().is_empty()).then_some(lrc)
    }
}

/// TTML to LRC: every `<p begin="…">` line becomes one `[mm:ss.cc]` line.
/// `begin` accepts the clock forms (`h:mm:ss.frac`, `m:ss.frac`) and the
/// offset forms (`12.34s`, `12345ms`, a bare seconds number); inner tags are
/// stripped (the word stamps stay, the markup goes) and entities unescaped.
/// Elements without a `begin` (the header divs) drop out on their own.
pub fn ttml_to_lrc(ttml: &str) -> String {
    let mut out = String::new();
    for block in ttml.split("<p ").skip(1) {
        // No <p> nests inside another, so the first </p> closes this one.
        let Some(close) = block.find("</p>") else { continue };
        let body = &block[..close];
        // The opening tag runs to the first '>' after the begin attribute; the
        // line's own text sits between that and </p>.
        let begin_attr = attr_value(body, "begin");
        let Some(begin) = begin_attr.as_deref().and_then(ttml_begin_to_ms) else {
            continue;
        };
        let attr_pos = body
            .find(&format!("begin=\"{}\"", begin_attr.as_deref().unwrap_or_default()))
            .map(|p| p + begin_attr.as_deref().unwrap_or_default().len())
            .unwrap_or(0);
        let text_start = match body[attr_pos..].find('>') {
            Some(g) => attr_pos + g + 1,
            None => continue,
        };
        let raw = &body[text_start..close];
        let text = strip_tags(raw);
        if !text.is_empty() {
            out.push_str(&format!("[{}]{}\n", lrc_stamp(begin as i64), text));
        }
    }
    out
}

/// `12.34s` / `12345ms` / `h:mm:ss.frac` / `m:ss.frac` / bare seconds → ms.
fn ttml_begin_to_ms(value: &str) -> Option<u64> {
    let v = value.trim().trim_matches('"');
    if let Some(n) = v.strip_suffix("ms") {
        return n.parse::<f64>().ok().map(|ms| ms.round().max(0.0) as u64);
    }
    if let Some(n) = v.strip_suffix('s') {
        return n
            .parse::<f64>()
            .ok()
            .map(|s| (s * 1000.0).round().max(0.0) as u64);
    }
    if v.contains(':') {
        let mut seconds = 0.0;
        let mut mult = 1.0;
        for part in v.split(':').rev() {
            seconds += part.trim().parse::<f64>().ok()? * mult;
            mult *= 60.0;
        }
        return Some((seconds * 1000.0).round().max(0.0) as u64);
    }
    v.parse::<f64>()
        .ok()
        .map(|s| (s * 1000.0).round().max(0.0) as u64)
}

/// The value of `name="…"` inside one tag's opening text.
fn attr_value(tag_text: &str, name: &str) -> Option<String> {
    let needle = format!("{name}=\"");
    let start = tag_text.find(&needle)? + needle.len();
    let end = tag_text[start..].find('"')? + start;
    Some(tag_text[start..end].to_string())
}

/// Tags out, entities unescaped — the words of a TTML line in one string.
fn strip_tags(markup: &str) -> String {
    let mut text = String::with_capacity(markup.len());
    let mut in_tag = false;
    for c in markup.chars() {
        match c {
            '<' => in_tag = true,
            '>' => in_tag = false,
            _ if !in_tag => text.push(c),
            _ => {}
        }
    }
    decode_entities(&text).trim().to_string()
}

/// The handful of named and numeric entities Apple's TTML carries.
fn decode_entities(text: &str) -> String {
    text.replace("&amp;", "&")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&quot;", "\"")
        .replace("&apos;", "'")
        .replace("&#39;", "'")
        .replace("&nbsp;", " ")
}

// ── YouLyPlus (the Lyrics+ community mirrors) ──────────────────────────────

/// The word-synced Lyrics+ backend YouLyPlus reads. Community-run, so the
/// mirrors come and go; every one is tried in turn until one answers.
pub struct YouLyPlus {
    pub mirrors: Vec<String>,
}

impl Default for YouLyPlus {
    fn default() -> Self {
        Self {
            mirrors: vec![
                "https://lyricsplus.binimum.org".into(),
                "https://lyricsplus.prjktla.my.id".into(),
                "https://lyricsplus-seven.vercel.app".into(),
            ],
        }
    }
}

impl YouLyPlus {
    /// `GET {mirror}/v2/lyrics/get?title=&artist=&duration=` — `duration` in
    /// seconds, sent only when known.
    pub fn lyrics_request(
        &self,
        mirror: &str,
        title: &str,
        artist: &str,
        duration_sec: u64,
    ) -> ProviderRequest {
        let mut query = url::form_urlencoded::Serializer::new(String::new());
        query.append_pair("title", title).append_pair("artist", artist);
        if duration_sec > 0 {
            query.append_pair("duration", &duration_sec.to_string());
        }
        ProviderRequest {
            method: "GET",
            url: format!("{}/v2/lyrics/get?{}", mirror, query.finish()),
            headers: vec![(
                "User-Agent".into(),
                "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36".into(),
            )],
            body: None,
        }
    }

    /// `{"type":"Word"|"Line","lyrics":[{"time": ms, "text": "…"}]}` to LRC.
    /// The syllable stamps (`syllabus`) are dropped: the pane is line-level,
    /// and the line's own `time` carries the sync.
    pub fn parse_lyrics(&self, json: &str) -> Option<String> {
        let root: serde_json::Value = serde_json::from_str(json).ok()?;
        let rows = root.get("lyrics")?.as_array()?;
        let mut out = String::new();
        for row in rows {
            let ms = row.get("time").and_then(|t| t.as_f64()).unwrap_or(0.0);
            let Some(text) = row.get("text").and_then(|t| t.as_str()) else {
                continue;
            };
            let text = text.trim();
            if text.is_empty() {
                continue;
            }
            out.push_str(&format!(
                "[{}]{}\n",
                lrc_stamp(ms.round() as i64),
                decode_entities(text)
            ));
        }
        (!out.is_empty()).then_some(out)
    }
}

// ── SimpMusic ──────────────────────────────────────────────────────────────

/// One SimpMusic search hit: the YouTube video id its lyrics hang off.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SimpMusicHit {
    pub video_id: String,
    pub title: String,
    pub artist: String,
}

/// SimpMusic's own community lyrics API (`api-lyrics.simpmusic.org`). Search
/// finds the song, then the per-video endpoint returns the lyric bodies.
pub struct SimpMusic {
    pub base: String,
}

impl Default for SimpMusic {
    fn default() -> Self {
        Self {
            base: "https://api-lyrics.simpmusic.org".into(),
        }
    }
}

impl SimpMusic {
    /// `GET /v1/search?q={title artist}&limit=5`.
    pub fn search_request(&self, query: &str) -> ProviderRequest {
        let q = url::form_urlencoded::Serializer::new(String::new())
            .append_pair("q", query)
            .append_pair("limit", "5")
            .finish();
        ProviderRequest {
            method: "GET",
            url: format!("{}/v1/search?{}", self.base, q),
            headers: vec![("Accept".into(), "application/json".into())],
            body: None,
        }
    }

    /// `{"type":"success","data":[{"videoId","songTitle","artistName"}]}`.
    pub fn parse_search(&self, json: &str) -> Vec<SimpMusicHit> {
        let Ok(root) = serde_json::from_str::<serde_json::Value>(json) else {
            return Vec::new();
        };
        let empty = serde_json::Value::Array(Vec::new());
        root.get("data")
            .unwrap_or(&empty)
            .as_array()
            .map(|rows| {
                rows.iter()
                    .filter_map(|row| {
                        Some(SimpMusicHit {
                            video_id: row.get("videoId")?.as_str()?.to_string(),
                            title: row
                                .get("songTitle")
                                .and_then(|t| t.as_str())
                                .unwrap_or_default()
                                .to_string(),
                            artist: row
                                .get("artistName")
                                .and_then(|a| a.as_str())
                                .unwrap_or_default()
                                .to_string(),
                        })
                    })
                    .collect()
            })
            .unwrap_or_default()
    }

    /// `GET /v1/{videoId}` — the row with the lyric bodies.
    pub fn lyrics_request(&self, video_id: &str) -> ProviderRequest {
        ProviderRequest {
            method: "GET",
            url: format!("{}/v1/{}", self.base, video_id),
            headers: vec![("Accept".into(), "application/json".into())],
            body: None,
        }
    }

    /// The lyric row: `syncedLyrics` (LRC) or `plainLyric`, whichever is there.
    pub fn parse_lyrics(&self, json: &str) -> Option<String> {
        let root: serde_json::Value = serde_json::from_str(json).ok()?;
        let empty = serde_json::Value::Array(Vec::new());
        let row = root.get("data").unwrap_or(&empty).as_array()?.first()?;
        if let Some(lrc) = row.get("syncedLyrics").and_then(|l| l.as_str()) {
            let lrc = lrc.trim();
            if !lrc.is_empty() {
                return Some(lrc.to_string());
            }
        }
        let plain = row
            .get("plainLyric")
            .or_else(|| row.get("plainLyrics"))
            .and_then(|p| p.as_str())
            .map(|p| p.trim())
            .filter(|p| !p.is_empty());
        plain.map(str::to_string)
    }
}

// ── Paxsenix (the Apple Music lyrics relay) ───────────────────────────────

/// Paxsenix's public relay: Apple Music lyrics behind a title/artist query.
/// No token — the relay resolves the catalog itself.
pub struct Paxsenix {
    pub base: String,
}

impl Default for Paxsenix {
    fn default() -> Self {
        Self {
            base: "https://lyrics.paxsenix.org".into(),
        }
    }
}

impl Paxsenix {
    /// `GET /apple-music/lyrics?title=&artist=`.
    pub fn lyrics_request(&self, title: &str, artist: &str) -> ProviderRequest {
        let query = url::form_urlencoded::Serializer::new(String::new())
            .append_pair("title", title)
            .append_pair("artist", artist)
            .finish();
        ProviderRequest {
            method: "GET",
            url: format!("{}/apple-music/lyrics?{}", self.base, query),
            headers: vec![
                (
                    "User-Agent".into(),
                    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36".into(),
                ),
                ("Accept".into(), "application/json".into()),
            ],
            body: None,
        }
    }

    /// The relay's payload: `lrc` ready-made, else `content` rows (millisecond
    /// line stamps with per-word text lists), else `plain`. The `elrc` field
    /// is LRC with inline `<mm:ss.cc>` word stamps — the inline stamps are
    /// stripped, same as KuGou's word timings.
    pub fn parse_lyrics(&self, json: &str) -> Option<String> {
        let root: serde_json::Value = serde_json::from_str(json).ok()?;
        if let Some(lrc) = root.get("lrc").and_then(|l| l.as_str()) {
            let lrc = lrc.trim();
            if !lrc.is_empty() {
                return Some(strip_inline_stamps(lrc));
            }
        }
        if let Some(rows) = root.get("content").and_then(|c| c.as_array()) {
            let mut out = String::new();
            for row in rows {
                let ms = row.get("timestamp").and_then(|t| t.as_f64()).unwrap_or(0.0);
                let Some(words) = row.get("text").and_then(|t| t.as_array()) else {
                    continue;
                };
                let line: String = words
                    .iter()
                    .filter_map(|w| match w {
                        serde_json::Value::String(s) => Some(s.clone()),
                        other => other
                            .get("text")
                            .and_then(|t| t.as_str())
                            .map(str::to_string),
                    })
                    .collect::<Vec<_>>()
                    .join(" ");
                let line = line.trim();
                if line.is_empty() {
                    continue;
                }
                out.push_str(&format!(
                    "[{}]{}\n",
                    lrc_stamp(ms.round() as i64),
                    decode_entities(line)
                ));
            }
            if !out.trim().is_empty() {
                return Some(out);
            }
        }
        root.get("plain")
            .and_then(|p| p.as_str())
            .map(|p| p.trim())
            .filter(|p| !p.is_empty())
            .map(str::to_string)
    }
}

#[cfg(test)]
mod kugou_tests {
    use super::*;

    const CANDIDATES: &str = r#"<?xml version="1.0" encoding="utf-8"?>
<candidates total="2">
  <kd duration="181000" name="Night Ferry">
    <hash>hash1</hash>
    <id>id1</id>
    <accesskey>key1</accesskey>
  </kd>
  <kd duration="240000" name="Other">
    <hash>hash2</hash>
    <id>id2</id>
    <accesskey>key2</accesskey>
  </kd>
</candidates>"#;

    #[test]
    fn candidates_carry_the_download_identifiers() {
        let got = KuGou::default().parse_candidates(CANDIDATES);
        assert_eq!(got.len(), 2);
        assert_eq!(got[0].id, "id1");
        assert_eq!(got[0].access_key, "key1");
        assert_eq!(got[0].duration_ms, 181_000);
    }

    #[test]
    fn search_and_download_requests_address_krc() {
        let kg = KuGou::default();
        let search = kg.search_request("night ferry", 181_000);
        assert!(search.url.starts_with("http://krc.kugou.com/search?"));
        assert!(search.url.contains("keyword=night+ferry"));
        assert!(search.url.contains("duration=181000"));
        let download = kg.download_request(
            &KuGouCandidate {
                id: "id1".into(),
                access_key: "key1".into(),
                duration_ms: 181_000,
            },
            "night ferry",
        );
        assert!(download.url.starts_with("http://krc.kugou.com/download?"));
        assert!(download.url.contains("id=id1"));
        assert!(download.url.contains("accesskey=key1"));
    }

    #[test]
    fn krc_bytes_xor_and_gzip_round_trip() {
        use std::io::Write;
        let krc =
            "[id:$00000000]\n[ti:Night Ferry]\n[13450,3210]light(13450,300,0) on(13750,300,0)\n";
        let mut gz = flate2::write::GzEncoder::new(Vec::new(), flate2::Compression::default());
        gz.write_all(krc.as_bytes()).unwrap();
        let compressed = gz.finish().unwrap();
        let encrypted: Vec<u8> = compressed
            .iter()
            .zip(KRC_XOR_KEY.iter().cycle())
            .map(|(b, k)| b ^ k)
            .collect();
        let decrypted = KuGou::default().decrypt_krc(&encrypted).unwrap();
        assert_eq!(decrypted, krc);
    }

    #[test]
    fn krc_converts_to_lrc_timestamps() {
        let kg = KuGou::default();
        let krc = "[id:$00000000]\n[ti:Night Ferry]\n[ar:Hana Oyama]\n[13450,3210]light(13450,300,0) on(13750,300,0)\n[bad,not,timestamps]plain\n";
        let lrc = kg.krc_to_lrc(krc);
        assert!(lrc.contains("[ti:Night Ferry]"));
        assert!(lrc.contains("[ar:Hana Oyama]"));
        assert!(lrc.contains("[00:13.45]light on"));
        assert!(!lrc.contains("[id:"));
        assert!(!lrc.contains("(13450,300,0)"));
    }

    #[test]
    fn word_timings_stay_inside_their_parens() {
        assert_eq!(
            strip_word_timings("light(13450,300,0) on(13750,300,0)"),
            "light on"
        );
        assert_eq!(
            strip_word_timings("plain line (1,2,0) end"),
            "plain line  end"
        );
    }
}

#[cfg(test)]
mod musixmatch_tests {
    use super::*;

    #[test]
    fn without_a_token_no_calls_are_built() {
        let mm = Musixmatch::default();
        assert!(matches!(
            mm.matcher_request("t", "a"),
            Err(ProviderError::NotConfigured("musixmatch"))
        ));
    }

    #[test]
    fn the_matcher_finds_the_track_id() {
        let json = r#"{"message":{"body":{"track":{"track_id": 4561}}}}"#;
        assert_eq!(Musixmatch::default().parse_track_id(json), Some(4561));
    }

    #[test]
    fn richsync_becomes_lrc() {
        let json = r#"{"message":{"body":{"richsync":{"richsync_lines":[
            {"lstart":"13.45","ls":"First light"},
            {"lstart":"21.02","ls":"Harbour wall"}
        ]}}}}"#;
        let lrc = Musixmatch::default().parse_richsync(json).unwrap();
        assert!(lrc.contains("[00:13.45]First light"));
        assert!(lrc.contains("[00:21.02]Harbour wall"));
    }

    #[test]
    fn plain_lyrics_lose_the_banner() {
        let json = r#"{"message":{"body":{"lyrics":{"lyrics_body":"Line one\nLine two\n******* This Lyrics is NOT for Commercial use *******"}}}}"#;
        let text = Musixmatch::default().parse_plain_lyrics(json).unwrap();
        assert_eq!(text, "Line one\nLine two");
    }
}

#[cfg(test)]
mod genius_tests {
    use super::*;

    #[test]
    fn without_a_token_no_search_is_built() {
        assert!(matches!(
            Genius::default().search_request("x"),
            Err(ProviderError::NotConfigured("genius"))
        ));
    }

    #[test]
    fn search_hits_come_out_of_the_api_shape() {
        let json = r#"{"response":{"hits":[
            {"result": {"id": 1, "title": "Night Ferry",
             "title_with_featured": "Night Ferry",
             "primary_artist": {"name": "Hana Oyama"},
             "url": "https://genius.com/Hana-oyama-night-ferry-lyrics"}}
        ]}}"#;
        let hits = Genius::default().parse_search(json);
        assert_eq!(hits.len(), 1);
        assert_eq!(hits[0].artist, "Hana Oyama");
        assert!(hits[0].url.contains("night-ferry"));
    }

    #[test]
    fn lyrics_come_out_of_the_page_markup() {
        let html = r#"<html><body><div data-lyrics-container="true" class="lyrics">
First light<br/><br/>Harbour wall<br/><a href="/x">annotation</a>
</div></body></html>"#;
        let lyrics = Genius::default().extract_lyrics(html).unwrap();
        assert!(lyrics.contains("First light"));
        assert!(lyrics.contains("Harbour wall"));
        // Annotated words keep their text (they are part of the lyric); only
        // the markup around them is dropped.
        assert!(lyrics.contains("annotation"));
        assert!(!lyrics.contains("data-lyrics"), "markup does not leak");
        assert!(!lyrics.contains("<a "), "tags do not leak");
    }
}

#[cfg(test)]
mod betterlyrics_tests {
    use super::*;

    const TTML: &str = "<tt xmlns=\"http://www.w3.org/ns/ttml\"\
 xmlns:ttm=\"http://www.w3.org/ns/ttml#metadata\">\
<tt:head><tt:metadata><ttm:title>Night Ferry</ttm:title></tt:metadata></tt:head>\
<tt:body dur=\"181.2s\"><tt:div>\
<p begin=\"00:13.45\" end=\"00:16.20\" ttm:agent=\"v1\">First <span ttm:role=\"x\">light</span> on the quay</p>\
<p begin=\"00:21.02\" end=\"00:24.00\">Harbour wall &amp; gulls</p>\
<p begin=\"01:02.00\" end=\"01:04.00\">Second verse</p>\
</tt:div></tt:body></tt>";

    #[test]
    fn the_request_carries_title_artist_and_seconds() {
        let request = BetterLyrics::default().lyrics_request("night ferry", "hana oyama", 181);
        assert!(request.url.starts_with("https://lyrics-api.boidu.dev/getLyrics?"));
        assert!(request.url.contains("s=night+ferry"));
        assert!(request.url.contains("a=hana+oyama"));
        assert!(request.url.contains("d=181"));
        assert_eq!(request.method, "GET");
        assert!(request.headers.iter().any(|(n, _)| n == "Accept"));
    }

    #[test]
    fn without_a_duration_the_d_parameter_stays_home() {
        let request = BetterLyrics::default().lyrics_request("t", "a", 0);
        assert!(!request.url.contains("d="));
    }

    #[test]
    fn ttml_lines_become_lrc_with_entities_and_tags_resolved() {
        let lrc = ttml_to_lrc(TTML);
        assert!(lrc.contains("[00:13.45]First light on the quay"));
        assert!(lrc.contains("[00:21.02]Harbour wall & gulls"));
        assert!(lrc.contains("[01:02.00]Second verse"));
        assert!(!lrc.contains("ttm:"));
        assert!(!lrc.contains("<span"));
        assert!(!lrc.contains("Night Ferry"), "the head's title is not a line");
    }

    #[test]
    fn offset_time_forms_parse_to_the_same_milliseconds() {
        assert_eq!(ttml_begin_to_ms("13450ms"), Some(13_450));
        assert_eq!(ttml_begin_to_ms("13.45s"), Some(13_450));
        assert_eq!(ttml_begin_to_ms("13.45"), Some(13_450));
        assert_eq!(ttml_begin_to_ms("00:13.45"), Some(13_450));
        assert_eq!(ttml_begin_to_ms("00:01:13.45"), Some(73_450));
        assert_eq!(ttml_begin_to_ms("1:00"), Some(60_000));
        assert_eq!(ttml_begin_to_ms("junk"), None);
    }

    #[test]
    fn the_json_body_unwraps_the_ttml_field() {
        let json = format!("{{\"ttml\":{}}}", serde_json::json!(TTML));
        let lrc = BetterLyrics::default().parse_lyrics(&json).unwrap();
        assert!(lrc.contains("[00:13.45]First light on the quay"));
        assert!(BetterLyrics::default().parse_lyrics("{\"ttml\": \"\"}").is_none());
    }
}

#[cfg(test)]
mod youlyplus_tests {
    use super::*;

    #[test]
    fn the_request_targets_the_mirror_with_optional_duration() {
        let youlyplus = YouLyPlus::default();
        assert_eq!(youlyplus.mirrors[0], "https://lyricsplus.binimum.org");
        let request = youlyplus.lyrics_request(&youlyplus.mirrors[0], "night ferry", "hana oyama", 181);
        assert!(request.url.starts_with("https://lyricsplus.binimum.org/v2/lyrics/get?"));
        assert!(request.url.contains("title=night+ferry"));
        assert!(request.url.contains("artist=hana+oyama"));
        assert!(request.url.contains("duration=181"));
        let bare = youlyplus.lyrics_request(&youlyplus.mirrors[0], "t", "a", 0);
        assert!(!bare.url.contains("duration="));
    }

    #[test]
    fn rows_become_lrc_lines_off_their_own_time() {
        let json = r#"{"type":"Word","lyrics":[
            {"time": 13450, "text": "First light",
             "syllabus": [{"time": 13450, "text": "First", "duration": 300},
                          {"time": 13750, "text": "light", "duration": 300}]},
            {"time": 21020, "text": "Harbour wall"},
            {"time": 33000, "text": "  "}
        ]}"#;
        let lrc = YouLyPlus::default().parse_lyrics(json).unwrap();
        assert!(lrc.contains("[00:13.45]First light"));
        assert!(lrc.contains("[00:21.02]Harbour wall"));
        assert_eq!(lrc.lines().count(), 2);
    }

    #[test]
    fn an_empty_or_malformed_body_answers_nothing() {
        assert!(YouLyPlus::default().parse_lyrics("{}").is_none());
        assert!(YouLyPlus::default().parse_lyrics("not json").is_none());
    }
}

#[cfg(test)]
mod simpmusic_tests {
    use super::*;

    const SEARCH: &str = r#"{"type":"success","success":true,"data":[
        {"id":"a1","videoId":"Y9Sm1","songTitle":"Night Ferry","artistName":"Hana Oyama"},
        {"id":"a2","videoId":"Y9Sm2","songTitle":"Night Ferry (Live)","artistName":"Hana Oyama"}
    ]}"#;

    #[test]
    fn the_search_hits_carry_the_video_ids() {
        let hits = SimpMusic::default().parse_search(SEARCH);
        assert_eq!(hits.len(), 2);
        assert_eq!(hits[0].video_id, "Y9Sm1");
        assert_eq!(hits[0].title, "Night Ferry");
        assert_eq!(hits[1].artist, "Hana Oyama");
    }

    #[test]
    fn the_search_request_addresses_the_v1_search() {
        let request = SimpMusic::default().search_request("night ferry");
        assert!(request.url.starts_with("https://api-lyrics.simpmusic.org/v1/search?"));
        assert!(request.url.contains("q=night+ferry"));
    }

    #[test]
    fn the_lyrics_request_targets_the_videos_row() {
        let request = SimpMusic::default().lyrics_request("Y9Sm1");
        assert_eq!(request.url, "https://api-lyrics.simpmusic.org/v1/Y9Sm1");
    }

    #[test]
    fn the_synced_body_wins_over_the_plain_one() {
        let json = r#"{"type":"success","data":[{"videoId":"Y9Sm1",
            "songTitle":"Night Ferry","artistName":"Hana Oyama",
            "syncedLyrics":"[00:13.45]First light\n",
            "plainLyric":"First light\nHarbour wall"}]}"#;
        assert_eq!(
            SimpMusic::default().parse_lyrics(json).unwrap(),
            "[00:13.45]First light\n"
        );
    }

    #[test]
    fn the_plain_body_answers_when_no_sync_exists() {
        let json = r#"{"type":"success","data":[{"videoId":"Y9Sm1",
            "songTitle":"Night Ferry","artistName":"Hana Oyama",
            "plainLyric":"First light\nHarbour wall"}]}"#;
        assert_eq!(
            SimpMusic::default().parse_lyrics(json).unwrap(),
            "First light\nHarbour wall"
        );
    }

    #[test]
    fn an_empty_row_answers_nothing() {
        assert!(SimpMusic::default().parse_lyrics("{\"data\":[]}").is_none());
        assert!(SimpMusic::default().parse_lyrics("{\"type\":\"error\"}").is_none());
    }
}

#[cfg(test)]
mod paxsenix_tests {
    use super::*;

    #[test]
    fn the_request_carries_title_and_artist() {
        let request = Paxsenix::default().lyrics_request("night ferry", "hana oyama");
        assert!(request.url.starts_with("https://lyrics.paxsenix.org/apple-music/lyrics?"));
        assert!(request.url.contains("title=night+ferry"));
        assert!(request.url.contains("artist=hana+oyama"));
        assert_eq!(request.method, "GET");
    }

    #[test]
    fn a_ready_lrc_wins_and_loses_its_word_stamps() {
        let json = r#"{"lrc":"[00:13.45]<00:13.45>First <00:14.00>light\n[00:21.02]Harbour wall"}"#;
        let lrc = Paxsenix::default().parse_lyrics(json).unwrap();
        assert_eq!(lrc, "[00:13.45]First light\n[00:21.02]Harbour wall");
    }

    #[test]
    fn content_rows_become_lrc_lines_from_their_word_lists() {
        let json = r#"{"content":[
            {"timestamp": 13450, "text": ["First", {"timestamp": 13500, "text": "light"}]},
            {"timestamp": 21020, "text": ["Harbour", "wall"]},
            {"timestamp": 99000, "text": []}
        ]}"#;
        let lrc = Paxsenix::default().parse_lyrics(json).unwrap();
        assert!(lrc.contains("[00:13.45]First light"));
        assert!(lrc.contains("[00:21.02]Harbour wall"));
        assert_eq!(lrc.lines().count(), 2);
    }

    #[test]
    fn the_plain_field_is_the_last_resort() {
        let json = r#"{"plain":"First light\nHarbour wall"}"#;
        assert_eq!(
            Paxsenix::default().parse_lyrics(json).unwrap(),
            "First light\nHarbour wall"
        );
        assert!(Paxsenix::default().parse_lyrics("{}").is_none());
    }
}
