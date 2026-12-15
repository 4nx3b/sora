//! Container remux (FEATURES.md, "Opus/FLAC remux").
//!
//! Pure byte work, which is why it lives here and not behind a native plugin:
//!
//! * [`remux_webm_to_ogg`]: a YouTube WebM carries Opus packets that the
//!   platform players accept but many general ones do not. The Opus track's
//!   packets are re-packaged into an Ogg stream — the OpusHead carried in the
//!   WebM codec-private field becomes the first page verbatim, the granule
//!   positions come from each packet's own TOC timing, and the tags ride the
//!   OpusTags page.
//! * [`extract_flac_from_mp4`]: FLAC-in-MP4 unpacked to a bare FLAC file: the
//!   `dfLa` specific box holds the STREAMINFO, the sample table
//!   (stsz/stsc/stco) lists the frames, and the two are re-assembled with a
//!   bare `fLaC` marker in front.

use crate::tags::VorbisComment;

// ── EBML reading ──────────────────────────────────────────────────────────

/// Read an EBML element *id*: the length is the count of leading zero bits of
/// the first byte, and the marker bit stays part of the value.
fn read_id(bytes: &[u8], at: &mut usize) -> Option<u64> {
    let first = *bytes.get(*at)?;
    if first == 0 {
        return None; // the reserved 8-byte form; never appears in these files.
    }
    let len = first.leading_zeros() as usize + 1;
    if *at + len > bytes.len() {
        return None;
    }
    let mut value: u64 = 0;
    for i in 0..len {
        value = (value << 8) | bytes[*at + i] as u64;
    }
    *at += len;
    Some(value)
}

/// Read an EBML *size*: the length is the count of leading one bits, and the
/// marker bits are stripped from the value.
fn read_size(bytes: &[u8], at: &mut usize) -> Option<u64> {
    let first = *bytes.get(*at)?;
    let len = first.leading_ones() as usize + 1;
    if len > 8 {
        return None;
    }
    let mut value = (first & (0xFF >> (len - 1))) as u64;
    for i in 1..len {
        value = (value << 8) | *bytes.get(*at + i)? as u64;
    }
    *at += len;
    Some(value)
}

/// One Matroska element: id, payload extent.
#[derive(Debug, Clone, Copy)]
struct EbmlElement {
    id: u64,
    payload_start: usize,
    payload_len: usize,
}

fn read_element(bytes: &[u8], at: &mut usize) -> Option<EbmlElement> {
    let id = read_id(bytes, at)?;
    let raw_size = read_size(bytes, at)?;
    // Unknown size (every value bit set) runs to the end of the buffer.
    let all_ones = matches!(raw_size, 0x7F | 0x3FFF | 0x1F_FFFF | 0x0FFF_FFFF);
    let payload_len = if all_ones {
        bytes.len() - *at
    } else if raw_size > bytes.len() as u64 - *at as u64 {
        return None;
    } else {
        raw_size as usize
    };
    let payload_start = *at;
    *at += payload_len;
    Some(EbmlElement {
        id,
        payload_start,
        payload_len,
    })
}

/// A block's track number: an id-style vint (marker bits included in the
/// stored byte) whose *value* is the marker masked off.
fn read_block_track(bytes: &[u8], at: &mut usize) -> Option<u64> {
    let before = *at;
    let raw = read_id(bytes, at)?;
    let mask = match *at - before {
        1 => 0x7F_u64,
        2 => 0x3F_FF,
        3 => 0x1F_FF_FF,
        4 => 0x0F_FF_FF_FF,
        _ => return None,
    };
    Some(raw & mask)
}

fn child_elements(bytes: &[u8], from: usize, to: usize) -> Vec<EbmlElement> {
    let mut out = Vec::new();
    let mut at = from;
    while at < to {
        match read_element(bytes, &mut at) {
            Some(e) if at <= to => out.push(e),
            _ => break,
        }
    }
    out
}

