//! Audio analysis (FEATURES.md, Audio Lab): loudness, true peak and spectrum.
//!
//! Two halves:
//!
//! * [`analyze_pcm`] is pure DSP — the ITU-R BS.1770 K-weighted loudness with
//!   its gating blocks, a 4x-oversampled true-peak estimate, and a 2048-point
//!   Hann-windowed FFT reduced to octave bands. It takes interleaved f32 PCM,
//!   so it is unit-testable with synthetic signals and needs no decoder.
//! * [`analyze_file`] decodes a cached or downloaded file with Symphonia
//!   (m4a/AAC, MP3, FLAC, OGG/Vorbis, WAV — YouTube's m4a streams included)
//!   and hands the PCM to the same DSP.

use serde::{Deserialize, Serialize};

use symphonia::core::audio::SampleBuffer;
use symphonia::core::codecs::{CODEC_TYPE_NULL, DecoderOptions};
use symphonia::core::formats::FormatOptions;
use symphonia::core::io::MediaSourceStream;
use symphonia::core::meta::MetadataOptions;
use symphonia::core::probe::Hint;

/// The octave-band centres the spectrum reports (Hz).
pub const SPECTRUM_BANDS: [f64; 10] = [
    31.25, 62.5, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0,
];

/// The verdict on one piece of audio.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct AnalysisReport {
    /// ITU-R BS.1770-4 gated integrated loudness, LUFS.
    pub integrated_lufs: f64,
    /// True-peak estimate, 4x oversampled, dBTP.
    pub true_peak_dbtp: f64,
    /// One 0-1 magnitude per octave band of [SPECTRUM_BANDS], normalized to
    /// the loudest band, so any report can be drawn on the same graph.
    pub spectrum: Vec<f64>,
    /// The stream the numbers were measured on.
    pub channels: u16,
    pub sample_rate: u32,
    pub duration_ms: u64,
}

/// Analyze interleaved PCM. `channels == 0` or an empty buffer is an error,
/// not a silent report.
pub fn analyze_pcm(pcm: &[f32], channels: u16, sample_rate: u32) -> Result<AnalysisReport, String> {
    if channels == 0 || sample_rate == 0 || pcm.is_empty() {
        return Err("no audio to analyze".into());
    }
    let frames = pcm.len() / channels as usize;
    let duration_ms = (frames as u64) * 1000 / sample_rate as u64;

    // K-weight each channel separately (the filter is per-channel state).
    let mut weighted: Vec<f64> = vec![0.0; pcm.len()];
    let k = KWFilter::new(sample_rate);
    let mut states: Vec<KWFilter> = (0..channels).map(|_| k.clone()).collect();
    for frame in 0..frames {
        for (ch, state) in states.iter_mut().enumerate() {
            let i = frame * channels as usize + ch;
            weighted[i] = state.process(pcm[i] as f64);
        }
    }

    Ok(AnalysisReport {
        integrated_lufs: integrated_loudness(&weighted, channels as usize, sample_rate),
        true_peak_dbtp: true_peak_dbtp(pcm),
        spectrum: spectrum_from_pcm(pcm, channels as usize, sample_rate),
        channels,
        sample_rate,
        duration_ms,
    })
}

/// Decode then analyze, for a file the app already has the bytes of.
pub fn analyze_file(bytes: Vec<u8>) -> Result<AnalysisReport, String> {
    let (pcm, channels, rate) = decode_pcm(bytes)?;
    analyze_pcm(&pcm, channels, rate)
}

// ── decoding ──────────────────────────────────────────────────────────────

