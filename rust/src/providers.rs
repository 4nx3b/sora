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

    fn request(&self, endpoint: &str, body: serde_json::Value) -> Result<ProviderRequest, ProviderError> {
        if self.offline {
            return Err(ProviderError::Offline);
        }
        let mut headers = vec![
            ("Content-Type".into(), "application/json".into()),
            ("Origin".into(), self.api_origin.to_string()),
            ("Referer".into(), format!("{}/", self.api_origin)),
            ("X-YouTube-Client-Name".into(), "67".into()),
            ("X-YouTube-Client-Version".into(), self.client_version.into()),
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
        content_length: f
            .get("contentLength")
            .and_then(|c| c.as_str().and_then(|s| s.parse().ok()).or_else(|| c.as_u64())),
        url: f.get("url").and_then(|u| u.as_str()).map(str::to_string),
    })
}

fn collect_renderers(v: &serde_json::Value, out: &mut Vec<Track>) {
    match v {
        serde_json::Value::Object(map) => {
            if let Some(r) = map.get("musicResponsiveListItemRenderer") {
                if let Some(t) = track_from_renderer(r) {
                    out.push(t);
                }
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
        .find(|p| !looks_like_duration(p) && !p.eq_ignore_ascii_case("song") && !p.eq_ignore_ascii_case("video"))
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
        album: parts.get(1).filter(|p| !looks_like_duration(p)).map(|s| s.to_string()),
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
    let parts: Vec<u64> = s.split(':').map(|p| p.parse().ok()).collect::<Option<_>>()?;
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
        assert!(req
            .headers
            .iter()
            .any(|(k, v)| k == "Origin" && v == "https://music.youtube.com"));
        let body: serde_json::Value = serde_json::from_str(req.body.as_ref().unwrap()).unwrap();
        assert_eq!(body["query"], "night ferry");
        assert_eq!(body["context"]["client"]["clientName"], "WEB_REMIX");
    }

    #[test]
    fn visitor_data_is_sent_as_a_header_when_known() {
        let mut it = InnerTube::default();
        assert!(!it.search("x").unwrap().headers.iter().any(|(k, _)| k == "X-Goog-Visitor-Id"));
        it.visitor_data = Some("CgtE".into());
        assert!(it.search("x").unwrap().headers.iter().any(|(k, v)| k == "X-Goog-Visitor-Id" && v == "CgtE"));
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
        assert_eq!(t.artwork_url.as_deref(), Some("https://img/large.jpg"), "largest thumbnail");
    }

    #[test]
    fn a_response_with_no_results_is_an_empty_list_not_an_error() {
        let tracks = InnerTube::default().parse_search("{\"contents\":{}}").unwrap();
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
    use crate::stream::{select_format, Quality};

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
        assert_eq!(opus.bitrate_bps, 140_000, "averageBitrate wins over peak bitrate");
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