const ID_SEGMENT: u64 = 0x1854_8067;
const ID_TRACKS: u64 = 0x1654_AE6B;
const ID_TRACK_ENTRY: u64 = 0xAE;
const ID_TRACK_NUMBER: u64 = 0xD7;
const ID_TRACK_TYPE: u64 = 0x83;
const ID_CODEC_ID: u64 = 0x86;
const ID_CODEC_PRIVATE: u64 = 0x63A2;
const ID_CLUSTER: u64 = 0x1F43_B675;
/// Cluster timecode, read by the tests' builders.
#[cfg(test)]
const ID_CLUSTER_TIMECODE: u64 = 0xE7;
const ID_SIMPLE_BLOCK: u64 = 0xA3;
const ID_BLOCK: u64 = 0xA1;
const ID_BLOCK_GROUP: u64 = 0xA0;

fn uint_payload(bytes: &[u8], e: &EbmlElement) -> Option<u64> {
    let mut v: u64 = 0;
    let len = e.payload_len.min(8);
    for &b in bytes.get(e.payload_start..e.payload_start + len)? {
        v = (v << 8) | b as u64;
    }
    Some(v)
}

fn string_payload(bytes: &[u8], e: &EbmlElement) -> Option<String> {
    std::str::from_utf8(bytes.get(e.payload_start..e.payload_start + e.payload_len)?)
        .ok()
        .map(str::to_string)
}

/// The Opus track of a WebM: its number and its OpusHead codec-private bytes.
struct OpusTrack {
    number: u64,
    opus_head: Vec<u8>,
}

fn find_opus_track(bytes: &[u8]) -> Option<OpusTrack> {
    for segment in child_elements(bytes, 0, bytes.len())
        .into_iter()
        .filter(|e| e.id == ID_SEGMENT)
    {
        for tracks in child_elements(
            bytes,
            segment.payload_start,
            segment.payload_start + segment.payload_len,
        )
        .into_iter()
        .filter(|e| e.id == ID_TRACKS)
        {
            for entry in child_elements(
                bytes,
                tracks.payload_start,
                tracks.payload_start + tracks.payload_len,
            )
            .into_iter()
            .filter(|e| e.id == ID_TRACK_ENTRY)
            {
                let mut number: Option<u64> = None;
                let mut is_audio = false;
                let mut codec = None;
                let mut private = None;
                for c in child_elements(
                    bytes,
                    entry.payload_start,
                    entry.payload_start + entry.payload_len,
                ) {
                    match c.id {
                        ID_TRACK_NUMBER => number = uint_payload(bytes, &c),
                        ID_TRACK_TYPE => is_audio = uint_payload(bytes, &c) == Some(2),
                        ID_CODEC_ID => codec = string_payload(bytes, &c),
                        ID_CODEC_PRIVATE => {
                            private = bytes
                                .get(c.payload_start..c.payload_start + c.payload_len)
                                .map(<[u8]>::to_vec)
                        }
                        _ => {}
                    }
                }
                if codec.as_deref() == Some("A_OPUS") && is_audio {
                    let opus_head = private?;
                    if opus_head.len() >= 11 && &opus_head[..8] == b"OpusHead" {
                        return Some(OpusTrack {
                            number: number?,
                            opus_head,
                        });
                    }
                }
            }
        }
    }
    None
}

/// One Opus packet's sample count, from its TOC byte: the config sets the
/// frame duration, the count byte the number of frames.
fn opus_packet_samples(toc: u8) -> u64 {
    /// Frame durations by TOC config, microseconds: SILK 10/20/40/60 ms
    /// over three bandwidths, hybrid 10/20, then CELT 2.5/5/10/20 over four.
    const CONFIG_US: [u64; 32] = [
        10000, 20000, 40000, 60000, 10000, 20000, 40000, 60000, 10000, 20000, 40000, 60000, 10000,
        20000, 10000, 20000, 2500, 5000, 10000, 20000, 2500, 5000, 10000, 20000, 2500, 5000, 10000,
        20000, 2500, 5000, 10000, 20000,
    ];
    let config = (toc >> 3) & 0x1F;
    let frames = match toc & 0x03 {
        0 | 3 => 1,
        // Codes 1 and 2 both carry two frames.
        _ => 2,
    };
    CONFIG_US[config as usize] * frames * 48 / 1000
}

