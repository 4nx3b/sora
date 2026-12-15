//! The data the app shows. Deliberately flat and `Clone`-cheap: these cross the
//! bridge, so every field is a plain owned value with no lifetimes.

use serde::{Deserialize, Serialize};

/// A playable item. `id` is provider-scoped (`provider:native_id`).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Track {
    pub id: String,
    pub title: String,
    pub artist: String,
    pub album: Option<String>,
    /// Milliseconds. 0 when the provider did not say.
    pub duration_ms: u64,
    pub artwork_url: Option<String>,
    pub provider: String,
    pub explicit: bool,
    /// Set for items the user has on disk.
    pub local_path: Option<String>,
}

impl Track {
    pub fn duration_label(&self) -> String {
        format_duration(self.duration_ms)
    }
}

/// `m:ss`, or `h:mm:ss` past an hour. Used for every timecode in the UI, so it
/// lives here rather than being re-implemented in Dart.
pub fn format_duration(ms: u64) -> String {
    let total = ms / 1000;
    let (h, m, s) = (total / 3600, (total % 3600) / 60, total % 60);
    if h > 0 {
        format!("{h}:{m:02}:{s:02}")
    } else {
        format!("{m}:{s:02}")
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Album {
    pub id: String,
    pub title: String,
    pub artist: String,
    pub year: Option<u32>,
    pub artwork_url: Option<String>,
    pub track_count: u32,
    pub provider: String,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Artist {
    pub id: String,
    pub name: String,
    pub artwork_url: Option<String>,
    pub provider: String,
}

/// One horizontal row on the home screen.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Shelf {
    pub title: String,
    pub kicker: Option<String>,
    pub items: Vec<ShelfItem>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum ShelfItem {
    Track(Track),
    Album(Album),
    Artist(Artist),
}

impl ShelfItem {
    pub fn title(&self) -> &str {
        match self {
            ShelfItem::Track(t) => &t.title,
            ShelfItem::Album(a) => &a.title,
            ShelfItem::Artist(a) => &a.name,
        }
    }

    pub fn artwork_url(&self) -> Option<&str> {
        match self {
            ShelfItem::Track(t) => t.artwork_url.as_deref(),
            ShelfItem::Album(a) => a.artwork_url.as_deref(),
            ShelfItem::Artist(a) => a.artwork_url.as_deref(),
        }
    }
}

/// What the player tells the UI. One struct per frame-worth of state, so the
/// bridge carries one message instead of six.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct PlayerSnapshot {
    pub current: Option<Track>,
    pub position_ms: u64,
    pub duration_ms: u64,
    pub playing: bool,
    pub buffering: bool,
    pub queue_len: u32,
    pub queue_index: u32,
    pub repeat: RepeatMode,
    pub shuffle: bool,
}

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize, Deserialize)]
pub enum RepeatMode {
    #[default]
    Off,
    All,
    One,
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn durations_read_as_timecodes() {
        assert_eq!(format_duration(0), "0:00");
        assert_eq!(format_duration(9_000), "0:09");
        assert_eq!(format_duration(61_000), "1:01");
        assert_eq!(format_duration(599_000), "9:59");
        assert_eq!(format_duration(3_600_000), "1:00:00");
        assert_eq!(format_duration(3_661_000), "1:01:01");
    }

    #[test]
    fn durations_round_down_to_the_second() {
        assert_eq!(format_duration(1_999), "0:01");
    }
}
