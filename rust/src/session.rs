//! Session state around playback, ported from sora-private's HistoryScreen,
//! PersistQueue, SleepTimer, SongTuning and recent searches.
//!
//! All of it is plain data with no clock or IO of its own: callers pass `now_ms`
//! and the app writes the JSON from `Session::to_json` to disk, so every rule
//! here is unit-testable on the host.

use crate::models::Track;
use crate::queue::Queue;
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, VecDeque};

pub const HISTORY_CAPACITY: usize = 500;
pub const RECENT_SEARCH_CAPACITY: usize = 20;
/// The same track again within this window is one listen, not two.
pub const REPEAT_WINDOW_MS: u64 = 60_000;

// ── history ─────────────────────────────────────────────────────────────

/// How long a track must play before it counts: half its length or four
/// minutes, whichever is shorter, but never under 30 s (or the whole track,
/// when it is shorter than that). The usual scrobbling rule.
pub fn listen_threshold_ms(duration_ms: u64) -> u64 {
    if duration_ms == 0 {
        return 30_000;
    }
    let half = std::cmp::min(duration_ms / 2, 240_000);
    let floor = std::cmp::min(duration_ms, 30_000);
    std::cmp::max(half, floor)
}

pub fn counts_as_listen(listened_ms: u64, duration_ms: u64) -> bool {
    listened_ms >= listen_threshold_ms(duration_ms)
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct HistoryEntry {
    pub track: Track,
    pub played_at_ms: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct TrackPlays {
    pub track: Track,
    pub plays: u32,
}

/// Newest first, bounded.
#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct History {
    entries: VecDeque<HistoryEntry>,
}

impl History {
    /// Returns false when the listen was folded into the previous one.
    pub fn record(&mut self, track: Track, played_at_ms: u64) -> bool {
        if let Some(last) = self.entries.front()
            && last.track.id == track.id
            && played_at_ms.saturating_sub(last.played_at_ms) < REPEAT_WINDOW_MS
        {
            return false;
        }
        self.entries.push_front(HistoryEntry {
            track,
            played_at_ms,
        });
        self.entries.truncate(HISTORY_CAPACITY);
        true
    }

    pub fn recent(&self, max: usize) -> Vec<HistoryEntry> {
        self.entries.iter().take(max).cloned().collect()
    }

    pub fn len(&self) -> usize {
        self.entries.len()
    }

    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }

    pub fn clear(&mut self) {
        self.entries.clear();
    }

    /// Most played first; ties go to the most recently played.
    pub fn top_tracks(&self, max: usize) -> Vec<TrackPlays> {
        let mut out: Vec<TrackPlays> = Vec::new();
        let mut at: HashMap<&str, usize> = HashMap::new();
        for e in &self.entries {
            match at.get(e.track.id.as_str()) {
                Some(&i) => out[i].plays += 1,
                None => {
                    at.insert(e.track.id.as_str(), out.len());
                    out.push(TrackPlays {
                        track: e.track.clone(),
                        plays: 1,
                    });
                }
            }
        }
        // Stable sort keeps recency order among equal counts.
        out.sort_by_key(|p| std::cmp::Reverse(p.plays));
        out.truncate(max);
        out
    }
}

// ── recent searches ─────────────────────────────────────────────────────

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct RecentSearches {
    items: VecDeque<String>,
}

impl RecentSearches {
    pub fn push(&mut self, query: &str) {
        let q = query.trim();
        if q.is_empty() {
            return;
        }
        let key = q.to_lowercase();
        self.items.retain(|s| s.to_lowercase() != key);
        self.items.push_front(q.to_string());
        self.items.truncate(RECENT_SEARCH_CAPACITY);
    }

    pub fn remove(&mut self, query: &str) {
        let key = query.trim().to_lowercase();
        self.items.retain(|s| s.to_lowercase() != key);
    }

    pub fn list(&self) -> Vec<String> {
        self.items.iter().cloned().collect()
    }

    pub fn clear(&mut self) {
        self.items.clear();
    }
}

// ── sleep timer ─────────────────────────────────────────────────────────

/// The last stretch of a timed sleep fades the volume down rather than cutting.
pub const SLEEP_FADE_MS: u64 = 10_000;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
pub enum SleepTimer {
    #[default]
    Off,
    At {
        deadline_ms: u64,
    },
    EndOfTrack,
}

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct SleepCheck {
    pub stop: bool,
    /// 0.0-1.0, applied to the output volume.
    pub volume: f32,
}

impl SleepTimer {
    /// `minutes == 0` turns the timer off.
    pub fn after(now_ms: u64, minutes: u32) -> Self {
        if minutes == 0 {
            return SleepTimer::Off;
        }
        SleepTimer::At {
            deadline_ms: now_ms + u64::from(minutes) * 60_000,
        }
    }

