//! Provider abstraction.
//!
//! sora-private reaches several catalogues through one interface (InnerTube /
//! YouTube Music, JioSaavn, Navidrome, plus local files). That shape is kept
//! here, rewritten in Rust: the app asks a `ProviderRegistry`, not a service.
//!
//! Network IO is injected (`Fetcher`) rather than hardcoded, so request
//! building and response parsing — the parts that actually cost CPU and are
//! easy to get wrong — are tested without touching the network.

use crate::models::Track;
use crate::stream::AudioFormat;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub enum ProviderKind {
    /// YouTube Music's internal API, as sora-private's `providers/innertube` uses it.
    InnerTube,
    JioSaavn,
    /// Self-hosted Subsonic-compatible server.
    Navidrome,
    /// Files on the device.
    Local,
}

impl ProviderKind {
    pub fn id(&self) -> &'static str {
        match self {
            ProviderKind::InnerTube => "innertube",
            ProviderKind::JioSaavn => "jiosaavn",
            ProviderKind::Navidrome => "navidrome",
            ProviderKind::Local => "local",
        }
    }

    /// The id back to the kind; unknown ids (the Dart side orders its own,
    /// wider list) are None, and the caller ignores them.
    pub fn from_id(id: &str) -> Option<ProviderKind> {
        Some(match id {
            "innertube" => ProviderKind::InnerTube,
            "jiosaavn" => ProviderKind::JioSaavn,
            "navidrome" => ProviderKind::Navidrome,
            "local" => ProviderKind::Local,
            _ => return None,
        })
    }

    pub fn label(&self) -> &'static str {
        match self {
            ProviderKind::InnerTube => "YouTube Music",
            ProviderKind::JioSaavn => "JioSaavn",
            ProviderKind::Navidrome => "Navidrome",
            ProviderKind::Local => "On this device",
        }
    }
}

/// An outgoing request, built but not sent. The platform HTTP client sends it.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ProviderRequest {
    pub method: &'static str,
    pub url: String,
    pub headers: Vec<(String, String)>,
    pub body: Option<String>,
}

#[derive(Debug, thiserror::Error)]
pub enum ProviderError {
    #[error("offline")]
    Offline,
    #[error("provider {0} is not configured")]
    NotConfigured(&'static str),
    #[error("malformed response: {0}")]
    Malformed(String),
}

/// InnerTube client identity. Values mirror the WEB_REMIX client sora-private
/// sends, because YouTube Music refuses a request signed for the wrong origin.
pub struct InnerTube {
    pub client_name: &'static str,
    pub client_version: &'static str,
    pub api_origin: &'static str,
    pub visitor_data: Option<String>,
    pub locale_gl: String,
    pub locale_hl: String,
    pub offline: bool,
}

impl Default for InnerTube {
    fn default() -> Self {
        Self {
            client_name: "WEB_REMIX",
            client_version: "1.20260708.01.00",
            api_origin: "https://music.youtube.com",
            visitor_data: None,
            locale_gl: "US".into(),
            locale_hl: "en".into(),
            offline: false,
        }
    }
}

impl InnerTube {
    fn context(&self) -> serde_json::Value {
        serde_json::json!({ "context": {
            "client": {
                "clientName": self.client_name,
                "clientVersion": self.client_version,
                "gl": self.locale_gl,
                "hl": self.locale_hl,
                "visitorData": self.visitor_data,
            }
        } })
    }

    fn request(
        &self,
        endpoint: &str,
        body: serde_json::Value,
    ) -> Result<ProviderRequest, ProviderError> {
        if self.offline {
            return Err(ProviderError::Offline);
        }
        let mut headers = vec![
            ("Content-Type".into(), "application/json".into()),
            ("Origin".into(), self.api_origin.to_string()),
            ("Referer".into(), format!("{}/", self.api_origin)),
            ("X-YouTube-Client-Name".into(), "67".into()),
            (
                "X-YouTube-Client-Version".into(),
                self.client_version.into(),
            ),
        ];
        if let Some(v) = &self.visitor_data {
            headers.push(("X-Goog-Visitor-Id".into(), v.clone()));
        }
        Ok(ProviderRequest {
            method: "POST",
            url: format!("{}/youtubei/v1/{endpoint}", self.api_origin),
            headers,
            body: Some(body.to_string()),
        })
    }

    /// `search` with the songs-only filter sora-private uses.
    pub fn search(&self, query: &str) -> Result<ProviderRequest, ProviderError> {
        let mut body = self.context();
        body["query"] = serde_json::json!(query);
        body["params"] = serde_json::json!("EgWKAQIIAWoKEAoQCRAFEAMQBA==");
        self.request("search", body)
    }

    /// Search suggestions, the dropdown music.youtube.com offers while typing
    /// (`music/get_search_suggestions`, FEATURES.md "Search suggestions").
    pub fn suggestions(&self, query: &str) -> Result<ProviderRequest, ProviderError> {
        let mut body = self.context();
        body["input"] = serde_json::json!(query);
        self.request("music/get_search_suggestions", body)
    }

