//! Search ranking. Providers answer in their own order, which is rarely the
//! order a person means; merging several providers makes that worse. Scoring
//! happens here, off the UI isolate, because it touches every result.

use crate::models::Track;

/// Case- and punctuation-insensitive, so `Don't Stop` matches `dont stop`.
fn normalize(s: &str) -> String {
    s.chars()
        .filter_map(|c| {
            if c.is_alphanumeric() {
                Some(c.to_ascii_lowercase())
            } else if c.is_whitespace() {
                Some(' ')
            } else {
                None
            }
        })
        .collect::<String>()
        .split_whitespace()
        .collect::<Vec<_>>()
        .join(" ")
}

/// 0.0–1.0. Exact title beats prefix beats word-subset beats substring.
/// Artist matches count, but less than title matches.
pub fn score(query: &str, track: &Track) -> f32 {
    let q = normalize(query);
    if q.is_empty() {
        return 0.0;
    }
    let title = normalize(&track.title);
    let artist = normalize(&track.artist);

    // Ceiling is 0.95, not 1.0, so the bonuses below still have room to apply.
    let mut s: f32 = if title == q {
        0.95
    } else if title.starts_with(&q) {
        0.85
    } else if word_subset(&q, &title) {
        0.7
    } else if title.contains(&q) {
        0.55
    } else {
        0.0
    };

    if s == 0.0 {
        // "artist - title" and bare artist queries still have to land.
        let combined = format!("{artist} {title}");
        if artist == q {
            s = 0.6;
        } else if word_subset(&q, &combined) {
            s = 0.45;
        } else if combined.contains(&q) {
            s = 0.3;
        }
    } else if word_subset(&q, &artist) {
        s = (s + 0.05).min(1.0);
    }

    // A track already on disk is the one the user most likely wants.
    if track.local_path.is_some() {
        s = (s + 0.04).min(1.0);
    }
    s
}

/// Every word of `q` appears as a word of `hay`.
fn word_subset(q: &str, hay: &str) -> bool {
    let words: Vec<&str> = hay.split(' ').collect();
    !q.is_empty() && q.split(' ').all(|w| words.contains(&w))
}

/// Merge provider results: dedupe by (title, artist, ~duration), then sort by
/// score. Stable, so equal scores keep provider order and the list does not
/// shuffle between identical searches.
pub fn rank(query: &str, mut tracks: Vec<Track>) -> Vec<Track> {
    tracks.retain(|t| !t.title.trim().is_empty());

    let mut seen: Vec<(String, String, u64)> = Vec::new();
    tracks.retain(|t| {
        let key = (
            normalize(&t.title),
            normalize(&t.artist),
            // Same recording from two providers rarely agrees to the second.
            t.duration_ms / 3000,
        );
        if seen.contains(&key) {
            false
        } else {
            seen.push(key);
            true
        }
    });

    let mut scored: Vec<(f32, usize, Track)> = tracks
        .into_iter()
        .enumerate()
        .map(|(i, t)| (score(query, &t), i, t))
        .filter(|(s, _, _)| *s > 0.0)
        .collect();

    scored.sort_by(|a, b| b.0.partial_cmp(&a.0).unwrap().then(a.1.cmp(&b.1)));
    scored.into_iter().map(|(_, _, t)| t).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn track(title: &str, artist: &str, ms: u64, provider: &str) -> Track {
        Track {
            id: format!("{provider}:{title}"),
            title: title.into(),
            artist: artist.into(),
            album: None,
            duration_ms: ms,
            artwork_url: None,
            provider: provider.into(),
            explicit: false,
            local_path: None,
        }
    }

    #[test]
    fn exact_title_outranks_a_substring() {
        let exact = track("Paper Lanterns", "Hana Oyama", 200_000, "a");
        let partial = track(
            "Paper Lanterns (Live at Koenji)",
            "Hana Oyama",
            240_000,
            "a",
        );
        assert!(score("paper lanterns", &exact) > score("paper lanterns", &partial));
    }

    #[test]
    fn punctuation_and_case_do_not_matter() {
        let t = track("Don't Stop", "Mera Low", 180_000, "a");
        let exact = score("dont stop", &t);
        assert!(exact >= 0.95, "an exact title match scores at the top");
        assert_eq!(score("DON'T STOP", &t), exact);
    }

    #[test]
    fn artist_queries_find_tracks() {
        let t = track("Night Ferry", "Hana Oyama", 180_000, "a");
        assert!(score("hana oyama", &t) > 0.0);
        assert!(score("hana oyama night ferry", &t) > 0.0);
    }

    #[test]
    fn unrelated_queries_score_zero_and_are_dropped() {
        let t = track("Night Ferry", "Hana Oyama", 180_000, "a");
        assert_eq!(score("accordion", &t), 0.0);
        assert!(rank("accordion", vec![t]).is_empty());
    }

    #[test]
    fn the_same_recording_from_two_providers_appears_once() {
        let out = rank(
            "night ferry",
            vec![
                track("Night Ferry", "Hana Oyama", 181_000, "innertube"),
                track("night ferry", "hana oyama", 182_000, "jiosaavn"),
            ],
        );
        assert_eq!(out.len(), 1);
        assert_eq!(out[0].provider, "innertube", "first provider wins a tie");
    }

    #[test]
    fn different_songs_are_not_deduped() {
        let out = rank(
            "ferry",
            vec![
                track("Night Ferry", "Hana Oyama", 181_000, "a"),
                track("Ferry Lights", "Mera Low", 240_000, "a"),
            ],
        );
        assert_eq!(out.len(), 2);
    }

    #[test]
    fn downloaded_copies_rank_first() {
        let mut local = track("Night Ferry", "Hana Oyama", 181_000, "local");
        local.local_path = Some("/music/night-ferry.opus".into());
        let remote = track("Night Ferry", "Hana Oyama", 600_000, "innertube");
        assert!(score("night ferry", &local) > score("night ferry", &remote));
    }

    #[test]
    fn empty_query_matches_nothing() {
        let t = track("Night Ferry", "Hana Oyama", 180_000, "a");
        assert_eq!(score("", &t), 0.0);
        assert_eq!(score("   ", &t), 0.0);
    }
}