    pub fn remaining_ms(&self, now_ms: u64) -> Option<u64> {
        match self {
            SleepTimer::At { deadline_ms } => Some(deadline_ms.saturating_sub(now_ms)),
            _ => None,
        }
    }

    pub fn check(&self, now_ms: u64, track_ended: bool) -> SleepCheck {
        match *self {
            SleepTimer::Off => SleepCheck {
                stop: false,
                volume: 1.0,
            },
            SleepTimer::EndOfTrack => SleepCheck {
                stop: track_ended,
                volume: 1.0,
            },
            SleepTimer::At { deadline_ms } => {
                let left = deadline_ms.saturating_sub(now_ms);
                SleepCheck {
                    stop: left == 0,
                    volume: if left >= SLEEP_FADE_MS {
                        1.0
                    } else {
                        left as f32 / SLEEP_FADE_MS as f32
                    },
                }
            }
        }
    }
}

// ── speed and pitch ─────────────────────────────────────────────────────

pub const SPEED_MIN: f32 = 0.25;
pub const SPEED_MAX: f32 = 3.0;
pub const PITCH_RANGE: f32 = 12.0;

#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct Tuning {
    pub speed: f32,
    pub pitch_semitones: f32,
}

impl Default for Tuning {
    fn default() -> Self {
        Self {
            speed: 1.0,
            pitch_semitones: 0.0,
        }
    }
}

impl Tuning {
    /// Clamped to what the player can do; NaN or infinity falls back to neutral.
    pub fn new(speed: f32, pitch_semitones: f32) -> Self {
        let speed = if speed.is_finite() {
            speed.clamp(SPEED_MIN, SPEED_MAX)
        } else {
            1.0
        };
        let pitch_semitones = if pitch_semitones.is_finite() {
            pitch_semitones.clamp(-PITCH_RANGE, PITCH_RANGE)
        } else {
            0.0
        };
        Self {
            speed,
            pitch_semitones,
        }
    }

    /// The multiplier the audio player takes (just_audio setPitch).
    pub fn pitch_factor(&self) -> f32 {
        2f32.powf(self.pitch_semitones / 12.0)
    }

    pub fn is_neutral(&self) -> bool {
        (self.speed - 1.0).abs() < f32::EPSILON && self.pitch_semitones.abs() < f32::EPSILON
    }
}

// ── persistence ─────────────────────────────────────────────────────────

pub const SESSION_VERSION: u32 = 1;

/// What survives a restart. The sleep timer deliberately does not.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Session {
    pub version: u32,
    pub queue: Queue,
    pub position_ms: u64,
    pub history: History,
    pub recent_searches: RecentSearches,
    pub tuning: Tuning,
}

impl Session {
    pub fn to_json(&self) -> String {
        serde_json::to_string(self).unwrap_or_default()
    }