// ── Ogg page writing ───────────────────────────────────────────────────────

/// Ogg's CRC: polynomial 0x04c11db7, non-reflected, init 0, no xorout.
fn ogg_crc(data: &[u8]) -> u32 {
    let mut crc: u32 = 0;
    for &b in data {
        crc ^= (b as u32) << 24;
        for _ in 0..8 {
            crc = if crc & 0x8000_0000 != 0 {
                (crc << 1) ^ 0x04c1_1db7
            } else {
                crc << 1
            };
        }
    }
    crc
}

/// An Ogg stream writer: hands out pages with the bookkeeping kept straight.
struct OggStream {
    serial: u32,
    sequence: u32,
    granule: u64,
}

impl OggStream {
    fn new(serial: u32) -> Self {
        Self {
            serial,
            sequence: 0,
            granule: 0,
        }
    }

    fn page(&mut self, header_type: u8, packets: &[&[u8]], packet_samples: u64) -> Vec<u8> {
        self.granule += packet_samples;
        // Lacing: each packet's length in 255-byte chunks with a final value < 255.
        let mut lacing: Vec<u8> = Vec::new();
        for p in packets {
            let mut left = p.len();
            while left >= 255 {
                lacing.push(255);
                left -= 255;
            }
            lacing.push(left as u8);
        }
        let body: usize = packets.iter().map(|p| p.len()).sum();
        let mut page = Vec::with_capacity(28 + lacing.len() + body);
        page.extend_from_slice(b"OggS");
        page.push(0); // version
        page.push(header_type);
        page.extend_from_slice(&self.granule.to_le_bytes());
        page.extend_from_slice(&self.serial.to_le_bytes());
        page.extend_from_slice(&self.sequence.to_le_bytes());
        page.extend_from_slice(&0u32.to_le_bytes()); // CRC, patched below.
        page.push(lacing.len() as u8);
        page.extend_from_slice(&lacing);
        for p in packets {
            page.extend_from_slice(p);
        }
        let crc = ogg_crc(&page);
        page[22..26].copy_from_slice(&crc.to_le_bytes());
        self.sequence = self.sequence.wrapping_add(1);
        page
    }
}