    /// Every suggestion text in a `music/get_search_suggestions` response.
    /// The renderer name has changed more than once (searchSuggestionRenderer,
    /// musicSearchSuggestionRenderer), so this walks for any of them and reads
    /// the `searchEndpoint.query` the suggestion carries.
    pub fn parse_suggestions(&self, json: &str) -> Vec<String> {
        let Ok(root) = serde_json::from_str::<serde_json::Value>(json) else {
            return Vec::new();
        };
        let mut out = Vec::new();
        collect_suggestions(&root, &mut out);
        out
    }

    pub fn player(&self, video_id: &str) -> Result<ProviderRequest, ProviderError> {
        let mut body = self.context();
        body["videoId"] = serde_json::json!(video_id);
        body["contentCheckOk"] = serde_json::json!(true);
        body["racyCheckOk"] = serde_json::json!(true);
        self.request("player", body)
    }

    pub fn browse(&self, browse_id: &str) -> Result<ProviderRequest, ProviderError> {
        let mut body = self.context();
        body["browseId"] = serde_json::json!(browse_id);
        self.request("browse", body)
    }

    /// Pull tracks out of a `search` response. InnerTube nests renderers deeply
    /// and inconsistently, so this walks for `musicResponsiveListItemRenderer`
    /// rather than asserting one exact path.
    pub fn parse_search(&self, json: &str) -> Result<Vec<Track>, ProviderError> {
        let root: serde_json::Value =
            serde_json::from_str(json).map_err(|e| ProviderError::Malformed(e.to_string()))?;
        let mut out = Vec::new();
        collect_renderers(&root, &mut out);
        Ok(out)
    }