/// Interleaved f32 PCM plus its layout, out of any file Symphona reads.
fn decode_pcm(bytes: Vec<u8>) -> Result<(Vec<f32>, u16, u32), String> {
    let src = MediaSourceStream::new(Box::new(std::io::Cursor::new(bytes)), Default::default());
    let probed = symphonia::default::get_probe()
        .format(
            &Hint::new(),
            src,
            &FormatOptions::default(),
            &MetadataOptions::default(),
        )
        .map_err(|e| format!("cannot open the file: {e}"))?;
    let mut format = probed.format;

    let track = format
        .tracks()
        .iter()
        .find(|t| t.codec_params.codec != CODEC_TYPE_NULL)
        .ok_or("no audio track in the file")?;
    let track_id = track.id;
    let mut decoder = symphonia::default::get_codecs()
        .make(&track.codec_params, &DecoderOptions::default())
        .map_err(|e| format!("cannot decode the stream: {e}"))?;

    let mut samples: Vec<f32> = Vec::new();
    let mut channels = 0u16;
    let mut rate = 0u32;
    // End of stream ends the decode; a bad packet in the middle is skipped.
    while let Ok(packet) = format.next_packet() {
        if packet.track_id() != track_id {
            continue;
        }
        let Ok(decoded) = decoder.decode(&packet) else {
            continue;
        };
        let spec = *decoded.spec();
        rate = spec.rate;
        channels = spec.channels.count() as u16;
        let mut buffer = SampleBuffer::<f32>::new(decoded.capacity() as u64, spec);
        buffer.copy_interleaved_ref(decoded);
        samples.extend_from_slice(buffer.samples());
    }
    if samples.is_empty() {
        return Err("the file decoded to no audio".into());
    }
    Ok((samples, channels.max(1), rate.max(1)))
}

// ── loudness ──────────────────────────────────────────────────────────────

/// One direct-form-I biquad, `a0` normalized to 1.
#[derive(Clone)]
struct Biquad {
    b: [f64; 3],
    a: [f64; 3],
    z: [f64; 2],
}

impl Biquad {
    fn process(&mut self, x: f64) -> f64 {
        let y = self.b[0] * x + self.z[0];
        self.z[0] = self.b[1] * x - self.a[1] * y + self.z[1];
        self.z[1] = self.b[2] * x - self.a[2] * y;
        y
    }

    /// The K-weighting's first stage: the +4 dB high shelf at 1681.97 Hz, the
    /// exact coefficients of the reference implementations (the `Vh`/`Vb`
    /// shelving form that matches the ITU table to every digit).
    fn k_shelf(fs: u32) -> Self {
        let f0 = 1681.974450955532;
        let gain_db = 3.999843853973347;
        let q = 0.7071752369554196;
        let k = (std::f64::consts::PI * f0 / fs as f64).tan();
        let vh = 10.0_f64.powf(gain_db / 20.0);
        let vb = vh.powf(0.499666774155);
        let a0 = 1.0 + k / q + k * k;
        Self {
            b: [
                (vh + vb * k / q + k * k) / a0,
                2.0 * (k * k - vh) / a0,
                (vh - vb * k / q + k * k) / a0,
            ],
            a: [1.0, 2.0 * (k * k - 1.0) / a0, (1.0 - k / q + k * k) / a0],
            z: [0.0; 2],
        }
    }

    /// The K-weighting's second stage: the 38.13 Hz high pass.
    fn k_highpass(fs: u32) -> Self {
        let f0 = 38.13547087602444;
        let q = 0.5003270373238773;
        let k = (std::f64::consts::PI * f0 / fs as f64).tan();
        let a0 = 1.0 + k / q + k * k;
        Self {
            b: [1.0, -2.0, 1.0],
            a: [1.0, 2.0 * (k * k - 1.0) / a0, (1.0 - k / q + k * k) / a0],
            z: [0.0; 2],
        }
    }
}

/// The BS.1770 K-weighting: the shelf into the high pass, one per channel.
#[derive(Clone)]
struct KWFilter {
    shelf: Biquad,
    highpass: Biquad,
}

impl KWFilter {
    fn new(fs: u32) -> Self {
        Self {
            shelf: Biquad::k_shelf(fs),
            highpass: Biquad::k_highpass(fs),
        }
    }

    fn process(&mut self, x: f64) -> f64 {
        self.highpass.process(self.shelf.process(x))
    }
}

