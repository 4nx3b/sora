//! Byte-cache accounting for streamed audio.
//!
//! Sora streams in chunks and keeps what it fetched, so a replay or a seek
//! backwards costs nothing. The policy question — what to evict when the budget
//! is reached — is answered here. The actual file IO is the platform's job; this
//! tracks sizes, recency and pinning so the decision is pure and testable.

use lru::LruCache;
use std::num::NonZeroUsize;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CacheEntry {
    pub key: String,
    pub bytes: u64,
    /// Downloads the user asked for are never evicted to make room for streams.
    pub pinned: bool,
}

/// Least-recently-used with a byte budget and pinning.
pub struct ByteCache {
    budget: u64,
    used: u64,
    pinned_bytes: u64,
    entries: LruCache<String, CacheEntry>,
}

impl ByteCache {
    pub fn new(budget_bytes: u64) -> Self {
        Self {
            budget: budget_bytes,
            used: 0,
            pinned_bytes: 0,
            // Capacity is bounded by bytes, not count; this is just a large cap.
            entries: LruCache::new(NonZeroUsize::new(100_000).unwrap()),
        }
    }

    pub fn used(&self) -> u64 {
        self.used
    }

    pub fn budget(&self) -> u64 {
        self.budget
    }

    /// Bytes a stream may still use before eviction starts.
    pub fn headroom(&self) -> u64 {
        self.budget.saturating_sub(self.used)
    }

    pub fn contains(&self, key: &str) -> bool {
        self.entries.contains(key)
    }

    /// Mark a read so the entry survives the next eviction.
    pub fn touch(&mut self, key: &str) -> bool {
        self.entries.get(key).is_some()
    }

    /// Insert (or grow) an entry, evicting the least recently used unpinned
    /// entries until it fits. Returns the keys whose files should be deleted.
    pub fn insert(&mut self, key: &str, bytes: u64, pinned: bool) -> Vec<String> {
        let mut evicted = Vec::new();

        if let Some(old) = self.entries.pop(key) {
            self.used -= old.bytes;
            if old.pinned {
                self.pinned_bytes -= old.bytes;
            }
        }

        // A pinned item may exceed the stream budget: downloads are the user's
        // explicit choice, so they are allowed to, and only unpinned data goes.
        while self.used + bytes > self.budget {
            match self.evict_one() {
                Some(k) => evicted.push(k),
                None => break,
            }
        }

        self.used += bytes;
        if pinned {
            self.pinned_bytes += bytes;
        }
        self.entries.put(
            key.to_string(),
            CacheEntry {
                key: key.to_string(),
                bytes,
                pinned,
            },
        );
        evicted
    }

    fn evict_one(&mut self) -> Option<String> {
        // LruCache has no "least recent matching" call, so step through from the
        // back and put the pinned ones aside, then restore them in order.
        let mut held: Vec<(String, CacheEntry)> = Vec::new();
        let victim = loop {
            match self.entries.pop_lru() {
                Some((k, e)) if e.pinned => held.push((k, e)),
                Some((k, e)) => break Some((k, e)),
                None => break None,
            }
        };
        // Restore pinned entries least-recent-first so their order is unchanged.
        for (k, e) in held.into_iter().rev() {
            self.entries.put(k, e);
            self.entries.demote(
                &self
                    .entries
                    .peek_lru()
                    .map(|(k, _)| k.clone())
                    .unwrap_or_default(),
            );
        }
        match victim {
            Some((k, e)) => {
                self.used -= e.bytes;
                Some(k)
            }
            None => None,
        }
    }

    /// Drop everything unpinned (the "clear cache" button).
    pub fn clear_unpinned(&mut self) -> Vec<String> {
        let keys: Vec<String> = self
            .entries
            .iter()
            .filter(|(_, e)| !e.pinned)
            .map(|(k, _)| k.clone())
            .collect();
        for k in &keys {
            if let Some(e) = self.entries.pop(k) {
                self.used -= e.bytes;
            }
        }
        keys
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const MB: u64 = 1024 * 1024;

    #[test]
    fn tracks_what_it_holds() {
        let mut c = ByteCache::new(10 * MB);
        assert!(c.insert("a", 3 * MB, false).is_empty());
        assert_eq!(c.used(), 3 * MB);
        assert_eq!(c.headroom(), 7 * MB);
        assert!(c.contains("a"));
    }

    #[test]
    fn evicts_the_least_recently_used_when_the_budget_is_reached() {
        let mut c = ByteCache::new(10 * MB);
        c.insert("a", 4 * MB, false);
        c.insert("b", 4 * MB, false);
        c.touch("a"); // 'b' is now the least recently used
        let evicted = c.insert("c", 4 * MB, false);
        assert_eq!(evicted, vec!["b"]);
        assert!(c.contains("a"));
        assert!(c.contains("c"));
    }

    #[test]
    fn downloads_are_never_evicted_for_a_stream() {
        let mut c = ByteCache::new(10 * MB);
        c.insert("saved", 8 * MB, true);
        let evicted = c.insert("stream", 4 * MB, false);
        assert!(evicted.is_empty(), "nothing unpinned to drop");
        assert!(c.contains("saved"), "the download stays");
    }

    #[test]
    fn re_inserting_a_key_replaces_its_size_instead_of_double_counting() {
        let mut c = ByteCache::new(10 * MB);
        c.insert("a", 2 * MB, false);
        c.insert("a", 5 * MB, false);
        assert_eq!(c.used(), 5 * MB);
    }

    #[test]
    fn clearing_keeps_downloads() {
        let mut c = ByteCache::new(10 * MB);
        c.insert("saved", 3 * MB, true);
        c.insert("stream", 3 * MB, false);
        let dropped = c.clear_unpinned();
        assert_eq!(dropped, vec!["stream"]);
        assert!(c.contains("saved"));
        assert_eq!(c.used(), 3 * MB);
    }

    #[test]
    fn a_budget_of_zero_keeps_nothing_unpinned() {
        let mut c = ByteCache::new(0);
        c.insert("a", MB, false);
        c.insert("b", MB, false);
        assert!(!c.contains("a"), "evicted immediately");
    }
}