    /// Pull the audio formats out of a `player` response. A response that is not
    /// playable (region lock, age gate, removed) is an error, not an empty list,
    /// so the UI can say why instead of spinning.
    pub fn parse_player(&self, json: &str) -> Result<Vec<AudioFormat>, ProviderError> {
        let root: serde_json::Value =
            serde_json::from_str(json).map_err(|e| ProviderError::Malformed(e.to_string()))?;
        let status = root
            .get("playabilityStatus")
            .and_then(|s| s.get("status"))
            .and_then(|s| s.as_str())
            .unwrap_or("OK");
        if status != "OK" {
            return Err(ProviderError::Malformed(format!("not playable: {status}")));
        }
        Ok(root
            .get("streamingData")
            .and_then(|s| s.get("adaptiveFormats"))
            .and_then(|f| f.as_array())
            .map(|a| a.iter().filter_map(format_from_json).collect())
            .unwrap_or_default())
    }
}

fn format_from_json(f: &serde_json::Value) -> Option<AudioFormat> {
    Some(AudioFormat {
        itag: f.get("itag")?.as_u64()? as u32,
        mime: f.get("mimeType")?.as_str()?.to_string(),
        bitrate_bps: f
            .get("averageBitrate")
            .or_else(|| f.get("bitrate"))
            .and_then(|b| b.as_u64())
            .unwrap_or(0) as u32,
        // InnerTube sends contentLength as a string.
        content_length: f.get("contentLength").and_then(|c| {
            c.as_str()
                .and_then(|s| s.parse().ok())
                .or_else(|| c.as_u64())
        }),
        url: f.get("url").and_then(|u| u.as_str()).map(str::to_string),
    })
}

fn collect_renderers(v: &serde_json::Value, out: &mut Vec<Track>) {
    match v {
        serde_json::Value::Object(map) => {
            if let Some(r) = map.get("musicResponsiveListItemRenderer")
                && let Some(t) = track_from_renderer(r)
            {
                out.push(t);
            }
            for (_, child) in map {
                collect_renderers(child, out);
            }
        }
        serde_json::Value::Array(items) => {
            for child in items {
                collect_renderers(child, out);
            }
        }
        _ => {}
    }
}

/// Pull the suggestion text out of whichever suggestion renderer this year's
/// response carries, then keep walking for its siblings.
fn collect_suggestions(v: &serde_json::Value, out: &mut Vec<String>) {
    match v {
        serde_json::Value::Object(map) => {
            for key in ["searchSuggestionRenderer", "musicSearchSuggestionRenderer"] {
                if let Some(r) = map.get(key) {
                    let query = r
                        .get("navigationEndpoint")
                        .and_then(|n| n.get("searchEndpoint"))
                        .and_then(|s| s.get("query"))
                        .and_then(|q| q.as_str())
                        .map(str::to_string)
                        // Older shapes carry the text directly.
                        .or_else(|| r.get("text").and_then(|t| t.as_str()).map(str::to_string));
                    if let Some(q) = query
                        && !q.trim().is_empty()
                        && !out.contains(&q)
                    {
                        out.push(q);
                    }
                }
            }
            for (_, child) in map {
                collect_suggestions(child, out);
            }
        }
        serde_json::Value::Array(items) => {
            for child in items {
                collect_suggestions(child, out);
            }
        }
        _ => {}
    }
}

/// First `runs[0].text` under a `flexColumn`'s text, by column index.
fn flex_text(renderer: &serde_json::Value, column: usize) -> Option<String> {
    let runs = renderer
        .get("flexColumns")?
        .get(column)?
        .get("musicResponsiveListItemFlexColumnRenderer")?
        .get("text")?
        .get("runs")?
        .as_array()?;
    let joined: String = runs
        .iter()
        .filter_map(|r| r.get("text")?.as_str())
        .collect::<Vec<_>>()
        .join("");
    if joined.trim().is_empty() {
        None
    } else {
        Some(joined)
    }
}

fn track_from_renderer(r: &serde_json::Value) -> Option<Track> {
    let title = flex_text(r, 0)?;
    // Column two is "Artist • Album • 3:45" with bullet runs between.
    let subtitle = flex_text(r, 1).unwrap_or_default();
    let parts: Vec<&str> = subtitle
        .split('\u{2022}')
        .map(|s| s.trim())
        .filter(|s| !s.is_empty())
        .collect();

    let video_id = r
        .get("playlistItemData")
        .and_then(|d| d.get("videoId"))
        .and_then(|v| v.as_str())
        .map(|s| s.to_string());

    let artist = parts
        .iter()
        .find(|p| {
            !looks_like_duration(p)
                && !p.eq_ignore_ascii_case("song")
                && !p.eq_ignore_ascii_case("video")
        })
        .map(|s| s.to_string())
        .unwrap_or_default();

    let duration_ms = parts
        .iter()
        .rev()
        .find(|p| looks_like_duration(p))
        .and_then(|p| parse_clock(p))
        .unwrap_or(0);

    let artwork_url = r
        .get("thumbnail")
        .and_then(|t| t.get("musicThumbnailRenderer"))
        .and_then(|t| t.get("thumbnail"))
        .and_then(|t| t.get("thumbnails"))
        .and_then(|t| t.as_array())
        .and_then(|a| a.last())
        .and_then(|t| t.get("url"))
        .and_then(|u| u.as_str())
        .map(|s| s.to_string());

    let id = video_id.clone().unwrap_or_else(|| title.clone());
    Some(Track {
        id: format!("innertube:{id}"),
        title,
        artist,
        album: parts
            .get(1)
            .filter(|p| !looks_like_duration(p))
            .map(|s| s.to_string()),
        duration_ms,
        artwork_url,
        provider: "innertube".into(),
        explicit: false,
        local_path: None,
    })
}

fn looks_like_duration(s: &str) -> bool {
    s.contains(':') && s.chars().all(|c| c.is_ascii_digit() || c == ':')
}

/// `m:ss` or `h:mm:ss` to milliseconds.
fn parse_clock(s: &str) -> Option<u64> {
    let parts: Vec<u64> = s
        .split(':')
        .map(|p| p.parse().ok())
        .collect::<Option<_>>()?;
    match parts.len() {
        2 => Some((parts[0] * 60 + parts[1]) * 1000),
        3 => Some((parts[0] * 3600 + parts[1] * 60 + parts[2]) * 1000),
        _ => None,
    }
}

/// Which providers are on, and in what order results merge.
#[derive(Debug, Clone)]
pub struct ProviderRegistry {
    pub enabled: Vec<ProviderKind>,
}

impl Default for ProviderRegistry {
    fn default() -> Self {
        Self {
            enabled: vec![ProviderKind::Local, ProviderKind::InnerTube],
        }
    }
}

impl ProviderRegistry {
    pub fn is_enabled(&self, kind: ProviderKind) -> bool {
        self.enabled.contains(&kind)
    }

    pub fn toggle(&mut self, kind: ProviderKind, on: bool) {
        self.enabled.retain(|k| *k != kind);
        if on {
            self.enabled.push(kind);
        }
    }