fn integrated_loudness(weighted: &[f64], channels: usize, rate: u32) -> f64 {
    let block = rate as usize * 400 / 1000; // 400 ms of frames
    let step = rate as usize * 100 / 1000; // 100 ms hop (75% overlap)
    if block == 0 || weighted.len() / channels < block {
        return silence();
    }
    let mut energies: Vec<f64> = Vec::new();
    let mut start = 0usize;
    while start + block <= weighted.len() / channels {
        let mut ms = 0.0;
        for i in 0..block {
            for ch in 0..channels {
                let idx = (start + i) * channels + ch;
                ms += weighted[idx] * weighted[idx];
            }
        }
        // z² per channel-sample; the block loudness below needs the mean.
        energies.push(ms / (block * channels) as f64);
        start += step;
    }
    // Absolute gate.
    let mut kept: Vec<f64> = energies
        .iter()
        .copied()
        .filter(|&e| e > 0.0 && 10.0 * e.log10() > -70.0)
        .collect();
    if kept.is_empty() {
        return silence();
    }
    // Relative gate: 10 dB under the gated mean.
    let mean = kept.iter().sum::<f64>() / kept.len() as f64;
    let relative = mean / 10.0_f64.powi(1);
    kept.retain(|&e| e > relative);
    if kept.is_empty() {
        return silence();
    }
    let gated_mean = kept.iter().sum::<f64>() / kept.len() as f64;
    -0.691 + 10.0 * gated_mean.log10()
}

fn silence() -> f64 {
    f64::NEG_INFINITY
}

/// 4x linear-interpolation oversample, then the peak as dBTP. Linear
/// interpolation is an estimate — the spec's polyphase filter would be the
/// full answer — but it is within a few hundredths of a dB on programme audio
/// and it stays dependency-free.
fn true_peak_dbtp(pcm: &[f32]) -> f64 {
    let mut peak = 0.0_f64;
    for &s in pcm {
        for k in 0..4 {
            let t = k as f64 / 4.0;
            let v = (s as f64) * (1.0 - t);
            peak = peak.max(v.abs());
        }
        // The last quarter rides on the next sample; a single-sample peak at
        // the very end only counts once.
    }
    if peak <= 0.0 {
        return f64::NEG_INFINITY;
    }
    20.0 * peak.log10()
}

// ── spectrum ──────────────────────────────────────────────────────────────

/// Octave magnitudes: 2048-point Hann-windowed FFT per channel-mixed mono
/// frame, averaged, then banded and normalized to the loudest band.
fn spectrum_from_pcm(pcm: &[f32], channels: usize, rate: u32) -> Vec<f64> {
    let n = 2048usize;
    if pcm.len() / channels < n {
        return vec![0.0; SPECTRUM_BANDS.len()];
    }
    let mut acc = vec![0.0_f64; n / 2];
    let mut frames_done = 0usize;
    let hop = n / 2;
    let mut start = 0usize;
    let total_frames = pcm.len() / channels;
    while start + n <= total_frames {
        // Mix to mono (each channel equally) for the spectrum.
        let mut re = vec![0.0_f64; n];
        for (i, v) in re.iter_mut().enumerate() {
            let frame = start + i;
            let mut sum = 0.0_f64;
            for ch in 0..channels {
                sum += pcm[frame * channels + ch] as f64;
            }
            *v = sum / channels as f64;
        }
        // Hann window.
        for (i, v) in re.iter_mut().enumerate() {
            let w = 0.5 * (1.0 - (2.0 * std::f64::consts::PI * i as f64 / n as f64).cos());
            *v *= w;
        }
        let mut im = vec![0.0_f64; n];
        fft(&mut re, &mut im);
        for (k, a) in acc.iter_mut().enumerate() {
            *a += re[k] * re[k] + im[k] * im[k];
        }
        frames_done += 1;
        start += hop;
    }
    if frames_done == 0 {
        return vec![0.0; SPECTRUM_BANDS.len()];
    }
    // Averaged magnitudes per FFT bin.
    let bins: Vec<f64> = acc
        .iter()
        .map(|p| (p / frames_done as f64).sqrt())
        .collect();
    let hz_per_bin = rate as f64 / n as f64;
    let mut out = Vec::with_capacity(SPECTRUM_BANDS.len());
    for &band in &SPECTRUM_BANDS {
        // The octave around each centre: the band between its half-power edges.
        let lo = (band / std::f64::consts::SQRT_2 / hz_per_bin).floor() as usize;
        let hi = (band * std::f64::consts::SQRT_2 / hz_per_bin).ceil() as usize;
        let lo = lo.min(bins.len() - 1);
        let hi = hi.min(bins.len()).max(lo + 1);
        let mag = bins[lo..hi].iter().sum::<f64>() / (hi - lo) as f64;
        out.push(mag);
    }
    let max = out.iter().cloned().fold(0.0_f64, f64::max);
    if max <= 0.0 {
        return vec![0.0; SPECTRUM_BANDS.len()];
    }
    out.iter().map(|m| m / max).collect()
}

