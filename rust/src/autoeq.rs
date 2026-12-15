//! AutoEq preset parsing (FEATURES.md, "AutoEq presets").
//!
//! AutoEq's results ship two things per headphone: a parametric EQ block and
//! a `Graphic EQ` row of fixed-frequency gains. The graphic row maps onto a
//! conventional 10-band equalizer directly — every band takes the gain of the
//! nearest fixed frequency — so the parser here reads the `Graphic EQ` row and
//! reduces it to the ISO 10-band set. AutoEq output stays AutoEq's; nothing
//! is bundled with the app.

use serde::{Deserialize, Serialize};

/// One band: the ISO centre and the AutoEq gain for it.
#[derive(Debug, Clone, Copy, PartialEq, Serialize, Deserialize)]
pub struct EqBand {
    pub frequency_hz: f64,
    pub gain_db: f64,
}

/// The 10-band ISO centres a common graphic equalizer exposes.
pub const ISO_BANDS: [f64; 10] = [
    31.25, 62.5, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0,
];

/// Parse AutoEq's `Graphic EQ` line: `Graphic EQ,31 Hz,2.1,63 Hz,-0.5,…` —
/// alternating frequency and gain pairs, both bare numbers with units. Returns
/// the gain nearest to each ISO band.
pub fn parse_graphic_eq(line: &str) -> Vec<EqBand> {
    let mut pairs: Vec<(f64, f64)> = Vec::new();
    let mut fields = line.split(',').skip(1).map(str::trim);
    while let (Some(freq), Some(gain)) = (fields.next(), fields.next()) {
        let f = parse_freq(freq);
        let g = parse_gain(gain);
        if let (Some(f), Some(g)) = (f, g) {
            pairs.push((f, g));
        }
    }
    ISO_BANDS
        .iter()
        .map(|&band| {
            // The gain whose frequency sits inside (or nearest) the band's
            // octave; a band with no pair within an octave stays at zero.
            let within: Vec<&(f64, f64)> = pairs
                .iter()
                .filter(|(f, _)| (f / band >= 0.5) && (f / band <= 2.0))
                .collect();
            let gain = within
                .iter()
                .min_by(|(f, _), (f2, _)| {
                    (band - *f)
                        .abs()
                        .partial_cmp(&(band - *f2).abs())
                        .expect("frequencies are finite")
                })
                .map(|(_, g)| *g);
            EqBand {
                frequency_hz: band,
                gain_db: gain.unwrap_or(0.0),
            }
        })
        .collect()
}

/// `31 Hz`, `1.2 kHz` or a bare number.
fn parse_freq(s: &str) -> Option<f64> {
    let s = s.trim().to_lowercase();
    let (number, mult) = if let Some(stripped) = s.strip_suffix("khz") {
        (stripped, 1000.0)
    } else if let Some(stripped) = s.strip_suffix("hz") {
        (stripped, 1.0)
    } else {
        (s.as_str(), 1.0)
    };
    number.trim().parse::<f64>().ok().map(|n| n * mult)
}

/// `2.1 dB`, `-0.5`, `2.1dB` — the sign belongs to the number, the unit and
/// its leading space do not.
fn parse_gain(s: &str) -> Option<f64> {
    let t = s.trim();
    let bare = if t.len() >= 2 && t[t.len() - 2..].eq_ignore_ascii_case("db") {
        t[..t.len() - 2].trim()
    } else {
        t
    };
    bare.parse::<f64>().ok()
}

/// Which ISO band a frequency falls to (the log-centre distance, the way a
/// graphic EQ's bands divide the spectrum).
#[cfg(test)]
fn nearest_band(freq: f64) -> f64 {
    ISO_BANDS
        .iter()
        .copied()
        .min_by(|a, b| {
            (freq / a)
                .ln()
                .abs()
                .partial_cmp(&(freq / b).ln().abs())
                .expect("finite")
        })
        .unwrap_or(0.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    const GRAPHIC: &str = "Graphic EQ,25 Hz,1.0,31 Hz,2.1,40 Hz,1.5,63 Hz,-0.5,100 Hz,-1.2,160 Hz,-2.0,250 Hz,-0.3,400 Hz,0.4,630 Hz,0.9,1000 Hz,0.5,1600 Hz,-0.8,2500 Hz,-1.5,4000 Hz,-2.2,6300 Hz,-1.0,10000 Hz,2.5,16000 Hz,4.0";

    #[test]
    fn the_graphic_row_reduces_to_ten_iso_bands() {
        let bands = parse_graphic_eq(GRAPHIC);
        assert_eq!(bands.len(), 10);
        assert_eq!(bands[0].frequency_hz, 31.25);
        // The 31 Hz pair (2.1 dB) wins the 31.25 band over the 25 Hz pair.
        assert!((bands[0].gain_db - 2.1).abs() < 1e-9);
        // 1000 Hz maps exactly.
        assert!((bands[5].gain_db - 0.5).abs() < 1e-9);
        // 16000 Hz maps exactly.
        assert!((bands[9].gain_db - 4.0).abs() < 1e-9);
    }

    #[test]
    fn units_parse_with_and_without_suffixes() {
        assert_eq!(parse_freq("31 Hz"), Some(31.0));
        assert_eq!(parse_freq("1.2 kHz"), Some(1200.0));
        assert_eq!(parse_gain("2.1 dB"), Some(2.1));
        assert_eq!(parse_gain("-0.5"), Some(-0.5));
        assert_eq!(parse_gain(""), None);
    }

    #[test]
    fn a_malformed_row_yields_zero_gains_not_a_crash() {
        let bands = parse_graphic_eq("Graphic EQ,garbage,more garbage,31 Hz,1.0");
        assert_eq!(bands.len(), 10);
        assert_eq!(bands[0].gain_db, 1.0, "the one valid pair still lands");
        assert!(bands[1..].iter().all(|b| b.gain_db == 0.0));
    }

    #[test]
    fn nearest_band_splits_log_space() {
        assert_eq!(nearest_band(1400.0), 1000.0);
        assert_eq!(nearest_band(1700.0), 2000.0);
    }
}