    /// The user's source order (FEATURES.md, "Provider order / switch"). Reorders
    /// the enabled providers; the given order may also name disabled ones and
    /// unknown ones — both are ignored — so the UI can hand the full list over
    /// without filtering it itself.
    pub fn set_order(&mut self, ordered: &[ProviderKind]) {
        self.enabled = ordered
            .iter()
            .filter(|k| self.enabled.contains(k))
            .copied()
            .collect();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn search_requests_carry_the_music_origin_and_client() {
        let it = InnerTube::default();
        let req = it.search("night ferry").unwrap();
        assert_eq!(req.method, "POST");
        assert_eq!(req.url, "https://music.youtube.com/youtubei/v1/search");
        assert!(
            req.headers
                .iter()
                .any(|(k, v)| k == "Origin" && v == "https://music.youtube.com")
        );
        let body: serde_json::Value = serde_json::from_str(req.body.as_ref().unwrap()).unwrap();
        assert_eq!(body["query"], "night ferry");
        assert_eq!(body["context"]["client"]["clientName"], "WEB_REMIX");
    }

    #[test]
    fn visitor_data_is_sent_as_a_header_when_known() {
        let mut it = InnerTube::default();
        assert!(
            !it.search("x")
                .unwrap()
                .headers
                .iter()
                .any(|(k, _)| k == "X-Goog-Visitor-Id")
        );
        it.visitor_data = Some("CgtE".into());
        assert!(
            it.search("x")
                .unwrap()
                .headers
                .iter()
                .any(|(k, v)| k == "X-Goog-Visitor-Id" && v == "CgtE")
        );
    }

    #[test]
    fn offline_mode_builds_no_request_at_all() {
        let it = InnerTube {
            offline: true,
            ..Default::default()
        };
        assert!(matches!(it.search("x"), Err(ProviderError::Offline)));
        assert!(matches!(it.player("abc"), Err(ProviderError::Offline)));
    }

    #[test]
    fn parses_a_search_response_into_tracks() {
        let json = serde_json::json!({
            "contents": { "tabbedSearchResultsRenderer": { "tabs": [ { "tabRenderer": { "content": {
                "sectionListRenderer": { "contents": [ { "musicShelfRenderer": { "contents": [
                    { "musicResponsiveListItemRenderer": {
                        "playlistItemData": { "videoId": "abc123" },
                        "flexColumns": [
                            { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [ { "text": "Night Ferry" } ] } } },
                            { "musicResponsiveListItemFlexColumnRenderer": { "text": { "runs": [
                                { "text": "Song" }, { "text": " \u{2022} " },
                                { "text": "Hana Oyama" }, { "text": " \u{2022} " },
                                { "text": "3:01" }
                            ] } } }
                        ],
                        "thumbnail": { "musicThumbnailRenderer": { "thumbnail": { "thumbnails": [
                            { "url": "https://img/small.jpg" }, { "url": "https://img/large.jpg" }
                        ] } } }
                    } }
                ] } } ] }
            } } } ] } }
        })
        .to_string();

        let tracks = InnerTube::default().parse_search(&json).unwrap();
        assert_eq!(tracks.len(), 1);
        let t = &tracks[0];
        assert_eq!(t.title, "Night Ferry");
        assert_eq!(t.artist, "Hana Oyama");
        assert_eq!(t.duration_ms, 181_000);
        assert_eq!(t.id, "innertube:abc123");
        assert_eq!(
            t.artwork_url.as_deref(),
            Some("https://img/large.jpg"),
            "largest thumbnail"
        );
    }

    #[test]
    fn a_response_with_no_results_is_an_empty_list_not_an_error() {
        let tracks = InnerTube::default()
            .parse_search("{\"contents\":{}}")
            .unwrap();
        assert!(tracks.is_empty());
    }

    #[test]
    fn malformed_json_is_reported_not_panicked_on() {
        assert!(matches!(
            InnerTube::default().parse_search("{not json"),
            Err(ProviderError::Malformed(_))
        ));
    }

    #[test]
    fn providers_can_be_turned_on_and_off() {
        let mut r = ProviderRegistry::default();
        assert!(r.is_enabled(ProviderKind::InnerTube));
        r.toggle(ProviderKind::InnerTube, false);
        assert!(!r.is_enabled(ProviderKind::InnerTube));
        r.toggle(ProviderKind::Navidrome, true);
        assert!(r.is_enabled(ProviderKind::Navidrome));
    }
}

#[cfg(test)]
mod player_tests {
    use super::*;
    use crate::stream::{Quality, select_format};

    const PLAYER: &str = r#"{
      "playabilityStatus": {"status": "OK"},
      "streamingData": {"adaptiveFormats": [
        {"itag": 137, "mimeType": "video/mp4; codecs=\"avc1\"", "bitrate": 4000000, "url": "https://v/137"},
        {"itag": 140, "mimeType": "audio/mp4; codecs=\"mp4a.40.2\"", "bitrate": 130000, "averageBitrate": 129000, "contentLength": "3456789", "url": "https://v/140"},
        {"itag": 251, "mimeType": "audio/webm; codecs=\"opus\"", "bitrate": 150000, "averageBitrate": 140000, "contentLength": "3100000", "url": "https://v/251"},
        {"itag": 249, "mimeType": "audio/webm; codecs=\"opus\"", "bitrate": 56000, "url": "https://v/249"}
      ]}
    }"#;

    #[test]
    fn player_formats_are_parsed_with_lengths() {
        let f = InnerTube::default().parse_player(PLAYER).unwrap();
        assert_eq!(f.len(), 4);
        let opus = f.iter().find(|x| x.itag == 251).unwrap();
        assert_eq!(
            opus.bitrate_bps, 140_000,
            "averageBitrate wins over peak bitrate"
        );
        assert_eq!(opus.content_length, Some(3_100_000));
    }

    #[test]
    fn parsed_formats_feed_format_selection() {
        let f = InnerTube::default().parse_player(PLAYER).unwrap();
        assert_eq!(select_format(&f, Quality::Normal).unwrap().itag, 251);
        assert_eq!(select_format(&f, Quality::Low).unwrap().itag, 249);
    }

    #[test]
    fn unplayable_responses_are_errors() {
        let body = r#"{"playabilityStatus": {"status": "LOGIN_REQUIRED"}}"#;
        assert!(InnerTube::default().parse_player(body).is_err());
    }

    #[test]
    fn malformed_player_json_is_an_error() {
        assert!(InnerTube::default().parse_player("not json").is_err());
    }
}

