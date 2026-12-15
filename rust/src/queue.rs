//! The play queue: order, shuffle, repeat and history.
//!
//! Shuffle is a seeded permutation rather than "pick a random next", so the
//! upcoming list can be shown, it survives a restart, and going back returns
//! exactly where you came from.

use crate::models::{RepeatMode, Track};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct Queue {
    tracks: Vec<Track>,
    /// Index into `tracks` of the current item.
    index: usize,
    /// Play order; `order[position]` indexes `tracks`. Identity when unshuffled.
    order: Vec<usize>,
    position: usize,
    shuffle: bool,
    seed: u64,
    repeat: RepeatMode,
}

impl Queue {
    pub fn new() -> Self {
        Self {
            repeat: RepeatMode::Off,
            ..Default::default()
        }
    }

    pub fn len(&self) -> usize {
        self.tracks.len()
    }

    pub fn is_empty(&self) -> bool {
        self.tracks.is_empty()
    }

    pub fn index(&self) -> usize {
        self.index
    }

    pub fn repeat(&self) -> RepeatMode {
        self.repeat
    }

    pub fn shuffled(&self) -> bool {
        self.shuffle
    }

    pub fn current(&self) -> Option<&Track> {
        self.tracks.get(self.index)
    }

    pub fn tracks(&self) -> &[Track] {
        &self.tracks
    }

    /// Replace the queue and start at `start`.
    pub fn set(&mut self, tracks: Vec<Track>, start: usize) {
        self.index = start.min(tracks.len().saturating_sub(1));
        self.tracks = tracks;
        self.rebuild_order();
    }

    /// Play next: straight after the current item, ahead of anything queued later.
    pub fn play_next(&mut self, track: Track) {
        let at = (self.index + 1).min(self.tracks.len());
        self.tracks.insert(at, track);
        self.reindex_after_insert(at);
    }

    pub fn add_to_end(&mut self, track: Track) {
        self.tracks.push(track);
        let last = self.tracks.len() - 1;
        self.order.push(last);
    }

    pub fn remove(&mut self, at: usize) {
        if at >= self.tracks.len() {
            return;
        }
        self.tracks.remove(at);
        if self.tracks.is_empty() {
            *self = Self::new();
            return;
        }
        if at < self.index || (at == self.index && self.index == self.tracks.len()) {
            self.index = self.index.saturating_sub(1);
        }
        self.index = self.index.min(self.tracks.len() - 1);
        self.rebuild_order();
    }

    /// Drag-reorder, keeping the same song playing.
    pub fn move_track(&mut self, from: usize, to: usize) {
        if from >= self.tracks.len() || to >= self.tracks.len() || from == to {
            return;
        }
        let playing = self.tracks[self.index].id.clone();
        let t = self.tracks.remove(from);
        self.tracks.insert(to, t);
        if let Some(i) = self.tracks.iter().position(|t| t.id == playing) {
            self.index = i;
        }
        self.rebuild_order();
    }

    /// The queue in play order (shuffled order when shuffle is on), so the
    /// queue screen shows what will actually play next rather than the
    /// insertion order.
    pub fn in_order(&self) -> Vec<&Track> {
        self.order
            .iter()
            .filter_map(|&i| self.tracks.get(i))
            .collect()
    }

    /// Jump to a position in the *play order* (what the queue screen shows).
    pub fn jump_to(&mut self, position: usize) -> Option<&Track> {
        if position >= self.order.len() {
            return None;
        }
        self.position = position;
        self.index = self.order[position];
        self.tracks.get(self.index)
    }

    pub fn set_repeat(&mut self, mode: RepeatMode) {
        self.repeat = mode;
    }

    /// Toggle shuffle. Turning it on keeps the current track at the front of the
    /// new order; turning it off restores natural order at the same track.
    pub fn set_shuffle(&mut self, on: bool, seed: u64) {
        self.shuffle = on;
        self.seed = seed;
        self.rebuild_order();
    }

    /// `None` means playback stops (end of queue, repeat off).
    // Not an Iterator: it mutates position and honours repeat-one forever.
    #[allow(clippy::should_implement_trait)]
    pub fn next(&mut self) -> Option<&Track> {
        if self.tracks.is_empty() {
            return None;
        }
        if self.repeat == RepeatMode::One {
            return self.tracks.get(self.index);
        }
        if self.position + 1 < self.order.len() {
            self.position += 1;
        } else if self.repeat == RepeatMode::All {
            self.position = 0;
        } else {
            return None;
        }
        self.index = self.order[self.position];
        self.tracks.get(self.index)
    }

    /// Previous in play order. Repeat-one still steps back, matching every
    /// player people are used to.
    pub fn previous(&mut self) -> Option<&Track> {
        if self.tracks.is_empty() {
            return None;
        }
        if self.position > 0 {
            self.position -= 1;
        } else if self.repeat == RepeatMode::All {
            self.position = self.order.len() - 1;
        } else {
            return self.tracks.get(self.index);
        }
        self.index = self.order[self.position];
        self.tracks.get(self.index)
    }

    /// What the queue sheet lists below the current track.
    pub fn upcoming(&self, max: usize) -> Vec<&Track> {
        self.order
            .iter()
            .skip(self.position + 1)
            .take(max)
            .filter_map(|i| self.tracks.get(*i))
            .collect()
    }

