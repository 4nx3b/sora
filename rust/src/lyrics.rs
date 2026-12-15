//! Timed-lyrics parsing and lookup.
//!
//! Providers hand back LRC (and plain text). Parsing runs once off the UI
//! isolate; the per-frame question the lyrics view asks — "which line is active
//! at t?" — is a binary search here rather than a scan in Dart on every frame.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct LyricLine {
    pub at_ms: u64,
    pub text: String,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Lyrics {
    pub lines: Vec<LyricLine>,
    /// False for providers that only have unsynced text.
    pub synced: bool,
}

/// Parse LRC. Handles `[mm:ss.xx]`, `[mm:ss:xx]`, `[hh:mm:ss.xx]`, several
/// timestamps on one line, and metadata tags like `[ar:...]` (skipped).
/// Text with no timestamps comes back unsynced, in order.
pub fn parse_lrc(src: &str) -> Lyrics {
    let mut lines: Vec<LyricLine> = Vec::new();
    let mut any_timestamp = false;

    for raw in src.lines() {
        let line = raw.trim();
        if line.is_empty() {
            continue;
        }
        let mut rest = line;
        let mut stamps: Vec<u64> = Vec::new();

        while rest.starts_with('[') {
            let Some(close) = rest.find(']') else { break };
            let tag = &rest[1..close];
            match parse_timestamp(tag) {
                Some(ms) => {
                    stamps.push(ms);
                    rest = rest[close + 1..].trim_start();
                }
                // [ar:], [ti:], [offset:] and friends: not a time, so stop.
                None => {
                    rest = rest[close + 1..].trim_start();
                    stamps.clear();
                    break;
                }
            }
        }

        let text = rest.trim().to_string();
        if stamps.is_empty() {
            if !text.is_empty() {
                lines.push(LyricLine { at_ms: 0, text });
            }
        } else {
            any_timestamp = true;
            for ms in stamps {
                lines.push(LyricLine {
                    at_ms: ms,
                    text: text.clone(),
                });
            }
        }
    }

    if any_timestamp {
        lines.sort_by_key(|l| l.at_ms);
        // Blank timed lines are the gaps between verses; keep them so the view
        // can hold an empty beat instead of hanging on the previous line.
    } else {
        lines.retain(|l| !l.text.is_empty());
    }

    Lyrics {
        synced: any_timestamp,
        lines,
    }
}

fn parse_timestamp(tag: &str) -> Option<u64> {
    let parts: Vec<&str> = tag.split([':', '.']).collect();
    if parts.len() < 2 || parts.len() > 4 {
        return None;
    }
    if !parts
        .iter()
        .all(|p| !p.is_empty() && p.bytes().all(|b| b.is_ascii_digit()))
    {
        return None;
    }
    let nums: Vec<u64> = parts.iter().filter_map(|p| p.parse().ok()).collect();
    if nums.len() != parts.len() {
        return None;
    }
    let (h, m, s, frac, frac_digits) = match nums.len() {
        2 => (0, nums[0], nums[1], 0, 0),
        3 => (0, nums[0], nums[1], nums[2], parts[2].len()),
        _ => (nums[0], nums[1], nums[2], nums[3], parts[3].len()),
    };
    if m > 59 && h > 0 {
        return None;
    }
    let frac_ms = match frac_digits {
        0 => 0,
        1 => frac * 100,
        2 => frac * 10,
        _ => frac,
    };
    Some(h * 3_600_000 + m * 60_000 + s * 1000 + frac_ms)
}

impl Lyrics {
    /// Index of the line that should be highlighted at `position_ms`, or `None`
    /// before the first line. O(log n), called once per frame while scrolling.
    pub fn active_index(&self, position_ms: u64) -> Option<usize> {
        if !self.synced || self.lines.is_empty() || position_ms < self.lines[0].at_ms {
            return None;
        }
        let mut lo = 0usize;
        let mut hi = self.lines.len();
        while lo < hi {
            let mid = (lo + hi) / 2;
            if self.lines[mid].at_ms <= position_ms {
                lo = mid + 1;
            } else {
                hi = mid;
            }
        }
        Some(lo - 1)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_standard_lrc() {
        let l = parse_lrc("[00:12.00]First light\n[00:15.50]Harbour wall\n");
        assert!(l.synced);
        assert_eq!(l.lines.len(), 2);
        assert_eq!(l.lines[0].at_ms, 12_000);
        assert_eq!(l.lines[1].at_ms, 15_500);
        assert_eq!(l.lines[1].text, "Harbour wall");
    }

    #[test]
    fn skips_metadata_tags() {
        let l = parse_lrc("[ar:Hana Oyama]\n[ti:Night Ferry]\n[00:05.00]Hello\n");
        assert_eq!(l.lines.len(), 1);
        assert_eq!(l.lines[0].text, "Hello");
    }

    #[test]
    fn handles_repeated_timestamps_on_one_line() {
        let l = parse_lrc("[00:10.00][01:10.00]Chorus\n");
        assert_eq!(l.lines.len(), 2);
        assert_eq!(l.lines[0].at_ms, 10_000);
        assert_eq!(l.lines[1].at_ms, 70_000);
    }

    #[test]
    fn accepts_colon_hundredths_and_hours() {
        assert_eq!(parse_lrc("[00:12:30]x").lines[0].at_ms, 12_300);
        assert_eq!(parse_lrc("[01:02:03.00]x").lines[0].at_ms, 3_723_000);
    }

    #[test]
    fn plain_text_comes_back_unsynced() {
        let l = parse_lrc("First light\nHarbour wall\n");
        assert!(!l.synced);
        assert_eq!(l.lines.len(), 2);
        assert!(l.active_index(99_000).is_none(), "nothing to highlight");
    }

    #[test]
    fn out_of_order_timestamps_are_sorted() {
        let l = parse_lrc("[00:20.00]Second\n[00:10.00]First\n");
        assert_eq!(l.lines[0].text, "First");
    }

    #[test]
    fn finds_the_active_line() {
        let l = parse_lrc("[00:10.00]A\n[00:20.00]B\n[00:30.00]C\n");
        assert_eq!(l.active_index(9_999), None, "before the first line");
        assert_eq!(l.active_index(10_000), Some(0), "exactly on a line");
        assert_eq!(l.active_index(19_999), Some(0));
        assert_eq!(l.active_index(20_000), Some(1));
        assert_eq!(
            l.active_index(999_999),
            Some(2),
            "past the end holds the last"
        );
    }

    #[test]
    fn empty_input_is_empty_not_a_panic() {
        let l = parse_lrc("");
        assert!(l.lines.is_empty());
        assert_eq!(l.active_index(0), None);
    }
}
