//! Stream resolution and chunk planning.
//!
//! Picking a format is a real decision: the cheapest audio that meets the
//! user's quality setting, preferring Opus/WebM, and respecting a metered
//! connection. Chunk planning mirrors sora-private's ChunkedStreamDataSource —
//! fetch a bounded window ahead instead of the whole file, so a 60-minute set
//! does not sit in RAM.

use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct AudioFormat {
    pub itag: u32,
    pub mime: String,
    pub bitrate_bps: u32,
    pub content_length: Option<u64>,
    pub url: Option<String>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum Quality {
    /// Smallest that is still listenable; what metered connections get.
    Low,
    Normal,
    High,
}

impl Quality {
    /// Ceiling in bits per second.
    fn ceiling(&self) -> u32 {
        match self {
            Quality::Low => 64_000,
            Quality::Normal => 160_000,
            Quality::High => u32::MAX,
        }
    }
}

/// Choose the format to play. Audio-only, within the quality ceiling, highest
/// bitrate that fits; Opus wins ties over AAC at equal bitrate.
pub fn select_format(formats: &[AudioFormat], quality: Quality) -> Option<&AudioFormat> {
    let audio: Vec<&AudioFormat> = formats
        .iter()
        .filter(|f| f.mime.starts_with("audio/") && f.url.is_some())
        .collect();
    if audio.is_empty() {
        return None;
    }
    let ceiling = quality.ceiling();
    let within: Vec<&&AudioFormat> = audio.iter().filter(|f| f.bitrate_bps <= ceiling).collect();

    // Nothing within the ceiling: take the smallest available rather than nothing.
    let pool: Vec<&&AudioFormat> = if within.is_empty() {
        let min = audio.iter().map(|f| f.bitrate_bps).min().unwrap();
        audio.iter().filter(|f| f.bitrate_bps == min).collect()
    } else {
        within
    };

    pool.into_iter()
        .max_by(|a, b| {
            a.bitrate_bps
                .cmp(&b.bitrate_bps)
                .then(opus_rank(a).cmp(&opus_rank(b)))
        })
        .copied()
}

fn opus_rank(f: &AudioFormat) -> u8 {
    if f.mime.contains("opus") {
        2
    } else if f.mime.contains("mp4a") {
        1
    } else {
        0
    }
}

/// A byte range to fetch.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Chunk {
    pub start: u64,
    /// Inclusive, as HTTP Range wants it.
    pub end: u64,
}

impl Chunk {
    pub fn len(&self) -> u64 {
        self.end - self.start + 1
    }

    /// A chunk is inclusive on both ends, so it always holds at least one byte.
    pub fn is_empty(&self) -> bool {
        self.end < self.start
    }

    pub fn header(&self) -> String {
        format!("bytes={}-{}", self.start, self.end)
    }
}

/// Plan the reads for a seek to `from`, fetching at most `window` bytes ahead
/// in `chunk_size` pieces. Bounded on purpose: this is what keeps memory flat
/// whatever the track length.
pub fn plan_chunks(total: u64, from: u64, chunk_size: u64, window: u64) -> Vec<Chunk> {
    if total == 0 || from >= total || chunk_size == 0 {
        return Vec::new();
    }
    let last = (from + window).min(total) - 1;
    let mut out = Vec::new();
    let mut start = from;
    while start <= last {
        let end = (start + chunk_size - 1).min(last);
        out.push(Chunk { start, end });
        start = end + 1;
    }
    out
}

/// How much to buffer ahead, in milliseconds. Short on a metered connection,
/// longer when the screen is off and the app wants fewer wakeups.
pub fn buffer_target_ms(metered: bool, screen_off: bool) -> u64 {
    match (metered, screen_off) {
        (true, _) => 15_000,
        (false, true) => 120_000,
        (false, false) => 50_000,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn f(itag: u32, mime: &str, bitrate: u32) -> AudioFormat {
        AudioFormat {
            itag,
            mime: mime.into(),
            bitrate_bps: bitrate,
            content_length: Some(5_000_000),
            url: Some("https://stream".into()),
        }
    }

    #[test]
    fn high_quality_takes_the_best_audio_stream() {
        let formats = vec![
            f(249, "audio/webm; codecs=opus", 50_000),
            f(251, "audio/webm; codecs=opus", 160_000),
            f(140, "audio/mp4; codecs=mp4a.40.2", 128_000),
        ];
        assert_eq!(select_format(&formats, Quality::High).unwrap().itag, 251);
    }

    #[test]
    fn low_quality_stays_under_its_ceiling() {
        let formats = vec![
            f(249, "audio/webm; codecs=opus", 50_000),
            f(251, "audio/webm; codecs=opus", 160_000),
        ];
        assert_eq!(select_format(&formats, Quality::Low).unwrap().itag, 249);
    }

    #[test]
    fn opus_wins_a_tie_against_aac() {
        let formats = vec![
            f(140, "audio/mp4; codecs=mp4a.40.2", 128_000),
            f(251, "audio/webm; codecs=opus", 128_000),
        ];
        assert_eq!(select_format(&formats, Quality::High).unwrap().itag, 251);
    }

    #[test]
    fn video_only_formats_are_never_played() {
        let formats = vec![f(137, "video/mp4; codecs=avc1", 2_000_000)];
        assert!(select_format(&formats, Quality::High).is_none());
    }

    #[test]
    fn a_format_without_a_url_is_unusable() {
        let mut only = f(251, "audio/webm; codecs=opus", 160_000);
        only.url = None;
        assert!(select_format(&[only], Quality::High).is_none());
    }

    #[test]
    fn when_everything_exceeds_the_ceiling_the_smallest_is_used() {
        let formats = vec![
            f(251, "audio/webm; codecs=opus", 160_000),
            f(141, "audio/mp4; codecs=mp4a.40.2", 256_000),
        ];
        assert_eq!(
            select_format(&formats, Quality::Low).unwrap().itag,
            251,
            "plays something rather than refusing"
        );
    }

    #[test]
    fn chunks_cover_the_window_without_gaps_or_overlap() {
        let chunks = plan_chunks(1_000_000, 0, 256_000, 600_000);
        assert_eq!(chunks.len(), 3);
        assert_eq!(
            chunks[0],
            Chunk {
                start: 0,
                end: 255_999
            }
        );
        assert_eq!(chunks[1].start, 256_000);
        assert_eq!(chunks.last().unwrap().end, 599_999);
        let covered: u64 = chunks.iter().map(|c| c.len()).sum();
        assert_eq!(covered, 600_000);
    }

    #[test]
    fn the_window_is_clamped_to_the_end_of_the_file() {
        let chunks = plan_chunks(300_000, 200_000, 256_000, 600_000);
        assert_eq!(chunks.len(), 1);
        assert_eq!(
            chunks[0],
            Chunk {
                start: 200_000,
                end: 299_999
            }
        );
        assert_eq!(chunks[0].header(), "bytes=200000-299999");
    }

    #[test]
    fn seeking_past_the_end_plans_nothing() {
        assert!(plan_chunks(1000, 1000, 256, 600).is_empty());
        assert!(plan_chunks(0, 0, 256, 600).is_empty());
    }

    #[test]
    fn metered_connections_buffer_less_and_idle_screens_buffer_more() {
        assert!(buffer_target_ms(true, false) < buffer_target_ms(false, false));
        assert!(buffer_target_ms(false, true) > buffer_target_ms(false, false));
    }
}