// ── JioSaavn ──────────────────────────────────────────────────────────────
//
// The public web API the JioSaavn site itself speaks: api.php with a __call,
// no account and no key (FEATURES.md, "JioSaavn"). Playback answers through
// song.getDetails' encrypted_media_url: base64 DES-ECB ciphertext under the
// key every JioSaavn client ships, which every third-party client decrypts the
// same way.

/// The key JioSaavn's web client encrypts media URLs with.
const JIOSAAVN_KEY: &[u8; 8] = b"38346591";

pub struct JioSaavn {
    pub base: String,
    pub offline: bool,
}

impl Default for JioSaavn {
    fn default() -> Self {
        Self {
            base: "https://www.jiosaavn.com".into(),
            offline: false,
        }
    }
}

/// JioSaavn HTML-escapes its titles; the renderer the web player uses.
fn html_unescape(s: &str) -> String {
    s.replace("&amp;", "&")
        .replace("&quot;", "\"")
        .replace("&#039;", "'")
        .replace("&#x27;", "'")
        .replace("&#39;", "'")
        .replace("&lt;", "<")
        .replace("&gt;", ">")
        .replace("&nbsp;", " ")
}

impl JioSaavn {
    fn api(&self, call: &str, params: &[(&str, &str)]) -> Result<ProviderRequest, ProviderError> {
        if self.offline {
            return Err(ProviderError::Offline);
        }
        let mut serializer = url::form_urlencoded::Serializer::new(String::new());
        serializer.append_pair("__call", call);
        serializer.append_pair("_format", "json");
        serializer.append_pair("_marker", "0");
        serializer.append_pair("api_version", "4");
        serializer.append_pair("ctx", "web6dot0");
        for (k, v) in params {
            serializer.append_pair(k, v);
        }
        Ok(ProviderRequest {
            method: "GET",
            url: format!("{}/api.php?{}", self.base, serializer.finish()),
            headers: vec![
                ("Accept".into(), "application/json".into()),
                (
                    "User-Agent".into(),
                    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36".into(),
                ),
            ],
            body: None,
        })
    }

    /// `search.getResults`, the call the site's own search box makes.
    pub fn search(&self, query: &str) -> Result<ProviderRequest, ProviderError> {
        self.api("search.getResults", &[("q", query), ("n", "20")])
    }

    /// `song.getDetails` for one result's playable URL.
    pub fn song_details(&self, song_id: &str) -> Result<ProviderRequest, ProviderError> {
        self.api("song.getDetails", &[("p", song_id)])
    }

    pub fn parse_search(&self, json: &str) -> Result<Vec<Track>, ProviderError> {
        let root: serde_json::Value =
            serde_json::from_str(json).map_err(|e| ProviderError::Malformed(e.to_string()))?;
        let empty = serde_json::Value::Array(Vec::new());
        let results = root
            .get("results")
            .unwrap_or(&empty)
            .as_array()
            .ok_or_else(|| ProviderError::Malformed("results is not a list".into()))?;
        let mut out = Vec::new();
        for r in results {
            if let Some(t) = jiosaavn_track(r) {
                out.push(t);
            }
        }
        Ok(out)
    }

    /// The playable URL out of a `song.getDetails` response, with the quality
    /// suffix JioSaavn names its files by substituted for the 96 kbps default.
    pub fn parse_media_url(&self, json: &str, quality: crate::stream::Quality) -> Option<String> {
        let root: serde_json::Value = serde_json::from_str(json).ok()?;
        let encrypted = find_encrypted_media_url(&root)?;
        let plain = decrypt_jiosaavn_url(&encrypted)?;
        Some(match quality {
            crate::stream::Quality::High => swap_quality_suffix(&plain, "_320"),
            crate::stream::Quality::Normal => swap_quality_suffix(&plain, "_160"),
            crate::stream::Quality::Low => plain,
        })
    }
}

/// `encrypted_media_url` sits at the top level of old responses and inside
/// `songs[0]` of the newer wrapper; walk for it either way.
fn find_encrypted_media_url(v: &serde_json::Value) -> Option<String> {
    match v {
        serde_json::Value::Object(map) => {
            if let Some(e) = map.get("encrypted_media_url").and_then(|e| e.as_str()) {
                return Some(e.to_string());
            }
            for child in map.values() {
                if let Some(found) = find_encrypted_media_url(child) {
                    return Some(found);
                }
            }
            None
        }
        serde_json::Value::Array(items) => items.iter().find_map(find_encrypted_media_url),
        _ => None,
    }
}