    fn reindex_after_insert(&mut self, at: usize) {
        if at <= self.index {
            self.index += 1;
        }
        self.rebuild_order();
    }

    fn rebuild_order(&mut self) {
        let n = self.tracks.len();
        if n == 0 {
            self.order.clear();
            self.position = 0;
            return;
        }
        if !self.shuffle {
            self.order = (0..n).collect();
            self.position = self.index;
            return;
        }
        // Current track first, the rest permuted by a seeded LCG: deterministic,
        // allocation-free and good enough for a listening order.
        let mut rest: Vec<usize> = (0..n).filter(|i| *i != self.index).collect();
        let mut state = self.seed | 1;
        for i in (1..rest.len()).rev() {
            state = state
                .wrapping_mul(6364136223846793005)
                .wrapping_add(1442695040888963407);
            let j = (state >> 33) as usize % (i + 1);
            rest.swap(i, j);
        }
        self.order = std::iter::once(self.index).chain(rest).collect();
        self.position = 0;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tracks(n: usize) -> Vec<Track> {
        (0..n)
            .map(|i| Track {
                id: format!("t{i}"),
                title: format!("Track {i}"),
                artist: "Hana Oyama".into(),
                album: None,
                duration_ms: 180_000,
                artwork_url: None,
                provider: "innertube".into(),
                explicit: false,
                local_path: None,
            })
            .collect()
    }

    #[test]
    fn plays_in_order_then_stops() {
        let mut q = Queue::new();
        q.set(tracks(3), 0);
        assert_eq!(q.current().unwrap().id, "t0");
        assert_eq!(q.next().unwrap().id, "t1");
        assert_eq!(q.next().unwrap().id, "t2");
        assert!(q.next().is_none(), "end of queue with repeat off");
    }

    #[test]
    fn repeat_all_wraps_both_ways() {
        let mut q = Queue::new();
        q.set(tracks(3), 2);
        q.set_repeat(RepeatMode::All);
        assert_eq!(q.next().unwrap().id, "t0");
        assert_eq!(q.previous().unwrap().id, "t2");
    }

    #[test]
    fn repeat_one_stays_on_the_track() {
        let mut q = Queue::new();
        q.set(tracks(3), 1);
        q.set_repeat(RepeatMode::One);
        assert_eq!(q.next().unwrap().id, "t1");
        assert_eq!(q.next().unwrap().id, "t1");
    }

    #[test]
    fn play_next_jumps_the_line() {
        let mut q = Queue::new();
        q.set(tracks(3), 0);
        let mut extra = tracks(1);
        extra[0].id = "urgent".into();
        q.play_next(extra.remove(0));
        assert_eq!(q.next().unwrap().id, "urgent");
        assert_eq!(q.next().unwrap().id, "t1");
    }

    #[test]
    fn shuffle_keeps_the_current_track_and_covers_every_other_one() {
        let mut q = Queue::new();
        q.set(tracks(6), 3);
        q.set_shuffle(true, 42);
        assert_eq!(
            q.current().unwrap().id,
            "t3",
            "the song playing does not change"
        );
        let mut seen = vec![q.current().unwrap().id.clone()];
        while let Some(t) = q.next() {
            seen.push(t.id.clone());
        }
        seen.sort();
        seen.dedup();
        assert_eq!(seen.len(), 6, "every track is played exactly once");
    }

    #[test]
    fn shuffle_is_the_same_order_for_the_same_seed() {
        let order = |seed| {
            let mut q = Queue::new();
            q.set(tracks(8), 0);
            q.set_shuffle(true, seed);
            let mut v = vec![];
            while let Some(t) = q.next() {
                v.push(t.id.clone());
            }
            v
        };
        assert_eq!(order(7), order(7), "restores identically after a restart");
        assert_ne!(order(7), order(8), "a new seed is a new order");
    }

    #[test]
    fn unshuffling_returns_to_natural_order() {
        let mut q = Queue::new();
        q.set(tracks(5), 1);
        q.set_shuffle(true, 3);
        q.set_shuffle(false, 3);
        assert_eq!(q.current().unwrap().id, "t1");
        assert_eq!(q.next().unwrap().id, "t2");
    }

    #[test]
    fn removing_an_earlier_track_keeps_the_song_playing() {
        let mut q = Queue::new();
        q.set(tracks(4), 2);
        q.remove(0);
        assert_eq!(q.current().unwrap().id, "t2");
    }

    #[test]
    fn reordering_keeps_the_song_playing() {
        let mut q = Queue::new();
        q.set(tracks(4), 1);
        q.move_track(3, 0);
        assert_eq!(q.current().unwrap().id, "t1");
    }

    #[test]
    fn emptying_the_queue_resets_it() {
        let mut q = Queue::new();
        q.set(tracks(1), 0);
        q.remove(0);
        assert!(q.is_empty());
        assert!(q.current().is_none());
        assert!(q.next().is_none());
    }

    #[test]
    fn upcoming_lists_what_comes_after_the_current_track() {
        let mut q = Queue::new();
        q.set(tracks(5), 0);
        let up: Vec<_> = q.upcoming(2).iter().map(|t| t.id.clone()).collect();
        assert_eq!(up, vec!["t1", "t2"]);
    }
}