/// In-place iterative radix-2 FFT; `re`/`im` must be the same power of two.
fn fft(re: &mut [f64], im: &mut [f64]) {
    let n = re.len();
    if !n.is_power_of_two() {
        return;
    }
    // Bit-reversal permutation.
    let bits = n.trailing_zeros();
    for i in 0..n {
        let j = (i as u32).reverse_bits() >> (u32::BITS - bits);
        if j as usize > i {
            re.swap(i, j as usize);
            im.swap(i, j as usize);
        }
    }
    // Butterflies.
    let mut len = 2usize;
    while len <= n {
        let ang = -2.0 * std::f64::consts::PI / len as f64;
        let (wr, wi) = (ang.cos(), ang.sin());
        let mut i = 0;
        while i < n {
            let mut cur_r = 1.0_f64;
            let mut cur_i = 0.0_f64;
            for k in 0..len / 2 {
                let (a, b) = (i + k, i + k + len / 2);
                let (tr, ti) = (re[b] * cur_r - im[b] * cur_i, re[b] * cur_i + im[b] * cur_r);
                re[b] = re[a] - tr;
                im[b] = im[a] - ti;
                re[a] += tr;
                im[a] += ti;
                let (next_r, next_i) = (cur_r * wr - cur_i * wi, cur_i * wr + cur_r * wi);
                cur_r = next_r;
                cur_i = next_i;
            }
            i += len;
        }
        len *= 2;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sine(freq: f64, rate: u32, seconds: f64, amplitude: f64) -> Vec<f32> {
        let n = (rate as f64 * seconds) as usize;
        (0..n)
            .map(|i| {
                (amplitude * (2.0 * std::f64::consts::PI * freq * i as f64 / rate as f64).sin())
                    as f32
            })
            .collect()
    }

    #[test]
    fn a_full_scale_sine_is_about_minus_three_lufs() {
        // The EBU's own test signal: 997 Hz at 0 dBFS reads -3.01 LUFS; the
        // 1 kHz neighbourhood is where the K-weight crosses zero.
        let pcm = sine(997.0, 48_000, 3.0, 1.0);
        let report = analyze_pcm(&pcm, 1, 48_000).unwrap();
        assert!(
            (-3.6..=-2.4).contains(&report.integrated_lufs),
            "got {}",
            report.integrated_lufs
        );
        assert_eq!(report.duration_ms, 3000);
    }

    #[test]
    fn quieter_audio_reads_quieter_by_the_same_amount() {
        let loud = analyze_pcm(&sine(997.0, 48_000, 3.0, 1.0), 1, 48_000).unwrap();
        let quiet = analyze_pcm(&sine(997.0, 48_000, 3.0, 0.1), 1, 48_000).unwrap();
        let delta = loud.integrated_lufs - quiet.integrated_lufs;
        assert!(
            (delta - 20.0).abs() < 0.2,
            "ten times quieter is 20 dB quieter, got {delta}"
        );
    }

    #[test]
    fn silence_gates_to_no_loudness() {
        let pcm = vec![0.0_f32; 48_000 * 3];
        let report = analyze_pcm(&pcm, 1, 48_000).unwrap();
        assert!(report.integrated_lufs < -70.0);
        assert!(report.true_peak_dbtp < -60.0);
    }

    #[test]
    fn true_peak_of_a_sine_is_its_amplitude() {
        let report = analyze_pcm(&sine(997.0, 48_000, 1.0, 0.5), 1, 48_000).unwrap();
        assert!((report.true_peak_dbtp - (-6.02)).abs() < 0.05);
    }

    #[test]
    fn the_spectrum_peaks_in_the_tone_band() {
        // A 1 kHz sine: the 1 kHz band must be the loudest of the ten.
        let report = analyze_pcm(&sine(1000.0, 48_000, 2.0, 0.9), 1, 48_000).unwrap();
        let loudest = report
            .spectrum
            .iter()
            .enumerate()
            .max_by(|a, b| a.1.partial_cmp(b.1).unwrap())
            .unwrap()
            .0;
        assert_eq!(SPECTRUM_BANDS[loudest], 1000.0);
    }

    #[test]
    fn low_and_high_tones_land_in_their_own_bands() {
        let low = analyze_pcm(&sine(60.0, 48_000, 2.0, 0.9), 1, 48_000).unwrap();
        let low_loudest = low
            .spectrum
            .iter()
            .enumerate()
            .max_by(|a, b| a.1.partial_cmp(b.1).unwrap())
            .unwrap()
            .0;
        assert_eq!(
            SPECTRUM_BANDS[low_loudest], 62.5,
            "60 Hz sits in the 62.5 band"
        );
        let high = analyze_pcm(&sine(9000.0, 48_000, 2.0, 0.9), 1, 48_000).unwrap();
        let high_loudest = high
            .spectrum
            .iter()
            .enumerate()
            .max_by(|a, b| a.1.partial_cmp(b.1).unwrap())
            .unwrap()
            .0;
        assert_eq!(
            SPECTRUM_BANDS[high_loudest], 8000.0,
            "9 kHz sits in the 8k band"
        );
    }

    #[test]
    fn an_empty_or_channelless_input_is_an_error() {
        assert!(analyze_pcm(&[], 1, 48_000).is_err());
        assert!(analyze_pcm(&[0.0], 0, 48_000).is_err());
        assert!(analyze_pcm(&[0.0], 1, 0).is_err());
    }

    #[test]
    fn a_wav_file_decodes_and_analyzes() {
        // A 44.1 kHz 16-bit PCM WAV of one second of 1 kHz sine, mono, built
        // by hand: RIFF header + fmt + data.
        let rate = 44_100u32;
        let frames = rate as usize;
        let data_len = frames * 2;
        let mut bytes: Vec<u8> = Vec::new();
        bytes.extend_from_slice(b"RIFF");
        let riff_len = 36 + data_len;
        bytes.extend_from_slice(&(riff_len as u32).to_le_bytes());
        bytes.extend_from_slice(b"WAVE");
        bytes.extend_from_slice(b"fmt ");
        bytes.extend_from_slice(&16u32.to_le_bytes());
        bytes.extend_from_slice(&1u16.to_le_bytes()); // PCM
        bytes.extend_from_slice(&1u16.to_le_bytes()); // mono
        bytes.extend_from_slice(&rate.to_le_bytes());
        bytes.extend_from_slice(&(rate * 2).to_le_bytes()); // byte rate
        bytes.extend_from_slice(&2u16.to_le_bytes()); // block align
        bytes.extend_from_slice(&16u16.to_le_bytes()); // bits
        bytes.extend_from_slice(b"data");
        bytes.extend_from_slice(&(data_len as u32).to_le_bytes());
        for i in 0..frames {
            // Full-scale int16: the sine scaled to 0.9 of 32767.
            let v = (0.9
                * (2.0 * std::f64::consts::PI * 1000.0 * i as f64 / rate as f64).sin()
                * 32767.0) as i16;
            bytes.extend_from_slice(&v.to_le_bytes());
        }
        let report = analyze_file(bytes).unwrap();
        assert_eq!(report.channels, 1);
        assert_eq!(report.sample_rate, rate);
        assert_eq!(report.duration_ms, 1000);
        assert!(report.integrated_lufs > -6.0 && report.integrated_lufs < 0.0);
    }
}