/// DES-ECB decrypt of the media URL: base64 ciphertext, the fixed key, then
/// the null/space padding the plaintext carries stripped off.
fn decrypt_jiosaavn_url(encrypted: &str) -> Option<String> {
    use base64::Engine;
    use des::cipher::{Block, BlockCipherDecrypt, KeyInit};
    let ct = base64::engine::general_purpose::STANDARD
        .decode(encrypted.trim())
        .ok()?;
    if ct.is_empty() || !ct.len().is_multiple_of(8) {
        return None;
    }
    let cipher = des::Des::new_from_slice(JIOSAAVN_KEY).ok()?;
    let mut plain = ct;
    let (blocks, _) = plain.as_chunks_mut::<8>();
    for chunk in blocks {
        let Ok(block) = <&mut Block<des::Des>>::try_from(&mut chunk[..]) else {
            return None;
        };
        cipher.decrypt_block(block);
    }
    let url = String::from_utf8_lossy(&plain)
        .trim_matches(|c: char| c == '\0' || c.is_whitespace())
        .to_string();
    (!url.is_empty()).then_some(url)
}

/// Swap the `_96` (or `_48`) quality marker in the filename for [to]; URLs that
/// carry no marker (video podcasts, some regions) come back unchanged.
fn swap_quality_suffix(url: &str, to: &str) -> String {
    let (dir, file) = match url.rsplit_once('/') {
        Some(split) => split,
        None => return url.to_string(),
    };
    for from in ["_96", "_48", "_32"] {
        if file.contains(from) {
            return format!("{}/{}", dir, file.replace(from, to));
        }
    }
    url.to_string()
}

fn jiosaavn_track(r: &serde_json::Value) -> Option<Track> {
    let id = r.get("id").and_then(|i| i.as_str())?.to_string();
    let title = html_unescape(r.get("title")?.as_str()?);
    let more = r.get("more_info").cloned().unwrap_or_default();
    let artist = more
        .get("primary_artists")
        .and_then(|a| a.as_array())
        .and_then(|a| a.first())
        .and_then(|a| a.get("title"))
        .and_then(|t| t.as_str())
        .map(html_unescape)
        .or_else(|| {
            more.get("singers")
                .and_then(|s| s.as_str())
                .map(html_unescape)
        })
        .unwrap_or_default();
    let album = more
        .get("album")
        .and_then(|a| a.as_str())
        .filter(|a| !a.eq_ignore_ascii_case("title") && !a.trim().is_empty())
        .map(html_unescape);
    let duration_ms = more
        .get("duration")
        .and_then(|d| d.as_str())
        .and_then(|d| d.parse::<u64>().ok())
        .unwrap_or(0)
        * 1000;
    let artwork_url = r
        .get("image")
        .and_then(|i| i.as_str())
        .map(|i| i.replace("150x150", "500x500").replace("50x50", "500x500"));
    Some(Track {
        id: format!("jiosaavn:{id}"),
        title,
        artist,
        album,
        duration_ms,
        artwork_url,
        provider: "jiosaavn".into(),
        explicit: false,
        local_path: None,
    })
}

// ── SoundCloud ────────────────────────────────────────────────────────────
//
// The public api-v2 the web player speaks (FEATURES.md, "SoundCloud"). The
// client_id the site loads is a rotating public token — scrape one from any
// page's JavaScript and put it in Sources > SoundCloud; nothing else is needed
// for public tracks.

pub struct SoundCloud {
    pub base: String,
    pub client_id: String,
    pub offline: bool,
}

impl Default for SoundCloud {
    fn default() -> Self {
        Self {
            base: "https://api-v2.soundcloud.com".into(),
            client_id: String::new(),
            offline: false,
        }
    }
}

impl SoundCloud {
    fn configured(&self) -> Result<(), ProviderError> {
        if self.offline {
            return Err(ProviderError::Offline);
        }
        if self.client_id.trim().is_empty() {
            // Not an account: a public web token, entered in Sources.
            return Err(ProviderError::NotConfigured("soundcloud"));
        }
        Ok(())
    }

    /// Track search, as the site's own search runs.
    pub fn search(&self, query: &str) -> Result<ProviderRequest, ProviderError> {
        self.configured()?;
        let serializer = url::form_urlencoded::Serializer::new(String::new())
            .append_pair("q", query)
            .append_pair("client_id", &self.client_id)
            .append_pair("limit", "20")
            .finish();
        Ok(ProviderRequest {
            method: "GET",
            url: format!("{}/search/tracks?{}", self.base, serializer),
            headers: vec![
                ("Accept".into(), "application/json".into()),
                (
                    "User-Agent".into(),
                    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36".into(),
                ),
            ],
            body: None,
        })
    }

    /// The progressive MP3/HLS URL set for one track.
    pub fn track_streams(&self, track_id: &str) -> Result<ProviderRequest, ProviderError> {
        self.configured()?;
        Ok(ProviderRequest {
            method: "GET",
            url: format!(
                "{}/tracks/{}/streams?client_id={}",
                self.base, track_id, self.client_id
            ),
            headers: vec![("Accept".into(), "application/json".into())],
            body: None,
        })
    }

