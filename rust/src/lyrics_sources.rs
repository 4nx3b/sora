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