    /// `None` for another version, malformed JSON or an inconsistent queue, so a
    /// bad file starts the app fresh instead of crashing it.
    pub fn from_json(json: &str) -> Option<Self> {
        let s: Self = serde_json::from_str(json).ok()?;
        if s.version != SESSION_VERSION {
            return None;
        }
        if !s.queue.is_empty() && s.queue.index() >= s.queue.len() {
            return None;
        }
        Some(s)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn t(id: &str, duration_ms: u64) -> Track {
        Track {
            id: id.to_string(),
            title: id.to_string(),
            artist: "Mera Low".into(),
            album: None,
            duration_ms,
            artwork_url: None,
            provider: "local".into(),
            explicit: false,
            local_path: None,
        }
    }

    #[test]
    fn listen_threshold_follows_the_scrobbling_rule() {
        assert_eq!(listen_threshold_ms(0), 30_000);
        assert_eq!(listen_threshold_ms(200_000), 100_000);
        assert_eq!(listen_threshold_ms(1_200_000), 240_000);
        assert_eq!(listen_threshold_ms(20_000), 20_000);
        assert!(counts_as_listen(100_000, 200_000));
        assert!(!counts_as_listen(99_999, 200_000));
    }

    #[test]
    fn history_is_newest_first_and_folds_quick_repeats() {
        let mut h = History::default();
        assert!(h.record(t("a", 1), 0));
        assert!(h.record(t("b", 1), 1_000));
        assert!(!h.record(t("b", 1), 30_000), "same track within a minute");
        assert!(h.record(t("b", 1), 120_000));
        let ids: Vec<_> = h.recent(10).into_iter().map(|e| e.track.id).collect();
        assert_eq!(ids, ["b", "b", "a"]);
    }

    #[test]
    fn history_is_bounded() {
        let mut h = History::default();
        for i in 0..(HISTORY_CAPACITY as u64 + 50) {
            h.record(t(&format!("t{i}"), 1), i * 100_000);
        }
        assert_eq!(h.len(), HISTORY_CAPACITY);
        assert_eq!(
            h.recent(1)[0].track.id,
            format!("t{}", HISTORY_CAPACITY + 49)
        );
    }

    #[test]
    fn top_tracks_count_plays_and_break_ties_by_recency() {
        let mut h = History::default();
        h.record(t("a", 1), 0);
        h.record(t("b", 1), 100_000);
        h.record(t("a", 1), 200_000);
        h.record(t("c", 1), 300_000);
        let top = h.top_tracks(3);
        assert_eq!(top[0].track.id, "a");
        assert_eq!(top[0].plays, 2);
        assert_eq!(top[1].track.id, "c", "c is more recent than b");
        assert_eq!(top.len(), 3);
    }

    #[test]
    fn recent_searches_dedupe_trim_and_cap() {
        let mut r = RecentSearches::default();
        r.push("  harbour ");
        r.push("");
        r.push("night ferry");
        r.push("HARBOUR");
        assert_eq!(r.list(), ["HARBOUR", "night ferry"]);
        r.remove("Night Ferry");
        assert_eq!(r.list(), ["HARBOUR"]);
        for i in 0..40 {
            r.push(&format!("q{i}"));
        }
        assert_eq!(r.list().len(), RECENT_SEARCH_CAPACITY);
        assert_eq!(r.list()[0], "q39");
    }

    #[test]
    fn timed_sleep_fades_then_stops() {
        let s = SleepTimer::after(1_000, 1);
        assert_eq!(s.remaining_ms(1_000), Some(60_000));
        let early = s.check(1_000, false);
        assert!(!early.stop);
        assert_eq!(early.volume, 1.0);
        let fading = s.check(61_000 - SLEEP_FADE_MS / 2, false);
        assert!(!fading.stop);
        assert!((fading.volume - 0.5).abs() < 1e-6);
        let done = s.check(61_000, false);
        assert!(done.stop);
        assert_eq!(done.volume, 0.0);
        assert_eq!(SleepTimer::after(0, 0), SleepTimer::Off);
    }

    #[test]
    fn end_of_track_sleep_waits_for_the_track() {
        let s = SleepTimer::EndOfTrack;
        assert!(!s.check(5, false).stop);
        assert!(s.check(5, true).stop);
        assert!(!SleepTimer::Off.check(5, true).stop);
    }

    #[test]
    fn tuning_clamps_and_maps_pitch() {
        let t = Tuning::new(9.0, -40.0);
        assert_eq!(t.speed, SPEED_MAX);
        assert_eq!(t.pitch_semitones, -PITCH_RANGE);
        assert_eq!(Tuning::new(f32::NAN, f32::INFINITY), Tuning::default());
        assert!((Tuning::new(1.0, 12.0).pitch_factor() - 2.0).abs() < 1e-5);
        assert!(Tuning::default().is_neutral());
        assert!(!Tuning::new(1.25, 0.0).is_neutral());
    }

    fn session() -> Session {
        let mut queue = Queue::new();
        queue.set(vec![t("a", 1), t("b", 1)], 1);
        let mut history = History::default();
        history.record(t("a", 1), 0);
        let mut recent_searches = RecentSearches::default();
        recent_searches.push("harbour");
        Session {
            version: SESSION_VERSION,
            queue,
            position_ms: 42_000,
            history,
            recent_searches,
            tuning: Tuning::new(1.25, 2.0),
        }
    }

    #[test]
    fn session_round_trips() {
        let back = Session::from_json(&session().to_json()).expect("restores");
        assert_eq!(back.queue.index(), 1);
        assert_eq!(back.queue.current().unwrap().id, "b");
        assert_eq!(back.position_ms, 42_000);
        assert_eq!(back.history.len(), 1);
        assert_eq!(back.recent_searches.list(), ["harbour"]);
        assert_eq!(back.tuning, Tuning::new(1.25, 2.0));
    }

    #[test]
    fn bad_sessions_are_rejected_not_trusted() {
        assert!(Session::from_json("not json").is_none());
        let mut v: serde_json::Value = serde_json::from_str(&session().to_json()).unwrap();
        v["version"] = serde_json::json!(SESSION_VERSION + 1);
        assert!(
            Session::from_json(&v.to_string()).is_none(),
            "other version"
        );
        let mut v: serde_json::Value = serde_json::from_str(&session().to_json()).unwrap();
        v["queue"]["index"] = serde_json::json!(99);
        assert!(
            Session::from_json(&v.to_string()).is_none(),
            "index past the end"
        );
    }
}