    pub fn parse_search(&self, json: &str) -> Result<Vec<Track>, ProviderError> {
        let root: serde_json::Value =
            serde_json::from_str(json).map_err(|e| ProviderError::Malformed(e.to_string()))?;
        let empty = serde_json::Value::Array(Vec::new());
        let collection = root
            .get("collection")
            .unwrap_or(&empty)
            .as_array()
            .cloned()
            .unwrap_or_default();
        let mut out = Vec::new();
        for t in collection {
            let id = t.get("id").and_then(|i| i.as_u64());
            let title = t.get("title").and_then(|t| t.as_str());
            if let (Some(id), Some(title)) = (id, title) {
                let artist = t
                    .pointer("/user/username")
                    .and_then(|u| u.as_str())
                    .unwrap_or_default()
                    .to_string();
                out.push(Track {
                    id: format!("soundcloud:{id}"),
                    title: title.to_string(),
                    artist,
                    album: None,
                    duration_ms: t.get("duration").and_then(|d| d.as_u64()).unwrap_or(0),
                    artwork_url: t
                        .get("artwork_url")
                        .and_then(|a| a.as_str())
                        .map(|a| a.replace("-large", "-t500x500")),
                    provider: "soundcloud".into(),
                    explicit: false,
                    local_path: None,
                });
            }
        }
        Ok(out)
    }

    /// The progressive stream URL out of a `streams` response; the HLS manifest
    /// stays untouched — just_audio plays it, but the plain file is preferred.
    pub fn parse_streams(&self, json: &str) -> Option<String> {
        let root: serde_json::Value = serde_json::from_str(json).ok()?;
        root.pointer("/progressive/url")
            .and_then(|u| u.as_str())
            .or_else(|| root.get("http_mp3_128_url").and_then(|u| u.as_str()))
            .filter(|u| !u.is_empty())
            .map(str::to_string)
    }
}

#[cfg(test)]
mod suggestion_tests {
    use super::*;

    #[test]
    fn suggestion_requests_address_the_music_endpoint() {
        let r = InnerTube::default().suggestions("night f").unwrap();
        assert_eq!(r.method, "POST");
        assert!(r.url.ends_with("/youtubei/v1/music/get_search_suggestions"));
        let body: serde_json::Value = serde_json::from_str(r.body.as_deref().unwrap()).unwrap();
        assert_eq!(body["input"], "night f");
    }

    #[test]
    fn suggestions_come_out_of_whichever_renderer_carries_them() {
        let json = serde_json::json!({
            "contents": [ { "musicSearchSuggestionRenderer": {
                "navigationEndpoint": { "searchEndpoint": { "query": "night ferry" } }
            } }, { "searchSuggestionRenderer": {
                "navigationEndpoint": { "searchEndpoint": { "query": "night flight" } }
            } } ]
        })
        .to_string();
        assert_eq!(
            InnerTube::default().parse_suggestions(&json),
            vec!["night ferry".to_string(), "night flight".to_string()]
        );
    }

    #[test]
    fn offline_builds_no_suggestions_request() {
        let it = InnerTube {
            offline: true,
            ..Default::default()
        };
        assert!(it.suggestions("x").is_err());
    }
}

#[cfg(test)]
mod jiosaavn_tests {
    use super::*;

    const SEARCH: &str = r#"{
        "results": [
            {
                "id": "abCd1",
                "title": "Night Ferry &amp; More",
                "image": "https://c.saavncdn.com/1/150x150.jpg",
                "more_info": {
                    "album": "Harbour Songs",
                    "duration": "181",
                    "singers": "Hana Oyama, Mera Low",
                    "primary_artists": [{ "title": "Hana Oyama" }]
                }
            }
        ]
    }"#;

    #[test]
    fn search_results_become_tracks_with_the_provider_prefix() {
        let tracks = JioSaavn::default().parse_search(SEARCH).unwrap();
        assert_eq!(tracks.len(), 1);
        let t = &tracks[0];
        assert_eq!(t.id, "jiosaavn:abCd1");
        assert_eq!(t.title, "Night Ferry & More");
        assert_eq!(t.artist, "Hana Oyama");
        assert_eq!(t.album.as_deref(), Some("Harbour Songs"));
        assert_eq!(t.duration_ms, 181_000);
        assert_eq!(
            t.artwork_url.as_deref(),
            Some("https://c.saavncdn.com/1/500x500.jpg")
        );
    }

    #[test]
    fn search_requests_carry_the_public_call() {
        let r = JioSaavn::default().search("night ferry").unwrap();
        assert_eq!(r.method, "GET");
        assert!(r.url.starts_with("https://www.jiosaavn.com/api.php?"));
        assert!(r.url.contains("__call=search.getResults"));
        assert!(r.url.contains("q=night+ferry"));
    }

    #[test]
    fn unconfigured_and_offline_are_errors_not_crashes() {
        let offline = JioSaavn {
            offline: true,
            ..Default::default()
        };
        assert!(matches!(offline.search("x"), Err(ProviderError::Offline)));
    }

    #[test]
    fn des_round_trip_recovers_the_media_url() {
        use base64::Engine;
        use des::cipher::{Block, BlockCipherEncrypt, KeyInit};
        // Encrypt a real-shaped URL with the same key the decrypt uses, so the
        // round trip proves the DES and padding handling on real block data.
        let url = "http://aac.saavncdn.com/1/2/night_96.mp4\0\0";
        let cipher = des::Des::new_from_slice(JIOSAAVN_KEY).unwrap();
        let padded: Vec<u8> = url.as_bytes().to_vec();
        let mut ct = padded;
        while !ct.len().is_multiple_of(8) {
            ct.push(0);
        }
        for chunk in ct.as_chunks_mut::<8>().0 {
            let Ok(block) = <&mut Block<des::Des>>::try_from(&mut chunk[..]) else {
                panic!("block of wrong length");
            };
            cipher.encrypt_block(block);
        }
        let encoded = base64::engine::general_purpose::STANDARD.encode(&ct);
        let details = serde_json::json!({ "encrypted_media_url": encoded }).to_string();
        let out = JioSaavn::default()
            .parse_media_url(&details, crate::stream::Quality::High)
            .unwrap();
        assert_eq!(out, "http://aac.saavncdn.com/1/2/night_320.mp4");
    }

    #[test]
    fn quality_swap_only_touches_the_filename() {
        assert_eq!(
            swap_quality_suffix("https://aac.saavncdn.com/a/b_96.mp4", "_320"),
            "https://aac.saavncdn.com/a/b_320.mp4"
        );
        assert_eq!(
            swap_quality_suffix("https://x/track-no-marker.mp4", "_320"),
            "https://x/track-no-marker.mp4"
        );
    }
}