/// Re-package a WebM's Opus track into an Ogg stream, with the given tags as
/// the OpusTags page.
pub fn remux_webm_to_ogg(webm: &[u8], tags: &VorbisComment) -> Result<Vec<u8>, String> {
    let track = find_opus_track(webm).ok_or("no Opus track in the WebM")?;
    let mut out: Vec<u8> = Vec::new();
    let mut ogg = OggStream::new(0x5352_4131); // "SRA1"

    // Page 1: the OpusHead exactly as the WebM carried it.
    let head = track.opus_head.clone();
    out.extend_from_slice(&ogg.page(0x02, &[head.as_slice()], 0));

    // Page 2: OpusTags with the export's tags.
    let opus_tags = tags.opus_tags_packet();
    out.extend_from_slice(&ogg.page(0x00, &[opus_tags.as_slice()], 0));

    let mut wrote = 0usize;
    for segment in child_elements(webm, 0, webm.len())
        .into_iter()
        .filter(|e| e.id == ID_SEGMENT)
    {
        for cluster in child_elements(
            webm,
            segment.payload_start,
            segment.payload_start + segment.payload_len,
        )
        .into_iter()
        .filter(|e| e.id == ID_CLUSTER)
        {
            for c in child_elements(
                webm,
                cluster.payload_start,
                cluster.payload_start + cluster.payload_len,
            ) {
                match c.id {
                    ID_SIMPLE_BLOCK | ID_BLOCK => {
                        // vint track number, int16 timecode, flags byte for
                        // SimpleBlock, then the frame payload.
                        let mut at = c.payload_start;
                        let Some(tn) = read_block_track(webm, &mut at) else {
                            continue;
                        };
                        if tn != track.number {
                            continue;
                        }
                        if at + 2 > webm.len() {
                            continue;
                        }
                        at += 2;
                        if c.id == ID_SIMPLE_BLOCK {
                            at += 1; // flags
                        }
                        let Some(frame) = webm.get(at..c.payload_start + c.payload_len) else {
                            continue;
                        };
                        if frame.is_empty() {
                            continue;
                        }
                        let samples = opus_packet_samples(frame[0]);
                        let frame = frame.to_vec();
                        out.extend_from_slice(&ogg.page(0x00, &[frame.as_slice()], samples));
                        wrote += 1;
                    }
                    ID_BLOCK_GROUP => {
                        for b in
                            child_elements(webm, c.payload_start, c.payload_start + c.payload_len)
                        {
                            if b.id != ID_BLOCK {
                                continue;
                            }
                            let mut at = b.payload_start;
                            let Some(tn) = read_block_track(webm, &mut at) else {
                                continue;
                            };
                            if tn != track.number || at + 2 > webm.len() {
                                continue;
                            }
                            at += 2;
                            let Some(frame) = webm.get(at..b.payload_start + b.payload_len) else {
                                continue;
                            };
                            if frame.is_empty() {
                                continue;
                            }
                            let samples = opus_packet_samples(frame[0]);
                            let frame = frame.to_vec();
                            out.extend_from_slice(&ogg.page(0x00, &[frame.as_slice()], samples));
                            wrote += 1;
                        }
                    }
                    _ => {}
                }
            }
        }
    }
    if wrote == 0 {
        return Err("the WebM carries no Opus packets".into());
    }
    // A final empty page with the EOS flag set.
    out.extend_from_slice(&ogg.page(0x04, &[], 0));
    Ok(out)
}

// ── MP4 boxes ─────────────────────────────────────────────────────────────

const ID_MOOV: &[u8] = b"moov";
const ID_MDAT: &[u8] = b"mdat";
const ID_STSD: &[u8] = b"stsd";
const ID_DFLA: &[u8] = b"dfLa";
const ID_STSZ: &[u8] = b"stsz";
const ID_STCO: &[u8] = b"stco";
const ID_STSC: &[u8] = b"stsc";

/// One MP4 box: type and payload extent.
#[derive(Debug, Clone, Copy)]
struct Mp4Box {
    kind: [u8; 4],
    payload_start: usize,
    payload_len: usize,
}

fn read_box(bytes: &[u8], at: &mut usize) -> Option<Mp4Box> {
    let start = *at;
    let head = bytes.get(start..start + 8)?;
    let size = u32::from_be_bytes(head[0..4].try_into().ok()?) as usize;
    let kind: [u8; 4] = head[4..8].try_into().ok()?;
    if size < 8 {
        return None;
    }
    *at = start + size;
    Some(Mp4Box {
        kind,
        payload_start: start + 8,
        payload_len: size - 8,
    })
}

fn children_boxes(bytes: &[u8], from: usize, to: usize) -> Vec<Mp4Box> {
    let mut out = Vec::new();
    let mut at = from;
    while at + 8 <= to {
        match read_box(bytes, &mut at) {
            Some(b) if at <= to => out.push(b),
            _ => break,
        }
    }
    out
}

fn be32(bytes: &[u8], at: usize) -> Option<u32> {
    bytes
        .get(at..at + 4)
        .map(|b| u32::from_be_bytes(b.try_into().unwrap()))
}