#[cfg(test)]
mod soundcloud_tests {
    use super::*;

    const SEARCH: &str = r#"{
        "collection": [
            {
                "id": 123,
                "title": "Night Ferry",
                "duration": 181000,
                "artwork_url": "https://i1.sndcdn.com/artworks-large.jpg",
                "user": { "username": "Hana Oyama" }
            }
        ]
    }"#;

    #[test]
    fn search_results_become_tracks() {
        let sc = SoundCloud {
            client_id: "abc".into(),
            ..Default::default()
        };
        let tracks = sc.parse_search(SEARCH).unwrap();
        assert_eq!(tracks.len(), 1);
        let t = &tracks[0];
        assert_eq!(t.id, "soundcloud:123");
        assert_eq!(t.artist, "Hana Oyama");
        assert_eq!(t.duration_ms, 181_000);
        assert_eq!(
            t.artwork_url.as_deref(),
            Some("https://i1.sndcdn.com/artworks-t500x500.jpg")
        );
    }

    #[test]
    fn without_a_client_id_nothing_is_requested() {
        let sc = SoundCloud::default();
        assert!(matches!(
            sc.search("x"),
            Err(ProviderError::NotConfigured("soundcloud"))
        ));
        assert!(matches!(
            sc.track_streams("1"),
            Err(ProviderError::NotConfigured("soundcloud"))
        ));
    }

    #[test]
    fn the_progressive_stream_url_wins_over_the_hls_manifest() {
        let sc = SoundCloud {
            client_id: "abc".into(),
            ..Default::default()
        };
        let json = r#"{ "progressive": { "url": "https://media/x/stream.mp3" }, "hls": { "url": "https://h/x.m3u8" } }"#;
        assert_eq!(
            sc.parse_streams(json).as_deref(),
            Some("https://media/x/stream.mp3")
        );
        let legacy = r#"{ "http_mp3_128_url": "https://media/legacy.mp3" }"#;
        assert_eq!(
            sc.parse_streams(legacy).as_deref(),
            Some("https://media/legacy.mp3")
        );
    }
}

#[cfg(test)]
mod provider_order_tests {
    use super::*;

    #[test]
    fn ids_map_back_to_kinds_and_unknowns_are_none() {
        assert_eq!(ProviderKind::from_id("innertube"), Some(ProviderKind::InnerTube));
        assert_eq!(ProviderKind::from_id("local"), Some(ProviderKind::Local));
        assert_eq!(ProviderKind::from_id("jiosaavn"), Some(ProviderKind::JioSaavn));
        // The Dart side's own list is wider; its extras map to nothing.
        assert_eq!(ProviderKind::from_id("soundcloud"), None);
        assert_eq!(ProviderKind::from_id("InnerTube"), None, "casing is the id's");
    }

    #[test]
    fn the_users_order_moves_the_enabled_providers() {
        let mut r = ProviderRegistry::default();
        assert_eq!(
            r.enabled,
            vec![ProviderKind::Local, ProviderKind::InnerTube]
        );
        r.set_order(&[ProviderKind::InnerTube, ProviderKind::Local]);
        assert_eq!(
            r.enabled,
            vec![ProviderKind::InnerTube, ProviderKind::Local]
        );
        // A disabled or unknown entry is simply ignored.
        r.set_order(&[
            ProviderKind::Navidrome,
            ProviderKind::Local,
            ProviderKind::InnerTube,
        ]);
        assert_eq!(
            r.enabled,
            vec![ProviderKind::Local, ProviderKind::InnerTube]
        );
    }
}