/// FLAC-in-MP4 to a bare FLAC file: the `dfLa` STREAMINFO plus the sample
/// table's frames, with a plain `fLaC` marker in front.
pub fn extract_flac_from_mp4(mp4: &[u8]) -> Result<Vec<u8>, String> {
    let mut streaminfo: Option<Vec<u8>> = None;
    let mut sizes: Vec<u32> = Vec::new();
    let mut offsets: Vec<u32> = Vec::new();
    // stsc runs: (first_chunk 1-based, samples per chunk, description).
    let mut runs: Vec<(u32, u32, u32)> = Vec::new();
    let mut has_mdat = false;

    let mut at = 0usize;
    while let Some(b) = read_box(mp4, &mut at) {
        match &b.kind {
            k if k == ID_MOOV => {
                // stsd, stsz, stco and stsc live at any depth under moov;
                // walk the whole box tree for them.
                let mut stack: Vec<Mp4Box> = vec![b];
                while let Some(t) = stack.pop() {
                    for child in
                        children_boxes(mp4, t.payload_start, t.payload_start + t.payload_len)
                    {
                        match &child.kind {
                            k if k == ID_STSD => {
                                // stsd: ver/flags (4) + entry count (4) + entries.
                                for e in children_boxes(
                                    mp4,
                                    child.payload_start + 8,
                                    child.payload_start + child.payload_len,
                                ) {
                                    if &e.kind == b"fLaC" {
                                        // 6 reserved + 2 data reference index
                                        // before the specific box.
                                        for sub in children_boxes(
                                            mp4,
                                            e.payload_start + 8,
                                            e.payload_start + e.payload_len,
                                        ) {
                                            if sub.kind == ID_DFLA {
                                                streaminfo = Some(
                                                    mp4[sub.payload_start
                                                        ..sub.payload_start + sub.payload_len]
                                                        .to_vec(),
                                                );
                                            }
                                        }
                                    }
                                }
                            }
                            k if k == ID_STSZ => {
                                let base = child.payload_start;
                                let sample_size = be32(mp4, base + 4).ok_or("truncated stsz")?;
                                let count = be32(mp4, base + 8).ok_or("truncated stsz")?;
                                if sample_size != 0 {
                                    sizes = vec![sample_size; count as usize];
                                } else {
                                    sizes = (0..count as usize)
                                        .filter_map(|i| be32(mp4, base + 12 + i * 4))
                                        .collect();
                                }
                            }
                            k if k == ID_STCO => {
                                let count =
                                    be32(mp4, child.payload_start + 4).ok_or("truncated stco")?;
                                offsets = (0..count as usize)
                                    .filter_map(|i| be32(mp4, child.payload_start + 8 + i * 4))
                                    .collect();
                            }
                            k if k == ID_STSC => {
                                let count =
                                    be32(mp4, child.payload_start + 4).ok_or("truncated stsc")?;
                                runs = (0..count as usize)
                                    .filter_map(|i| {
                                        let base = child.payload_start + 8 + i * 12;
                                        Some((
                                            be32(mp4, base)?,
                                            be32(mp4, base + 4)?,
                                            be32(mp4, base + 8)?,
                                        ))
                                    })
                                    .collect();
                            }
                            _ => stack.push(child),
                        }
                    }
                }
            }
            k if k == ID_MDAT => has_mdat = true,
            _ => {}
        }
    }
    let streaminfo = streaminfo.ok_or("no FLAC track in the MP4")?;
    if !has_mdat || sizes.is_empty() || offsets.is_empty() {
        return Err("the MP4 carries no FLAC frames".into());
    }

    // The sample list from stsz + stsc + stco: which samples live in which
    // chunk, and where each chunk starts. Chunk numbers in stsc are 1-based.
    let mut frames: Vec<(u64, u64)> = Vec::new();
    let mut sample_index = 0usize;
    for (i, &chunk_offset) in offsets.iter().enumerate() {
        let per_chunk = if runs.is_empty() {
            // No table: one run holding everything.
            sizes.len()
        } else {
            // The run for this chunk: the last whose first_chunk <= i + 1.
            let mut run = runs[0];
            for r in &runs {
                if (r.0 as usize) <= i + 1 {
                    run = *r;
                }
            }
            run.1 as usize
        };
        let mut off = chunk_offset as u64;
        for _ in 0..per_chunk {
            if sample_index >= sizes.len() {
                break;
            }
            let s = sizes[sample_index] as u64;
            frames.push((off, s));
            off += s;
            sample_index += 1;
        }
    }
    if frames.is_empty() {
        return Err("the sample table lists no frames".into());
    }

    // A bare FLAC: the marker, then STREAMINFO (flagged the last metadata
    // block, since nothing follows), then every frame.
    let mut out: Vec<u8> = Vec::new();
    out.extend_from_slice(b"fLaC");
    let mut si = streaminfo;
    if si.len() >= 4 {
        si[1] = 0x80; // last-metadata-block flag on the block header.
    }
    out.extend_from_slice(&si);
    for (off, size) in frames {
        let start = off as usize;
        let end = start + size as usize;
        out.extend_from_slice(
            mp4.get(start..end)
                .ok_or("mdat shorter than the sample table")?,
        );
    }
    Ok(out)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::tags::VorbisComment;

    /// Find a needle's offset from `from`, like str::find for bytes.
    fn find_bytes(hay: &[u8], needle: &[u8], from: usize) -> Option<usize> {
        hay[from..]
            .windows(needle.len())
            .position(|w| w == needle)
            .map(|p| from + p)
    }

    // ── WebM construction ──

    fn ebml(id: u64, payload: &[u8]) -> Vec<u8> {
        let mut out = Vec::new();
        let id_bytes = id.to_be_bytes();
        let first_non_zero = id_bytes.iter().position(|&b| b != 0).unwrap_or(7);
        let id_vint = &id_bytes[first_non_zero..];
        out.extend_from_slice(id_vint);
        let len = payload.len();
        if len < 128 {
            out.push(len as u8);
        } else {
            out.push(0x40 | ((len >> 8) as u8));
            out.push((len & 0xFF) as u8);
        }
        out.extend_from_slice(payload);
        out
    }

    fn uint(id: u64, value: u64) -> Vec<u8> {
        let bytes = value.to_be_bytes();
        let first_non_zero = bytes.iter().position(|&b| b != 0).unwrap_or(7);
        ebml(id, &bytes[first_non_zero..])
    }

    fn opus_head() -> Vec<u8> {
        let mut h = b"OpusHead".to_vec();
        h.push(1); // version
        h.push(2); // channels
        h.extend_from_slice(&312u16.to_le_bytes()); // preskip
        h.extend_from_slice(&48000u32.to_le_bytes()); // input rate
        h.extend_from_slice(&0i16.to_le_bytes()); // gain
        h.push(0); // mapping family
        h
    }

    /// One Opus packet with a TOC the sample counter can read.
    fn opus_packet(seq: u8) -> Vec<u8> {
        let mut p = vec![0x02u8]; // config 0 (2.5 ms), code 2 → two frames
        p.push(seq);
        p.push(0xAA);
        p
    }

    #[test]
    fn webm_opus_becomes_an_ogg_stream() {
        let head = opus_head();
        let mut leaves = Vec::new();
        leaves.extend(uint(ID_TRACK_NUMBER, 1));
        leaves.extend(uint(ID_TRACK_TYPE, 2));
        leaves.extend(ebml(ID_CODEC_ID, b"A_OPUS"));
        leaves.extend(ebml(ID_CODEC_PRIVATE, &head));
        let entry = ebml(ID_TRACK_ENTRY, &leaves);
        let tracks = ebml(ID_TRACKS, &entry);

        let mut cluster = Vec::new();
        cluster.extend(uint(ID_CLUSTER_TIMECODE, 0));
        for i in 0..3u8 {
            let mut block = vec![0x81, 0x00, 0x00, 0x80]; // track 1, tc 0, keyframe
            block.extend(opus_packet(i));
            cluster.extend(ebml(ID_SIMPLE_BLOCK, &block));
        }
        let mut segment = Vec::new();
        segment.extend(tracks);
        segment.extend(ebml(ID_CLUSTER, &cluster));
        let mut webm = Vec::new();
        webm.extend(ebml(0x1A45DFA3, &[])); // EBML header
        webm.extend(ebml(ID_SEGMENT, &segment));

        let tags = VorbisComment {
            title: Some("Night Ferry".into()),
            artist: Some("Hana Oyama".into()),
            album: None,
        };
        let ogg = remux_webm_to_ogg(&webm, &tags).unwrap();

        assert!(ogg.starts_with(b"OggS"));
        assert_eq!(ogg[5] & 0x02, 0x02, "first page is beginning-of-stream");
        assert!(ogg.windows(8).any(|w| w == b"OpusHead"));
        assert!(ogg.windows(8).any(|w| w == b"OpusTags"));
        assert!(ogg.windows(11).any(|w| w == b"Night Ferry"));
        // Six pages: head + tags + three frames + EOS.
        let mut page_starts: Vec<usize> = Vec::new();
        let mut search_from = 0usize;
        while let Some(found) = find_bytes(&ogg, b"OggS", search_from) {
            page_starts.push(found);
            search_from = found + 1;
        }
        assert_eq!(page_starts.len(), 6);
        let last = *page_starts.last().unwrap();
        assert_eq!(ogg[last + 5] & 0x04, 0x04, "last page is end-of-stream");
        // Granule of the first audio page: two frames of 10 ms = 960 samples.
        let third = page_starts[2];
        let granule = u64::from_le_bytes(ogg[third + 6..third + 14].try_into().unwrap());
        assert_eq!(granule, 960);
    }

    #[test]
    fn a_webm_without_opus_is_an_error() {
        let mut webm = Vec::new();
        webm.extend(ebml(0x1A45DFA3, &[]));
        webm.extend(ebml(
            ID_SEGMENT,
            &ebml(ID_TRACKS, &uint(ID_TRACK_NUMBER, 1)),
        ));
        let tags = VorbisComment {
            title: None,
            artist: None,
            album: None,
        };
        assert!(remux_webm_to_ogg(&webm, &tags).is_err());
    }

    #[test]
    fn opus_packet_samples_follow_the_toc() {
        // Config 0 (SILK 10 ms), code 0 → one frame.
        assert_eq!(opus_packet_samples(0x00), 480);
        // Config 0, code 2 → two frames.
        assert_eq!(opus_packet_samples(0x02), 960);
        // Config 8 (SILK WB 10 ms), code 0 → one frame.
        assert_eq!(opus_packet_samples(0x40), 480);
        // Config 16 (CELT 2.5 ms), code 0 → one frame.
        assert_eq!(opus_packet_samples(0x80), 120);
    }

    // ── MP4 construction ──

    fn mp4_box(kind: &[u8], payload: &[u8]) -> Vec<u8> {
        let mut out = Vec::with_capacity(8 + payload.len());
        out.extend_from_slice(&((8 + payload.len()) as u32).to_be_bytes());
        out.extend_from_slice(kind);
        out.extend_from_slice(payload);
        out
    }

    fn join(parts: &[&[u8]]) -> Vec<u8> {
        parts.iter().flat_map(|p| p.iter()).copied().collect()
    }

    #[test]
    fn flac_in_mp4_comes_out_bare() {
        // STREAMINFO: block header (type 0, size 34) + 34 bytes of data.
        let mut streaminfo = vec![0u8; 38];
        streaminfo[2..4].copy_from_slice(&34u16.to_be_bytes());

        let frames: [&[u8]; 2] = [b"FRAME_ONE_!", b"FRAME_TWO!!"];
        let mut mdat_payload = Vec::new();
        for f in &frames {
            mdat_payload.extend_from_slice(f);
        }

        let dfla = mp4_box(ID_DFLA, &streaminfo);
        let mut flac_entry_payload = vec![0u8; 8]; // reserved + data ref index
        flac_entry_payload.extend_from_slice(&dfla);
        let flac_entry = mp4_box(b"fLaC", &flac_entry_payload);
        let mut stsd_payload = vec![0u8; 8]; // ver/flags + entry count 1
        stsd_payload[4..8].copy_from_slice(&1u32.to_be_bytes());
        stsd_payload.extend_from_slice(&flac_entry);
        let stsd = mp4_box(ID_STSD, &stsd_payload);

        let mut stsz_payload = vec![0u8; 12];
        stsz_payload[8..12].copy_from_slice(&2u32.to_be_bytes());
        for f in &frames {
            stsz_payload.extend_from_slice(&(f.len() as u32).to_be_bytes());
        }
        let stsz = mp4_box(ID_STSZ, &stsz_payload);

        // stco with a placeholder; the real chunk offset is patched in once
        // the assembled size is known (the box sizes do not change).
        let stco_value = 0u32;
        let mut stco_payload = vec![0u8; 4];
        stco_payload.extend_from_slice(&1u32.to_be_bytes());
        stco_payload.extend_from_slice(&stco_value.to_be_bytes());
        let stco_placeholder = mp4_box(ID_STCO, &stco_payload);

        let stbl = mp4_box(b"stbl", &join(&[&stsd, &stsz, &stco_placeholder]));
        let minf = mp4_box(b"minf", &stbl);
        let mdia = mp4_box(b"mdia", &minf);
        let trak = mp4_box(b"trak", &mdia);
        let mvhd = mp4_box(b"mvhd", &[0u8; 100]);
        let moov = mp4_box(ID_MOOV, &join(&[&mvhd, &trak]));
        let ftyp = mp4_box(ID_FTYP_PLACEHOLDER, b"M4A ");

        // Where the mdat data starts: after ftyp + moov + mdat's 8-byte header.
        let chunk_offset = (ftyp.len() + moov.len() + 8) as u32;
        let mut stco_payload = vec![0u8; 4];
        stco_payload.extend_from_slice(&1u32.to_be_bytes());
        stco_payload.extend_from_slice(&chunk_offset.to_be_bytes());
        let stco = mp4_box(ID_STCO, &stco_payload);
        let stbl = mp4_box(b"stbl", &join(&[&stsd, &stsz, &stco]));
        let minf = mp4_box(b"minf", &stbl);
        let mdia = mp4_box(b"mdia", &minf);
        let trak = mp4_box(b"trak", &mdia);
        let moov = mp4_box(ID_MOOV, &join(&[&mvhd, &trak]));

        let mdat = mp4_box(ID_MDAT, &mdat_payload);
        let mut mp4 = Vec::new();
        mp4.extend_from_slice(&ftyp);
        mp4.extend_from_slice(&moov);
        mp4.extend_from_slice(&mdat);

        let flac = extract_flac_from_mp4(&mp4).unwrap();
        assert!(flac.starts_with(b"fLaC"));
        // The STREAMINFO block header, flagged last, size 34.
        assert_eq!(&flac[4..8], &[0x00, 0x80, 0x00, 0x22][..]);
        assert!(flac.windows(11).any(|w| w == b"FRAME_ONE_!"));
        assert!(flac.ends_with(b"FRAME_TWO!!"));
    }

    #[test]
    fn an_mp4_without_flac_is_an_error() {
        let ftyp = mp4_box(ID_FTYP_PLACEHOLDER, b"M4A ");
        let moov = mp4_box(ID_MOOV, &mp4_box(b"mvhd", &[0u8; 100]));
        let mdat = mp4_box(ID_MDAT, b"nope");
        let mut mp4 = Vec::new();
        mp4.extend_from_slice(&ftyp);
        mp4.extend_from_slice(&moov);
        mp4.extend_from_slice(&mdat);
        assert!(extract_flac_from_mp4(&mp4).is_err());
    }

    const ID_FTYP_PLACEHOLDER: &[u8] = b"ftyp";
}
